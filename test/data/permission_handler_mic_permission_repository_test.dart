import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tinla/data/repositories/permission_handler_mic_permission_repository.dart';
import 'package:tinla/domain/repositories/mic_permission_repository.dart';

void main() {
  group('micPermissionStateFrom', () {
    const expected = {
      PermissionStatus.granted: MicPermissionState.granted,
      PermissionStatus.denied: MicPermissionState.denied,
      PermissionStatus.permanentlyDenied: MicPermissionState.permanentlyDenied,
      PermissionStatus.restricted: MicPermissionState.denied,
      PermissionStatus.limited: MicPermissionState.denied,
      PermissionStatus.provisional: MicPermissionState.denied,
    };

    test('covers every PermissionStatus value', () {
      expect(expected.keys.toSet(), PermissionStatus.values.toSet());
    });

    for (final status in PermissionStatus.values) {
      test('maps $status', () {
        expect(micPermissionStateFrom(status), expected[status]);
      });
    }
  });

  test('request() maps the status returned by the injected request', () async {
    final repository = PermissionHandlerMicPermissionRepository(
      requestMicrophone: () async => PermissionStatus.permanentlyDenied,
      openSettings: () async => true,
    );
    expect(await repository.request(), MicPermissionState.permanentlyDenied);
  });

  test('openSettings() calls the injected opener', () async {
    var calls = 0;
    final repository = PermissionHandlerMicPermissionRepository(
      requestMicrophone: () async => PermissionStatus.granted,
      openSettings: () async {
        calls++;
        return true;
      },
    );
    await repository.openSettings();
    expect(calls, 1);
  });
}
