import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/repositories/tuning_repository.dart';

/// [TuningRepository] backed by `shared_preferences`.
class SharedPrefsTuningRepository implements TuningRepository {
  static const String _key = 'tuning_id';

  @override
  Future<String?> readTuningId() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> writeTuningId(String id) async {
    await (await SharedPreferences.getInstance()).setString(_key, id);
  }
}
