import 'dart:collection';
import 'dart:math' as math;

import '../entities/pitch_reading.dart';
import 'noise_floor_tracker.dart';

/// Readings with lower detector clarity are rejected.
const minClarity = 0.85;

/// A reading is accepted only when its level is at least this multiple of the
/// tracked noise floor.
///
/// An absolute level gate does not survive a change of microphone source: the
/// plain `mic` source has a noise floor (1.6e-3) above the old absolute gate.
const noiseFloorFactor = 2.0;

/// Readings below this window RMS never pass, so digital silence is rejected
/// even before a noise floor is known or when the floor is zero.
const absoluteMinLevel = 2e-4;

/// Lowest accepted frequency in Hz.
const minFrequency = 55.0;

/// Highest accepted frequency in Hz.
const maxFrequency = 1000.0;

/// A reading this close (in cents) to an exact multiple or fraction of the
/// ringing pitch is taken as an octave-type error of the detector.
const octaveToleranceCents = 40.0;

/// An accepted frame whose level is at least this multiple of the previous
/// accepted frame's level is a new sound, not the old note ringing on: the
/// history is dropped and a pitch has to be acquired afresh.
///
/// A ringing string only decays, so a rise is a new pluck or a voice. A low
/// ratio also keeps a soft pluck at 2x or 3x of a ringing pitch from being
/// mapped back into the old octave.
///
/// Evidence (private phone recordings, not in the repo; the harness is a
/// throwaway): ratios 1.2 to 1.3 behave the same (a hum with a level ripple of
/// about 1.35 stops locking, plucks lose 0.02 s on average); 1.4 and above do
/// not. Risk: every rise of this size inside a ring-out drops the lock for
/// about 5 frames (0.23 s). Real ring-outs had 6 such rises in 1580 frame
/// pairs; a synthetic tone with 20% amplitude modulation at 1 to 5 Hz had
/// none, 30% at 3 Hz dropped once, 30% at 5 Hz (beating faster than the hop
/// can follow) lost the lock for most of the time.
const newNoteLevelRatio = 1.25;

/// A level rise of at least this multiple over the previous frame is a real
/// pluck (5x to 10x on the recordings, 1.7x for a soft pluck over a ringing
/// string), as opposed to a wobble inside a ring-out.
///
/// The two ratios have different jobs. [newNoteLevelRatio] decides when the
/// smoother must acquire a pitch afresh: low, because speech and humming have
/// to lose the lock. This one marks a real pluck ([PitchSmoother.startedNewSound]):
/// the notifier then starts the display hold over, so the previous reading
/// stays on screen, faded, until the new lock replaces it (plucking the same
/// string again continues from the previous reading), while a small wobble in
/// a ringing string does not touch the hold.
///
/// Evidence (private recordings, display simulation over 38 plucks): 1.5 and
/// 1.7 restart the hold at every real pluck, 2.0 misses a soft pluck (1.7x)
/// over a ring, 3.0 misses many.
const newPluckLevelRatio = 1.5;

/// Octave correction needs at least this many accepted readings of history, so
/// a wrong first reading (attack frames) can not anchor the octave alone. It is
/// also the smallest allowed `windowSize`.
const octaveMinHistory = 3;

/// Consecutive accepted frames that must agree before a pitch is emitted.
///
/// Speech and humming pass the clarity and level gates but their pitch moves
/// from frame to frame, while a plucked string holds still. The cost is
/// `acquisitionFrames` hops of latency at the start of a note (a median of
/// about 0.25 s, up to 1 s for a wobbly attack).
///
/// Evidence (private phone recordings, not in the repo), with
/// [newNoteLevelRatio] 1.25: 5 frames within 6 cents emit 7 of 129 accepted
/// voice frames with no wrong-string or octave-off frame on any pluck;
/// tolerances 5 to 7 give the same, 8 is a cliff (44 voice frames), 4 costs
/// 0.02 s more per pluck. 4 frames and 6 frames at tolerance 6 are worse
/// (wrong strings from a wrong first octave, resp. 17 wrong frames).
const defaultAcquisitionFrames = 5;

/// How far (in cents) each acquisition frame may lie from the median of the
/// acquisition frames (so the extremes can be up to twice this apart).
const defaultAcquisitionToleranceCents = 6.0;

