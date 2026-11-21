import 'package:wakelock_plus/wakelock_plus.dart';

import '../../domain/services/screen_awake_policy.dart';

/// [ScreenAwakePolicy] backed by `wakelock_plus`.
///
/// No error handling on purpose: on Android the plugin does not throw when no
/// activity is attached (it applies the request when one attaches), so there
/// is no expected failure to absorb.
class WakelockScreenAwakePolicy implements ScreenAwakePolicy {
  WakelockScreenAwakePolicy({
    Future<void> Function({required bool enable})? toggle,
  }) : _toggle = toggle ?? WakelockPlus.toggle;

  final Future<void> Function({required bool enable}) _toggle;

  @override
  Future<void> keepAwake() => _toggle(enable: true);

  @override
  Future<void> release() => _toggle(enable: false);
}
