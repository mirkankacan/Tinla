import '../../domain/entities/tuning.dart';
import '../tuner_state.dart';

/// What Karamuk shows. Priority, highest first: celebration, done, spooked,
/// curious, idle.
enum MascotMood {
  /// Calm: slit pupils, blinks, an ear twitch and a tail wag now and then.
  idle,

  /// A pitch is shown: head tilt, one ear forward, wider pupils.
  curious,

  /// A string just became done: a slow blink held, ears and whiskers forward.
  done,

  /// Every string of the tuning is done: eyes shut, purring, paws kneading.
  celebration,

  /// A reading far out of tune: fur on end, puffed tail, round pupils.
  spooked,
}

/// A reading at or beyond this many cents (absolute) counts toward spooked.
const mascotSpookedEnterCents = 35.0;

/// Spooked ends once readings stay below this many cents (hysteresis).
const mascotSpookedExitCents = 25.0;

/// Consecutive live frames at or beyond [mascotSpookedEnterCents] to spook.
const mascotSpookedEnterFrames = 6;

/// Consecutive live frames below [mascotSpookedExitCents] to calm down.
const mascotSpookedExitFrames = 6;

/// How long the done face stays (at least).
const mascotDoneDwell = Duration(milliseconds: 1500);

/// How long the celebration stays (at least).
const mascotCelebrationDwell = Duration(milliseconds: 2500);

/// How long the spooked look stays once entered (at least), so a pluck of the
/// next string does not flip the cat.
const mascotSpookedDwell = Duration(milliseconds: 1500);

/// How long the curious look stays once entered (at least).
const mascotCuriousDwell = Duration(milliseconds: 1000);

/// Decides the mood from the tuner states the notifier already publishes.
///
/// The cat follows the lifecycle of the displayed reading, like the centre
/// counter: a held (stale) reading keeps the mood of the last live one, and
/// the cat relaxes only when the display goes back to "listening", which the
/// notifier does once its held-reading lifetime (`displayHoldFrames`) is over.
/// The decision is the same for every string and tuning: only the deviation in
/// cents counts, and the counters survive plucks of other strings.
///
/// Every mood but idle has a minimum dwell. A request for a mood of lower or
/// equal priority during the dwell waits and is applied when it ends; a
/// higher priority one (curious < spooked < done < celebration) interrupts at
/// once.
///
/// Pure and synchronous: it knows no clock. The owner starts a timer for
/// [hold] whenever [holdGeneration] changes (cancelling the old one when
/// [hold] is null) and calls [holdElapsed] when it fires.
///
/// The "done" event is the one the chime and the haptic use: a string that is
/// new in `doneIndices` compared with the previous state. The notifier owns
/// that detection (its tracker); this class only diffs what it publishes.
class MascotMoodPolicy {
  MascotMood _shown = MascotMood.idle;
  Duration? _hold;
  int _holdGeneration = 0;
  MascotMood _live = MascotMood.idle;
  int _enterFrames = 0;
  int _exitFrames = 0;
  Set<int>? _doneBaseline;
  String? _tuningSignature;

  /// The mood to show now.
  MascotMood get mood => _shown;

  /// How long the dwell of the shown mood lasts (counted from the change of
  /// [holdGeneration]), or null when no timer is needed.
  Duration? get hold => _hold;

  /// Increases every time a dwell starts or is cancelled.
  int get holdGeneration => _holdGeneration;

  /// Feeds the next published state and returns the mood to show.
  MascotMood onState(TunerState state) {
    switch (state) {
      case Detected(:final tuning, :final doneIndices, :final match):
        _trackDone(tuning, doneIndices);
        // A held reading changes nothing: no counting, no relaxing.
        if (!state.stale) _trackCents(match.cents.abs());
      case Listening(:final tuning, :final doneIndices):
        _trackDone(tuning, doneIndices);
        _live = MascotMood.idle;
        _enterFrames = 0;
        _exitFrames = 0;
      case PermissionRequired() || MicUnavailable():
        _reset();
        _doneBaseline = null;
        _tuningSignature = null;
    }
    return _resolve();
  }

  /// The dwell timer fired: apply what waited.
  MascotMood holdElapsed() {
    _hold = null;
    return _resolve();
  }

  void _trackCents(double magnitude) {
    if (_live == MascotMood.spooked) {
      _enterFrames = 0;
      if (magnitude < mascotSpookedExitCents) {
        _exitFrames++;
        if (_exitFrames >= mascotSpookedExitFrames) {
          _live = MascotMood.curious;
          _exitFrames = 0;
        }
      } else {
        _exitFrames = 0;
      }
      return;
    }
    _exitFrames = 0;
    if (magnitude >= mascotSpookedEnterCents) {
      _enterFrames++;
      if (_enterFrames >= mascotSpookedEnterFrames) {
        _live = MascotMood.spooked;
        _enterFrames = 0;
        return;
      }
    } else {
      _enterFrames = 0;
    }
    _live = MascotMood.curious;
  }

  void _trackDone(Tuning tuning, Set<int> doneIndices) {
    final signature = _signatureOf(tuning);
    if (signature != _tuningSignature) {
      // A new tuning (or a new saz offset) starts from scratch.
      _tuningSignature = signature;
      _doneBaseline = Set.of(doneIndices);
      _reset();
      return;
    }
    final previous = _doneBaseline ?? const <int>{};
    _doneBaseline = Set.of(doneIndices);
    if (doneIndices.difference(previous).isEmpty) return;
    final everyString = doneIndices.length >= tuning.strings.length;
    final event = everyString ? MascotMood.celebration : MascotMood.done;
    // A weaker event does not cut a running stronger dwell short: it is
    // dropped, not queued, by design (a done after the celebration began would
    // be old news; the celebration already covers every string).
    if (_hold != null && _rank(_shown) > _rank(event)) return;
    _start(event);
  }

  /// Back to idle with no timer and no counters.
  void _reset() {
    _live = MascotMood.idle;
    _enterFrames = 0;
    _exitFrames = 0;
    _start(MascotMood.idle);
  }

  /// Shows the live mood unless a dwell of equal or higher priority runs.
  MascotMood _resolve() {
    if (_live != _shown && (_hold == null || _rank(_live) > _rank(_shown))) {
      _start(_live);
    }
    return _shown;
  }

  void _start(MascotMood mood) {
    _shown = mood;
    _hold = switch (mood) {
      MascotMood.idle => null,
      MascotMood.curious => mascotCuriousDwell,
      MascotMood.spooked => mascotSpookedDwell,
      MascotMood.done => mascotDoneDwell,
      MascotMood.celebration => mascotCelebrationDwell,
    };
    _holdGeneration++;
  }

  static int _rank(MascotMood mood) => switch (mood) {
    MascotMood.idle => 0,
    MascotMood.curious => 1,
    MascotMood.spooked => 2,
    MascotMood.done => 3,
    MascotMood.celebration => 4,
  };

  static String _signatureOf(Tuning tuning) =>
      '${tuning.id}:${[for (final s in tuning.strings) s.note.midi].join(',')}';
}
