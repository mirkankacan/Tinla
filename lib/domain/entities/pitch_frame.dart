/// One analysis frame as the tuner sees it: a smoothed frequency or none.
class PitchFrame {
  const PitchFrame(this.frequency, {this.startedNewSound = false});

  /// Smoothed frequency in Hz, or null when there is no usable pitch.
  final double? frequency;

  /// True when this frame began a new pluck: the previous reading is kept on
  /// screen, faded, and its hold starts over until the new pitch is locked.
  final bool startedNewSound;
}
