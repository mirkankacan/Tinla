import '../../domain/entities/tuning.dart';
import '../tuner_state.dart';

/// What Karamuk shows. Priority, highest first: celebration, done, spooked,
/// curious, idle.
enum MascotMood {
  /// Calm: slit pupils, blinks, an ear twitch and a tail wag now and then.
  idle,

  /// A pitch is detected: head tilt, one ear forward, wider pupils.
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

/// How long the done face stays.
const mascotDoneHold = Duration(milliseconds: 1500);

/// How long the celebration stays.
const mascotCelebrationHold = Duration(milliseconds: 2500);

/// Decides the mood from the tuner states the notifier already publishes.
///
/// Pure and synchronous: it knows no clock. A done or celebration mood is a
/// timed hold: the owner starts a timer for [hold] whenever [holdGeneration]
/// changes and calls [holdElapsed] when it fires.
///
/// The "done" event is the one the chime and the haptic use: a string that is
/// new in `doneIndices` compared with the previous state. The notifier owns
/// that detection (its tracker); this class only diffs what it publishes.
class MascotMoodPolicy {
  _Hold? _hold;
  int _holdGeneration = 0;
  _Live _live = _Live.idle;
  int _enterFrames = 0;
  int _exitFrames = 0;
  Set<int>? _doneBaseline;
  String? _tuningSignature;

  /// The mood to show now.
  MascotMood get mood => switch (_hold) {
    _Hold.celebration => MascotMood.celebration,
    _Hold.done => MascotMood.done,
    null => switch (_live) {
      _Live.spooked => MascotMood.spooked,
      _Live.curious => MascotMood.curious,
      _Live.idle => MascotMood.idle,
    },
  };

  /// How long the running done or celebration hold lasts, or null.
  Duration? get hold => switch (_hold) {
    _Hold.celebration => mascotCelebrationHold,
    _Hold.done => mascotDoneHold,
    null => null,
  };

  /// Increases every time a hold starts (or is replaced by a stronger one).
  int get holdGeneration => _holdGeneration;

  /// Feeds the next published state and returns the mood to show.
  MascotMood onState(TunerState state) {
    switch (state) {
      case Detected(:final tuning, :final doneIndices, :final match):
        _trackDone(tuning, doneIndices);
        if (state.stale) {
          _live = _Live.idle;
          _enterFrames = 0;
          _exitFrames = 0;
        } else {
          _trackCents(match.cents.abs());
        }
      case Listening(:final tuning, :final doneIndices):
        _trackDone(tuning, doneIndices);
        _live = _Live.idle;
        _enterFrames = 0;
        _exitFrames = 0;
      case PermissionRequired() || MicUnavailable():
        _live = _Live.idle;
        _enterFrames = 0;
        _exitFrames = 0;
        _hold = null;
        _doneBaseline = null;
        _tuningSignature = null;
    }
    return mood;
  }

  /// The hold timer fired: back to the live mood.
  MascotMood holdElapsed() {
    _hold = null;
    return mood;
  }

  void _trackCents(double magnitude) {
    if (_live == _Live.spooked) {
      _enterFrames = 0;
      if (magnitude < mascotSpookedExitCents) {
        _exitFrames++;
        if (_exitFrames >= mascotSpookedExitFrames) {
          _live = _Live.curious;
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
        _live = _Live.spooked;
        _enterFrames = 0;
        return;
      }
    } else {
      _enterFrames = 0;
    }
    _live = _Live.curious;
  }

  void _trackDone(Tuning tuning, Set<int> doneIndices) {
    final signature = _signatureOf(tuning);
    if (signature != _tuningSignature) {
      // A new tuning (or a new saz offset) starts from scratch.
      _tuningSignature = signature;
      _doneBaseline = Set.of(doneIndices);
      _hold = null;
      return;
    }
    final previous = _doneBaseline ?? const <int>{};
    _doneBaseline = Set.of(doneIndices);
    if (doneIndices.difference(previous).isEmpty) return;
    final everyString = doneIndices.length >= tuning.strings.length;
    _hold = everyString ? _Hold.celebration : _Hold.done;
    _holdGeneration++;
  }

  static String _signatureOf(Tuning tuning) =>
      '${tuning.id}:${[for (final s in tuning.strings) s.note.midi].join(',')}';
}

enum _Live { idle, curious, spooked }

enum _Hold { done, celebration }