/// Frames that must agree to lock again on the pitch that was just lost.
///
/// Plucking the same string again is not a new note: after a lock ended, a
/// pitch within [defaultWarmToleranceCents] of the remembered one needs only
/// this many stable frames instead of [defaultAcquisitionFrames].
///
/// Evidence (private recordings, not in the repo): repeating a real pluck 5
/// times with 1 to 3 s gaps cut the median onset latency from 279 to 139 ms;
/// the user's voice recording still emits 7 of 129 voice frames. Risk: a
/// steady hum or vowel at the string's own pitch locks within 2 frames right
/// after that string was plucked (hum shifted onto the remembered pitch: 205
/// of 354 frames instead of 54; 3 warm frames give 106 at a median latency of
/// 186 ms).
const defaultWarmAcquisitionFrames = 2;

/// How close (in cents) a pitch must be to the remembered one to warm start;
/// the same family as [continuationToleranceCents].
const defaultWarmToleranceCents = 50.0;

/// How many frames (about 46 ms each) the last locked pitch is remembered
/// after its lock ended: 110 frames are about 5 s (65 frames lost 47 ms of the
/// median repeat latency, 40 frames 93 ms).
const defaultWarmMemoryFrames = 110;

/// A lock is only remembered when it lasted this many frames: a string rings
/// for a second or more, a hummed or spoken sound only briefly. 12 to 20 give
/// the same result on the recordings (voice back to 7 of 129 frames); 0 gives
/// 19. A series of short locks never refreshes the memory, so repeated muted
/// plucks fall back to the cold rule about 5 s after the last long lock.
const defaultWarmMinLockFrames = 12;

/// Frames after a pluck whose readings never count toward a warm start: the
/// attack of a low string often reads its 3rd harmonic for a frame or two.
const defaultWarmAttackSkipFrames = 2;

/// Once locked, an accepted frame within this many cents of the median
/// continues the lock (a peg being turned moves the pitch quickly); a frame
/// beyond it counts as a rejected frame.
const continuationToleranceCents = 50.0;

/// Ratios a detector error produces on a ringing string: 2nd and 3rd harmonic
/// up (seen on E2 attacks) and the matching subharmonics down (seen on G and A
/// tails), in phone recordings of a guitar.
const _octaveErrorFactors = <double>[2.0, 0.5, 3.0, 1 / 3];

/// Gates raw readings and smooths them with a running median.
///
/// Frame-based and deterministic: no clocks. Call [add] once per analysis
/// frame.
///
/// A ringing string does not jump by an octave, so while the history holds a
/// ringing pitch a reading at 2x, 3x, 1/2 or 1/3 of its median (within
/// [octaveToleranceCents]) is divided by that exact factor before it enters
/// the median. A reading at any other ratio is a genuine new note. The first
/// [octaveMinHistory] readings of a note are never remapped: a dropout or a
/// level jump of [newNoteLevelRatio] (a new pluck) clears the history, so the
/// octave is established afresh.
///
/// The level gate is relative to a [NoiseFloorTracker]. The floor learns only
/// from frames that were rejected (silence, room noise, unclear sound), never
/// from accepted ones, so a ringing string can not teach the floor its own
/// level. Until a first rejected frame has set a floor, only
/// [absoluteMinLevel] applies.
class PitchSmoother {
  PitchSmoother({
    this.windowSize = 5,
    this.dropoutFrames = 6,
    this.acquisitionFrames = defaultAcquisitionFrames,
    this.acquisitionToleranceCents = defaultAcquisitionToleranceCents,
    this.warmAcquisitionFrames = defaultWarmAcquisitionFrames,
    this.warmToleranceCents = defaultWarmToleranceCents,
    this.warmMemoryFrames = defaultWarmMemoryFrames,
    this.warmMinLockFrames = defaultWarmMinLockFrames,
    this.warmAttackSkipFrames = defaultWarmAttackSkipFrames,
  }) {
    if (warmAcquisitionFrames < 1) {
      throw ArgumentError.value(
        warmAcquisitionFrames,
        'warmAcquisitionFrames',
        'must be > 0',
      );
    }
    if (warmToleranceCents <= 0) {
      throw ArgumentError.value(
        warmToleranceCents,
        'warmToleranceCents',
        'must be > 0',
      );
    }
    if (warmMinLockFrames < 0) {
      throw ArgumentError.value(
        warmMinLockFrames,
        'warmMinLockFrames',
        'must be >= 0',
      );
    }
    if (warmMemoryFrames < 0) {
      throw ArgumentError.value(
        warmMemoryFrames,
        'warmMemoryFrames',
        'must be >= 0 (0 turns the warm start off)',
      );
    }
    if (acquisitionFrames < 1) {
      throw ArgumentError.value(
        acquisitionFrames,
        'acquisitionFrames',
        'must be > 0',
      );
    }
    if (acquisitionToleranceCents <= 0) {
      throw ArgumentError.value(
        acquisitionToleranceCents,
        'acquisitionToleranceCents',
        'must be > 0',
      );
    }
    if (windowSize < octaveMinHistory) {
      throw ArgumentError.value(
        windowSize,
        'windowSize',
        'must be >= $octaveMinHistory (octaveMinHistory), or the octave '
            'correction could never run',
      );
    }
    if (dropoutFrames < 1) {
      throw ArgumentError.value(dropoutFrames, 'dropoutFrames', 'must be > 0');
    }
  }

