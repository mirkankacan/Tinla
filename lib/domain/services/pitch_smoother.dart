import 'dart:collection';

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

/// Gates raw readings and smooths them with a running median.
///
/// Frame-based and deterministic: no clocks. Call [add] once per analysis
/// frame.
///
/// The level gate is relative to a [NoiseFloorTracker]. The floor learns only
/// from frames that were rejected (silence, room noise, unclear sound), never
/// from accepted ones, so a ringing string can not teach the floor its own
/// level. Until a first rejected frame has set a floor, only
/// [absoluteMinLevel] applies.
class PitchSmoother {
  PitchSmoother({this.windowSize = 5, this.dropoutFrames = 6}) {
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

  final NoiseFloorTracker _noiseFloor = NoiseFloorTracker();
  final Queue<double> _accepted = Queue<double>();
  var _rejectedInARow = 0;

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
    if (_isAccepted(reading, frameLevel)) {
      _rejectedInARow = 0;
      _accepted.addLast(reading!.frequency);
      if (_accepted.length > windowSize) {
        _accepted.removeFirst();
      }
      return _median();
    }
    if (frameLevel != null) _noiseFloor.update(frameLevel);
    if (_rejectedInARow < dropoutFrames) {
      _rejectedInARow++;
    }
    if (_rejectedInARow >= dropoutFrames) {
      _accepted.clear();
      return null;
    }
    return _accepted.isEmpty ? null : _median();
  }

  /// Clears history, the rejected-frame counter and the noise floor.
  void reset() {
    _noiseFloor.reset();
    _accepted.clear();
    _rejectedInARow = 0;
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

  double _median() {
    final sorted = _accepted.toList()..sort();
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
