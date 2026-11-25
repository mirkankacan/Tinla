import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_format.dart';
import 'package:tinla/domain/entities/entitlement.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/repositories/mic_permission_repository.dart';
import 'package:tinla/domain/repositories/saz_settings_repository.dart';
import 'package:tinla/domain/repositories/tuning_repository.dart';
import 'package:tinla/domain/services/done_feedback.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/domain/usecases/listen_to_pitch.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/tuner_notifier.dart';
import 'package:tinla/presentation/tuner_state.dart';

import '../support/fake_audio.dart';
import '../support/fake_entitlement.dart';

class _TuningRepository implements TuningRepository {
  _TuningRepository([this.id]);
  String? id;

  @override
  Future<String?> readTuningId() async => id;

  @override
  Future<void> writeTuningId(String id) async => this.id = id;
}

class _SazRepository implements SazSettingsRepository {
  @override
  Future<SazSettings> read() async => const SazSettings();

  @override
  Future<void> write(SazSettings settings) async {}
}

class _GrantedMic implements MicPermissionRepository {
  @override
  Future<MicPermissionState> request() async => MicPermissionState.granted;

  @override
  Future<void> openSettings() async {}
}

class _SilentFeedback implements DoneFeedback {
  @override
  Future<void> prepare() async {}

  @override
  Future<void> play() async {}
}

Tuning _byId(String id) => allTunings.firstWhere((tuning) => tuning.id == id);

void main() {
  late FakeAudioInputRepository input;
  late _TuningRepository tuningRepository;
  late FakeEntitlementRepository entitlement;

  ProviderContainer newContainer() {
    final created = ProviderContainer(
      overrides: [
        audioInputRepositoryProvider.overrideWithValue(input),
        listenToPitchProvider.overrideWithValue(
          ListenToPitch(
            input,
            FakePitchDetector(),
            sampleRate: micSampleRate,
            acquisitionFrames: 1,
          ),
        ),
        micPermissionRepositoryProvider.overrideWithValue(_GrantedMic()),
        tuningRepositoryProvider.overrideWithValue(tuningRepository),
        sazSettingsRepositoryProvider.overrideWithValue(_SazRepository()),
        doneFeedbackProvider.overrideWithValue(_SilentFeedback()),
        entitlementRepositoryProvider.overrideWithValue(entitlement),
      ],
    );
    addTearDown(created.dispose);
    return created;
  }

  setUp(() {
    input = FakeAudioInputRepository();
    tuningRepository = _TuningRepository();
    entitlement = FakeEntitlementRepository();
  });

  test('free: a Pro tuning is locked, nothing changes or is saved', () async {
    final container = newContainer();
    final notifier = container.read(tunerProvider.notifier);
    await notifier.start();

    final result = await notifier.selectTuning(_byId('open-c'));

    expect(result, SelectTuningResult.locked);
    expect((container.read(tunerProvider) as Listening).tuning.id, 'standard');
    expect(tuningRepository.id, isNull);
  });

  test('free: a free tuning applies and is saved', () async {
    final container = newContainer();
    final notifier = container.read(tunerProvider.notifier);
    await notifier.start();

    final result = await notifier.selectTuning(_byId('drop-d'));

    expect(result, SelectTuningResult.applied);
    expect(tuningRepository.id, 'drop-d');
  });

  test('pro: a Pro tuning applies', () async {
    entitlement = FakeEntitlementRepository(Entitlement.pro);
    final container = newContainer();
    final notifier = container.read(tunerProvider.notifier);
    await notifier.start();

    final result = await notifier.selectTuning(_byId('open-c'));

    expect(result, SelectTuningResult.applied);
    final state = container.read(tunerProvider) as Listening;
    expect(state.tuning.id, 'open-c');
    expect(state.entitlement, Entitlement.pro);
  });

  test('pro drops to free under a Pro tuning: back to the default', () async {
    entitlement = FakeEntitlementRepository(Entitlement.pro);
    final container = newContainer();
    final notifier = container.read(tunerProvider.notifier);
    await notifier.start();
    await notifier.selectTuning(_byId('baglama-misket'));
    expect(
      (container.read(tunerProvider) as Listening).tuning.id,
      'baglama-misket',
    );

    entitlement.set(Entitlement.free);
    await pumpEventQueue();

    final state = container.read(tunerProvider) as Listening;
    expect(state.tuning.id, 'baglama-bozuk');
    expect(state.entitlement, Entitlement.free);
  });

  test('free: a saved Pro-only id falls back on start', () async {
    tuningRepository = _TuningRepository('open-c');
    final container = newContainer();
    await container.read(tunerProvider.notifier).start();

    expect((container.read(tunerProvider) as Listening).tuning.id, 'standard');
  });

  test('pro: a saved Pro-only id is restored on start', () async {
    tuningRepository = _TuningRepository('open-c');
    entitlement = FakeEntitlementRepository(Entitlement.pro);
    final container = newContainer();
    await container.read(tunerProvider.notifier).start();

    expect((container.read(tunerProvider) as Listening).tuning.id, 'open-c');
  });
}
