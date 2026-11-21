/// Keeps the screen on while the tuner is in the foreground.
abstract interface class ScreenAwakePolicy {
  /// Stops the screen from turning off.
  Future<void> keepAwake();

  /// Lets the screen turn off normally again.
  Future<void> release();
}
