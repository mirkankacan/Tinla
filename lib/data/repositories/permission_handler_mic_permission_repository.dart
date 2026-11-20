import 'package:permission_handler/permission_handler.dart';

import '../../domain/repositories/mic_permission_repository.dart';

/// Maps a `permission_handler` status to the domain state.
///
/// `restricted`, `limited` and `provisional` are iOS (or photo-picker) concepts
/// and do not occur for the microphone on Android; they are treated as denied.
MicPermissionState micPermissionStateFrom(PermissionStatus status) {
  return switch (status) {
    PermissionStatus.granted => MicPermissionState.granted,
    PermissionStatus.permanentlyDenied => MicPermissionState.permanentlyDenied,
    PermissionStatus.denied ||
    PermissionStatus.restricted ||
    PermissionStatus.limited ||
    PermissionStatus.provisional =>
      MicPermissionState.denied,
  };
}

/// [MicPermissionRepository] backed by `permission_handler`.
class PermissionHandlerMicPermissionRepository
    implements MicPermissionRepository {
  PermissionHandlerMicPermissionRepository({
    Future<PermissionStatus> Function()? requestMicrophone,
    Future<bool> Function()? openSettings,
  })  : _requestMicrophone =
            requestMicrophone ?? (() => Permission.microphone.request()),
        _openSettings = openSettings ?? openAppSettings;

  final Future<PermissionStatus> Function() _requestMicrophone;
  final Future<bool> Function() _openSettings;

  @override
  Future<MicPermissionState> request() async =>
      micPermissionStateFrom(await _requestMicrophone());

  @override
  Future<void> openSettings() async {
    await _openSettings();
  }
}
