/// One analysis frame as the tuner sees it: a smoothed frequency or none.
class PitchFrame {
  const PitchFrame(this.frequency, {this.startedNewSound = false});

  /// Smoothed frequency in Hz, or null when there is no usable pitch.
  final double? frequency;

  /// True when this frame began a new sound (a pluck, a voice): whatever was
  /// shown before is stale and must not be held on screen.
  final bool startedNewSound;
}