  /// How many accepted frequencies the median covers.
  final int windowSize;

  /// Consecutive rejected or null frames after which the output is null.
  final int dropoutFrames;

  /// Consecutive accepted frames that must agree before the first output.
  final int acquisitionFrames;

  /// Maximum distance of those frames from their median, in cents.
  final double acquisitionToleranceCents;

  /// Stable frames needed to lock again near the remembered pitch.
  final int warmAcquisitionFrames;

  /// Maximum distance of that pitch from the remembered one, in cents.
  final double warmToleranceCents;

  /// Frames the pitch of an ended lock stays remembered (0 = never).
  final int warmMemoryFrames;

  /// A lock must have lasted this many frames to be remembered.
  final int warmMinLockFrames;

  /// Frames from a pluck on that do not count toward a warm start.
  final int warmAttackSkipFrames;

  final NoiseFloorTracker _noiseFloor = NoiseFloorTracker();
  final Queue<double> _accepted = Queue<double>();
  final Queue<double> _pending = Queue<double>();
  final Queue<double> _warm = Queue<double>();
  var _framesSincePluck = 1 << 30;
  var _rejectedInARow = 0;
  double? _lastLevel;

  /// Median of the lock that ended last, and frames since it ended.
  double? _remembered;
  var _framesSinceLockEnd = 0;
  var _lockedFrames = 0;

  /// True when the last [add] saw the level rise by [newPluckLevelRatio] over
  /// the previous frame (to a level above the gate): a real pluck began. A
  /// smaller rise (down to [newNoteLevelRatio]) drops the lock of an accepted
  /// frame but does not set this.
  bool get startedNewSound => _startedNewSound;
  var _startedNewSound = false;

  /// Level of the previous frame, accepted or not.
  double? _previousFrameLevel;

  /// Feeds one frame. Returns the median of the last [windowSize] accepted
  /// frequencies, or null when there is no usable pitch.
  ///
  /// Null is also returned while a pitch is being acquired: until
  /// [acquisitionFrames] accepted frames agree, and again after a dropout or a
  /// new sound.
  ///
  /// A single rejected frame keeps returning the last median. After
  /// [dropoutFrames] consecutive rejected frames the history is cleared and
  /// null is returned until a frame is accepted again.
  ///
  /// [level] is the window RMS; it defaults to `reading.level` and must be
  /// passed when there is no reading, so silent frames still teach the floor.
  double? add(PitchReading? reading, {double? level}) {
    if (_remembered != null) _framesSinceLockEnd++;
    _framesSincePluck++;
    final frameLevel = level ?? reading?.level;
    _startedNewSound = _isPluck(frameLevel);
    if (_startedNewSound) _framesSincePluck = 0;
    if (frameLevel != null && frameLevel.isFinite) {
      _previousFrameLevel = frameLevel;
    }
    if (!_isAccepted(reading, frameLevel)) {
      if (frameLevel != null) _noiseFloor.update(frameLevel);
      return _miss();
    }
    final last = _lastLevel;
    if (last != null && frameLevel! >= last * newNoteLevelRatio) {
      _clearHistory();
    }
    _lastLevel = frameLevel;
    final frequency = reading!.frequency;
    if (_accepted.isEmpty) return _acquire(frequency);
    final median = _median();
    final mapped = frequency * (_errorFactor(frequency, median) ?? 1);
    if (_cents(mapped, median).abs() > continuationToleranceCents) {
      // Beyond the continuation band: not the ringing note. It is loud, so it
      // must not teach the noise floor.
      return _miss();
    }
    _rejectedInARow = 0;
    _lockedFrames++;
    _accepted.addLast(mapped);
    while (_accepted.length > windowSize) {
      _accepted.removeFirst();
    }
    return _median();
  }

  /// Clears history, the rejected-frame counter and the noise floor.
  void reset() {
    _noiseFloor.reset();
    _clearHistory();
    _remembered = null;
    _previousFrameLevel = null;
    _rejectedInARow = 0;
  }

