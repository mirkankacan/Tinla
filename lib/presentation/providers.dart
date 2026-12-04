import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ads/ad_banner.dart';
import '../data/datasources/audio_done_feedback.dart';
import '../data/datasources/audio_format.dart';
import '../data/datasources/entitlement_cache.dart';
import '../data/datasources/purchase_gateway.dart';
import '../data/datasources/record_package_recorder_gateway.dart';
import '../data/datasources/wakelock_screen_awake_policy.dart';
import '../data/datasources/yin_pitch_detector.dart';
import '../data/repositories/permission_handler_mic_permission_repository.dart';
import '../data/repositories/play_entitlement_repository.dart';
import '../data/repositories/record_audio_input_repository.dart';
import '../data/repositories/shared_prefs_saz_settings_repository.dart';
import '../data/repositories/shared_prefs_tuning_repository.dart';
import '../domain/repositories/audio_input_repository.dart';
import '../domain/repositories/entitlement_repository.dart';
import '../domain/repositories/mic_permission_repository.dart';
import '../domain/repositories/saz_settings_repository.dart';
import '../domain/repositories/tuning_repository.dart';
import '../domain/services/done_feedback.dart';
import '../domain/services/pitch_detector.dart';
import '../domain/services/screen_awake_policy.dart';
import '../domain/usecases/listen_to_pitch.dart';
import '../domain/usecases/load_saved_tuning.dart';
import '../domain/usecases/observe_entitlement.dart';
import '../domain/usecases/purchase_pro.dart';
import '../domain/usecases/request_mic_permission.dart';
import '../domain/usecases/restore_purchases.dart';
import '../domain/usecases/save_tuning.dart';
import 'ad_slot.dart';
import 'tuner_notifier.dart';
import 'tuner_state.dart';

/// The microphone window source.
final audioInputRepositoryProvider = Provider<AudioInputRepository>(
  (ref) => RecordAudioInputRepository(RecordPackageRecorderGateway()),
);

/// The YIN pitch detector.
final pitchDetectorProvider = Provider<PitchDetector>(
  (ref) => YinPitchDetector(),
);

/// The microphone permission access.
final micPermissionRepositoryProvider = Provider<MicPermissionRepository>(
  (ref) => PermissionHandlerMicPermissionRepository(),
);

/// Stored tuning id.
final tuningRepositoryProvider = Provider<TuningRepository>(
  (ref) => SharedPrefsTuningRepository(),
);

/// Stored saz settings.
final sazSettingsRepositoryProvider = Provider<SazSettingsRepository>(
  (ref) => SharedPrefsSazSettingsRepository(),
);

/// Pro purchase state from Google Play.
final entitlementRepositoryProvider = Provider<EntitlementRepository>((ref) {
  final repository = PlayEntitlementRepository(
    InAppPurchaseGateway(),
    EntitlementCache(),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Entitlement stream use case.
final observeEntitlementProvider = Provider<ObserveEntitlement>(
  (ref) => ObserveEntitlement(ref.watch(entitlementRepositoryProvider)),
);

/// Pro purchase use case.
final purchaseProProvider = Provider<PurchasePro>(
  (ref) => PurchasePro(ref.watch(entitlementRepositoryProvider)),
);

/// Purchase restore use case.
final restorePurchasesProvider = Provider<RestorePurchases>(
  (ref) => RestorePurchases(ref.watch(entitlementRepositoryProvider)),
);

/// The AdMob banner; tests replace it.
final bannerBuilderProvider = Provider<BannerBuilder>(
  (ref) =>
      (_) => const AdBanner(),
);

/// Pitch stream use case.
final listenToPitchProvider = Provider<ListenToPitch>(
  (ref) => ListenToPitch(
    ref.watch(audioInputRepositoryProvider),
    ref.watch(pitchDetectorProvider),
    sampleRate: micSampleRate,
  ),
);

/// Microphone permission use case.
final requestMicPermissionProvider = Provider<RequestMicPermission>(
  (ref) => RequestMicPermission(ref.watch(micPermissionRepositoryProvider)),
);

/// Saved tuning restore use case.
final loadSavedTuningProvider = Provider<LoadSavedTuning>(
  (ref) => LoadSavedTuning(ref.watch(tuningRepositoryProvider)),
);

/// Tuning save use case.
final saveTuningProvider = Provider<SaveTuning>(
  (ref) => SaveTuning(ref.watch(tuningRepositoryProvider)),
);

/// Keeps the screen on while the tuner is shown.
final screenAwakePolicyProvider = Provider<ScreenAwakePolicy>(
  (ref) => WakelockScreenAwakePolicy(),
);

/// Chime and haptic pulse for a string that just became done.
final doneFeedbackProvider = Provider<DoneFeedback>((ref) {
  final feedback = AudioDoneFeedback();
  ref.onDispose(feedback.dispose);
  return feedback;
});

/// Monotonic time since the app started; a wall-clock jump cannot move it.
/// Tests replace it with a controllable one.
final clockProvider = Provider<Duration Function()>((ref) {
  final stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsed;
});

/// How long microphone frames are ignored after a done chime starts.
final feedbackMuteProvider = Provider<Duration>(
  (ref) => doneChimeDuration + doneFeedbackCooldown,
);

/// The tuner session state.
final tunerProvider = NotifierProvider<TunerNotifier, TunerState>(
  TunerNotifier.new,
);
