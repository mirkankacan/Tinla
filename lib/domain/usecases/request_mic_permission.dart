import '../repositories/mic_permission_repository.dart';

/// Asks for the microphone permission.
class RequestMicPermission {
  RequestMicPermission(this._repository);

  final MicPermissionRepository _repository;

  /// The resulting permission state.
  Future<MicPermissionState> call() => _repository.request();
}