  void _clearHistory() {
    if (_accepted.isNotEmpty && _lockedFrames >= warmMinLockFrames) {
      _remembered = _median();
      _framesSinceLockEnd = 0;
    }
    _lockedFrames = 0;
    _accepted.clear();
    _pending.clear();
    _warm.clear();
    _lastLevel = null;
  }

  /// A frame that does not count: gated out or outside the continuation band.
  double? _miss() {
    _pending.clear();
    _warm.clear();
    if (_rejectedInARow < dropoutFrames) {
      _rejectedInARow++;
    }
    if (_rejectedInARow >= dropoutFrames) {
      _clearHistory();
      return null;
    }
    return _accepted.isEmpty ? null : _median();
  }

  /// Collects raw frequencies (not octave-mapped: an octave-jumping tone is
  /// not stable) until the last [acquisitionFrames] agree, then locks.
  double? _acquire(double frequency) {
    _rejectedInARow = 0;
    _pending.addLast(frequency);
    if (_pending.length > acquisitionFrames) _pending.removeFirst();
    if (_framesSincePluck >= warmAttackSkipFrames) {
      _warm.addLast(frequency);
      if (_warm.length > warmAcquisitionFrames) _warm.removeFirst();
    } else {
      _warm.clear();
    }
    final remembered = _remembered;
    if (remembered != null) {
      if (_framesSinceLockEnd > warmMemoryFrames) {
        _remembered = null;
      } else if (_warm.length >= warmAcquisitionFrames) {
        final middle = _stableMedian(_warm.toList());
        if (middle != null &&
            _cents(middle, remembered).abs() <= warmToleranceCents) {
          return _lock(_warm);
        }
      }
    }
    if (_pending.length < acquisitionFrames) return null;
    if (_stableMedian(_pending.toList()) == null) return null;
    return _lock(_pending);
  }

  /// The median of [frames] when every frame lies within
  /// [acquisitionToleranceCents] of it, else null.
  double? _stableMedian(List<double> frames) {
    final middle = _medianOf(frames.toList()..sort());
    for (final value in frames) {
      if (_cents(value, middle).abs() > acquisitionToleranceCents) return null;
    }
    return middle;
  }

  double _lock(Iterable<double> frames) {
    final list = frames.toList();
    _accepted.addAll(list.skip(math.max(0, list.length - windowSize)));
    _pending.clear();
    _warm.clear();
    _lockedFrames = list.length;
    return _median();
  }

  static double _cents(double frequency, double reference) =>
      1200 * math.log(frequency / reference) / math.ln2;

  /// A rise of [newPluckLevelRatio] over the previous frame, to a level that
  /// passes the level gate. Independent of the pitch gates and of the lock: a
  /// pluck whose attack frames are unclear, or that follows a dropout, is still
  /// a pluck. It restarts the display hold in the notifier and, for
  /// [warmAttackSkipFrames] frames, keeps its attack out of the warm start.
  bool _isPluck(double? level) {
    final previous = _previousFrameLevel;
    if (level == null || !level.isFinite || previous == null) return false;
    return level >= previous * newPluckLevelRatio &&
        level >= absoluteMinLevel &&
        level >= (_noiseFloor.floor ?? 0) * noiseFloorFactor;
  }

  bool _isAccepted(PitchReading? reading, double? level) {
    if (reading == null || level == null) return false;
    final frequency = reading.frequency;
    return frequency.isFinite &&
        frequency >= minFrequency &&
        frequency <= maxFrequency &&
        reading.clarity.isFinite &&
        reading.clarity >= minClarity &&
        level.isFinite &&
        level >= absoluteMinLevel &&
        level >= (_noiseFloor.floor ?? 0) * noiseFloorFactor;
  }

  /// The multiplier that maps [frequency] into the ringing octave, or null
  /// when it is no octave-type error of the ringing pitch (or the mapped value
  /// would leave the accepted frequency range).
  double? _errorFactor(double frequency, double median) {
    if (_accepted.length < octaveMinHistory) return null;
    final ratio = frequency / median;
    for (final factor in _octaveErrorFactors) {
      if (_cents(ratio, factor).abs() <= octaveToleranceCents) {
        // The mapped pitch must be a pitch the gate would accept itself.
        final mapped = frequency / factor;
        if (mapped < minFrequency || mapped > maxFrequency) return null;
        return 1 / factor;
      }
    }
    return null;
  }

  double _median() => _medianOf(_accepted.toList()..sort());

  static double _medianOf(List<double> sorted) {
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
