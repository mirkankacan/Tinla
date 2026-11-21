import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/wakelock_screen_awake_policy.dart';

void main() {
  test('keepAwake and release toggle the wakelock', () async {
    final toggles = <bool>[];
    final policy = WakelockScreenAwakePolicy(
      toggle: ({required enable}) async => toggles.add(enable),
    );
    await policy.keepAwake();
    await policy.release();
    expect(toggles, [true, false]);
  });
}
