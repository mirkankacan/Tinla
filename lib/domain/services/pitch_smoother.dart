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
/// mapped back into the old octave. On the recordings 1.2 to 1.3 give the
/// same result (a steady hum with a level ripple of about 1.35 stops locking;
/// plucks lose 0.02 s on average); 1.4 and above do not.
const newNoteLevelRatio = 1.25;

/// Octave correction needs at least this many accepted readings of history, so
/// a wrong first reading (attack frames) can not anchor the octave alone. The
/// history holds at most `windowSize` readings: with a smaller window the
/// correction never runs.
const octaveMinHistory = 3;

/// Consecutive accepted frames that must agree before a pitch is emitted.
///
/// Speech and humming pass the clarity and level gates but their pitch moves
/// from frame to frame, while a plucked string holds still. The cost is
/// `acquisitionFrames` hops of latency at the start of a note (about 0.2 s).
/// Tuned on phone recordings: 5 frames within 6 cents (any tolerance 5 to 7
/// gives the same result; 8 is a cliff) rejects speech but not a steady hum.
const defaultAcquisitionFrames = 5;

/// How far (in cents) the acquisition frames may lie from their median.
const defaultAcquisitionToleranceCents = 6.0;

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
  }) {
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
    if (windowSize < 1) {
      throw ArgumentError.value(windowSize, 'windowSize', 'must be > 0');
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

  final NoiseFloorTracker _noiseFloor = NoiseFloorTracker();
  final Queue<double> _accepted = Queue<double>();
  final Queue<double> _pending = Queue<double>();
  var _rejectedInARow = 0;
  double? _lastLevel;

  /// Feeds one frame. Returns the median of the last [windowSize] accepted
  /// frequencies, or null when there is no usable pitch.
  ///
  /// A single rejected frame keeps returning the last median. After
  /// [dropoutFrames] consecutive rejected frames the history is cleared and
  /// null is returned until a frame is accepted again.
  ///
  /// [level] is the window RMS; it defaults to `reading.level` and must be
  /// passed when there is no reading, so silent frames still teach the floor.
  double? add(PitchReading? reading, {double? level}) {
    final frameLevel = level ?? reading?.level;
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
    _rejectedInARow = 0;
  }

  void _clearHistory() {
    _accepted.clear();
    _pending.clear();
    _lastLevel = null;
  }

  /// A frame that does not count: gated out or outside the continuation band.
  double? _miss() {
    _pending.clear();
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
    if (_pending.length < acquisitionFrames) return null;
    final sorted = _pending.toList()..sort();
    final middle = _medianOf(sorted);
    for (final value in sorted) {
      if (_cents(value, middle).abs() > acquisitionToleranceCents) return null;
    }
    _accepted.addAll(_pending.skip(math.max(0, _pending.length - windowSize)));
    _pending.clear();
    return _median();
  }

  static double _cents(double frequency, double reference) =>
      1200 * math.log(frequency / reference) / math.ln2;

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
