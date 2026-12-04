import 'package:shared_preferences/shared_preferences.dart';

/// Remembers a granted Pro purchase, so an offline start is Pro at once.
class EntitlementCache {
  static const _key = 'entitlement_pro';

  /// Whether a Pro purchase was granted on this device before.
  Future<bool> readPro() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  /// Records a granted Pro purchase.
  Future<void> writePro() async =>
      (await SharedPreferences.getInstance()).setBool(_key, true);
}
