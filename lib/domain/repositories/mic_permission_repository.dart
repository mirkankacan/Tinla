/// Outcome of a microphone permission request.
enum MicPermissionState {
  /// The app may record.
  granted,

  /// The user refused; asking again can still show the system dialog.
  denied,

  /// The system will not show the dialog again; only app settings can change it.
  permanentlyDenied,
}

/// Microphone permission access.
abstract interface class MicPermissionRepository {
  /// Asks for the permission (showing the system dialog if allowed) and returns the resulting state.
  Future<MicPermissionState> request();

  /// Opens the system settings page of this app.
  Future<void> openSettings();
}
