import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/repositories/mic_permission_repository.dart';
import 'package:tinla/domain/services/screen_awake_policy.dart';
import 'package:tinla/domain/services/string_matcher.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/tuner_notifier.dart';
import 'package:tinla/presentation/tuner_state.dart';

/// Loads the bundled Archivo font so text measures like the real app.
Future<void> loadTunerFont() async {
  final loader = FontLoader('Archivo')
    ..addFont(rootBundle.load('assets/fonts/Archivo-Variable.ttf'));
  await loader.load();
}

/// Replaces the real ad banner, which needs the platform plugin.
final Override noAdBanner = bannerBuilderProvider.overrideWithValue(
  (_) => const SizedBox.shrink(),
);

/// A notifier that records calls and shows a state set by the test.
class FakeTunerNotifier extends TunerNotifier {
  FakeTunerNotifier(this._initial);

  final TunerState _initial;

  /// Calls in order, e.g. `selectString(2)`.
  final List<String> calls = [];

  /// The base tuning passed to the last `selectTuning`.
  Tuning? lastSelectedTuning;

  /// What `selectTuning` answers.
  SelectTuningResult selectResult = SelectTuningResult.applied;

  @override
  TunerState build() => _initial;

  /// Shows [next] as if the real notifier had published it.
  void emit(TunerState next) => state = next;

  @override
  Future<void> start() async => calls.add('start');

  @override
  Future<void> stopListening() async => calls.add('stopListening');

  @override
  Future<SelectTuningResult> selectTuning(Tuning tuning) async {
    lastSelectedTuning = tuning;
    calls.add('selectTuning(${tuning.id})');
    return selectResult;
  }

  @override
  Future<void> selectInstrument(Instrument instrument) async =>
      calls.add('selectInstrument(${instrument.name})');

  @override
  Future<void> selectSazSize(SazSize size) async =>
      calls.add('selectSazSize(${size.name})');

  @override
  Future<void> shiftSaz(int deltaSemitones) async =>
      calls.add('shiftSaz($deltaSemitones)');

  @override
  void selectString(int index) => calls.add('selectString($index)');

  @override
  void clearString() => calls.add('clearString');
}

/// A screen-awake policy that records `keepAwake` and `release` in order.
class FakeScreenAwakePolicy implements ScreenAwakePolicy {
  final List<String> calls = [];

  @override
  Future<void> keepAwake() async => calls.add('keepAwake');

  @override
  Future<void> release() async => calls.add('release');
}

/// A permission repository that records `openSettings`.
class FakeMicPermissionRepository implements MicPermissionRepository {
  int openSettingsCalls = 0;

  @override
  Future<MicPermissionState> request() async => MicPermissionState.granted;

  @override
  Future<void> openSettings() async => openSettingsCalls++;
}

/// A `Detected` state for tests.
Detected detectedState({
  required Tuning tuning,
  required int stringIndex,
  required double cents,
  double frequency = 110,
  int? manualStringIndex,
  Set<int> doneIndices = const {},
  SazSettings sazSettings = const SazSettings(),
  bool stale = false,
}) => Detected(
  tuning: tuning,
  manualStringIndex: manualStringIndex,
  frequency: frequency,
  match: MatchResult(stringIndex: stringIndex, cents: cents),
  doneIndices: doneIndices,
  sazSettings: sazSettings,
  stale: stale,
);
