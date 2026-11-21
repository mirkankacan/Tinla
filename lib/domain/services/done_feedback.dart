/// How long the done chime sounds; must match `assets/sounds/done_chime.wav`.
const doneChimeDuration = Duration(milliseconds: 280);

/// Extra silence after the chime so its tail and room echo fade before the
/// microphone is trusted again.
const doneFeedbackCooldown = Duration(milliseconds: 150);

/// Tells the player that a string just became done.
abstract interface class DoneFeedback {
  /// Loads the sound ahead of the first [play] so the chime starts at once.
  Future<void> prepare();

  /// Plays the chime and a short haptic pulse.
  Future<void> play();
}
