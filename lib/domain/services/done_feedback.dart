/// How long the done chime sounds; must match `assets/sounds/done_chime.wav`.
const doneChimeDuration = Duration(milliseconds: 280);

/// Extra silence after the chime so its tail and room echo fade before the
/// microphone is trusted again.
const doneFeedbackCooldown = Duration(milliseconds: 150);

/// Tells the player that a string just became done.
abstract interface class DoneFeedback {
  /// Plays the chime and a short haptic pulse.
  Future<void> play();
}
