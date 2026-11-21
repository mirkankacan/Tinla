/// Largest factor the floor may grow by per frame (about 46 ms): a 5x louder
/// room is reached in about 3.8 s, but a decaying note cannot drag the floor
/// up faster than it decays.
const noiseFloorRiseFactor = 1.02;

/// Frames (about 4 s) within which a room that got 5x louder is learned.
const noiseFloorAdaptationFrames = 86;

/// Share of the gap to a quieter level closed per frame: the floor falls fast.
const noiseFloorFallBlend = 0.5;

/// Lowest level the floor can take, so a multiplicative rise can leave it.
const noiseFloorEpsilon = 1e-6;

/// Tracks the background noise level from per-frame window levels (RMS).
///
/// Slow-rising, fast-falling minimum tracker, frame-based and deterministic:
/// no clocks. The floor
/// - starts at the first level it sees,
/// - falls toward a quieter level by [noiseFloorFallBlend] of the gap per frame,
/// - rises toward a louder level by at most [noiseFloorRiseFactor] per frame
///   and never above that level, so it can not overtake a signal that is
///   decaying and it needs about [noiseFloorAdaptationFrames] frames to learn
///   a room that became 5x louder.
class NoiseFloorTracker {
  double? _floor;

  /// The current noise estimate, or null before the first frame.
  double? get floor => _floor;

  /// Feeds the level (RMS, 0 to 1) of one analysis frame. Non-finite levels
  /// are ignored.
  void update(double level) {
    if (!level.isFinite) return;
    final clamped = level < noiseFloorEpsilon ? noiseFloorEpsilon : level;
    final current = _floor;
    if (current == null) {
      _floor = clamped;
    } else if (clamped <= current) {
      _floor = current + (clamped - current) * noiseFloorFallBlend;
    } else {
      final risen = current * noiseFloorRiseFactor;
      _floor = risen < clamped ? risen : clamped;
    }
  }

  /// Forgets the floor.
  void reset() => _floor = null;
}
