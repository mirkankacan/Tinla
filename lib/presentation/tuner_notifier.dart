import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/entities/entitlement.dart';
import '../domain/entities/pitch_frame.dart';
import '../domain/entities/saz_settings.dart';
import '../domain/entities/tuning.dart';
import '../domain/repositories/mic_permission_repository.dart';
import '../domain/repositories/saz_settings_repository.dart';
import '../domain/services/done_feedback.dart';
import '../domain/services/pitch_smoother.dart' show defaultWarmMemoryFrames;
import '../domain/services/string_done_tracker.dart';
import '../domain/services/string_matcher.dart';
import '../domain/services/tier_policy.dart';
import '../domain/tunings.dart';
import '../domain/usecases/listen_to_pitch.dart';
import '../domain/usecases/load_saved_tuning.dart';
import '../domain/usecases/observe_entitlement.dart';
import '../domain/usecases/request_mic_permission.dart';
import '../domain/usecases/save_tuning.dart';
import 'providers.dart';
import 'tuner_state.dart';

/// How many analysis frames (about 46 ms each, so about 1 s) the last reading
/// stays on screen after the pitch is lost.
const displayHoldFrames = 22;

/// Whether [TunerNotifier.selectTuning] changed the tuning.
enum SelectTuningResult {
  /// The tuning is now active.
  applied,

  /// Pro only: nothing changed, the UI should offer the paywall.
  locked,
}

/// Owns the tuner session: mic stream, selection, matching and persistence.
class TunerNotifier extends Notifier<TunerState> {
  final StringDoneTracker _tracker = StringDoneTracker();
  StreamSubscription<PitchFrame>? _subscription;

  /// Free until the entitlement source says otherwise: a locked tuning is never
  /// shown to someone who has not paid.
  Entitlement _entitlement = Entitlement.free;

  /// Completes with the first entitlement value, so a Pro user's saved tuning
  /// is not reset by a read that runs before it arrives.
  final Completer<void> _entitlementReady = Completer<void>();
  int _session = 0;
  Tuning _baseTuning = standardTuning;
  SazSettings _sazSettings = const SazSettings();
  int? _manualStringIndex;
  double? _frequency;

  /// Last real frequency, shown (stale) for [displayHoldFrames] after a loss.
  double? _heldFrequency;
  int _holdFramesLeft = 0;

  /// Frames since the last real frequency. A pluck restarts the hold only while
  /// this is within [defaultWarmMemoryFrames]: beyond that the smoother can no
  /// longer warm start, and speech or handling noise must not keep an old
  /// reading on screen for ever.
  int _framesWithoutPitch = 0;
  Set<int> _doneIndices = const {};

  /// Microphone frames before this instant are ignored: the done chime sounds
  /// until then and the speaker must not be heard as a pitch.
  Duration _mutedUntil = Duration.zero;

  /// True from the chime request until [DoneFeedback.play] has completed.
  bool _chimePlaying = false;

  ListenToPitch get _listenToPitch => ref.read(listenToPitchProvider);
  RequestMicPermission get _requestMicPermission =>
      ref.read(requestMicPermissionProvider);
  LoadSavedTuning get _loadSavedTuning => ref.read(loadSavedTuningProvider);
  DoneFeedback get _doneFeedback => ref.read(doneFeedbackProvider);
  Duration Function() get _now => ref.read(clockProvider);
  Duration get _feedbackMute => ref.read(feedbackMuteProvider);
  SaveTuning get _saveTuning => ref.read(saveTuningProvider);
  ObserveEntitlement get _observeEntitlement =>
      ref.read(observeEntitlementProvider);
  SazSettingsRepository get _sazRepository =>
      ref.read(sazSettingsRepositoryProvider);

  /// Matching tuning: baglama is transposed by the saz offset, guitar never.
  Tuning get _effectiveTuning => _baseTuning.instrument == Instrument.baglama
      ? _baseTuning.transposedBy(_sazSettings.totalOffset)
      : _baseTuning;

  @override
  TunerState build() {
    // A failing billing source must not stop the tuner: it stays free.
    final entitlementSubscription = _observeEntitlement().listen(
      _onEntitlement,
      onError: (Object _) => _markEntitlementReady(),
    );
    ref.onDispose(() {
      _session++;
      unawaited(_subscription?.cancel());
      unawaited(entitlementSubscription.cancel());
    });
    return Listening(
      tuning: _baseTuning,
      manualStringIndex: null,
      doneIndices: const {},
    );
  }

  /// Restores saved settings, asks for the microphone and starts listening.
  Future<void> start() async {
    final session = ++_session;
    await _cancelSubscription();
    await _entitlementReady.future;
    // Not persisted: the saved Pro tuning returns once Pro is back.
    final tuning = resolveAvailable(await _loadSavedTuning(), _entitlement);
    final sazSettings = await _sazRepository.read();
    final permission = await _requestMicPermission();
    if (session != _session) return;

    if (permission != MicPermissionState.granted) {
      state = PermissionRequired(
        permanentlyDenied: permission == MicPermissionState.permanentlyDenied,
      );
      return;
    }
    _baseTuning = tuning;
    _sazSettings = sazSettings;
    _manualStringIndex = null;
    _mutedUntil = Duration.zero;
    _clearPitch();
    state = _buildState();
    _subscription = _listenToPitch().listen(_onFrame, onError: _onMicError);
    unawaited(_report(_doneFeedback.prepare, 'while preparing the chime'));
  }

  /// Stops the microphone and clears the pitch; call it when the app pauses.
  Future<void> stopListening() async {
    _session++;
    await _cancelSubscription();
    _clearPitch();
    _publish();
  }

  /// Switches to [tuning] and persists its id.
  ///
  /// Takes the BASE tuning (from `tuningsFor`), never `state.tuning`, which is
  /// the saz-transposed effective tuning for baglama.
  ///
  /// A tuning the user has not unlocked changes nothing and returns
  /// [SelectTuningResult.locked].
  Future<SelectTuningResult> selectTuning(Tuning tuning) async {
    await _entitlementReady.future;
    if (!isTuningAvailable(tuning, _entitlement)) {
      return SelectTuningResult.locked;
    }
    _baseTuning = tuning;
    _manualStringIndex = null;
    _endHold();
    _resetDone();
    _publish();
    await _saveTuning(tuning);
    return SelectTuningResult.applied;
  }

  /// Switches to the default tuning of [instrument] and persists it.
  Future<void> selectInstrument(Instrument instrument) =>
      selectTuning(defaultTuningFor(instrument));

  /// Selects a saz size and persists the settings.
  Future<void> selectSazSize(SazSize size) =>
      _changeSaz(_sazSettings.withSize(size));

  /// Shifts the saz by [deltaSemitones] for the current size and persists it.
  Future<void> shiftSaz(int deltaSemitones) =>
      _changeSaz(_sazSettings.shiftedBy(deltaSemitones));

  /// Locks matching to one string.
  void selectString(int index) {
    final count = _effectiveTuning.strings.length;
    if (index < 0 || index >= count) {
      throw ArgumentError.value(index, 'index', 'must be in 0..${count - 1}');
    }
    _manualStringIndex = index;
    _endHold();
    _publish();
  }

  /// Returns to automatic string matching.
  void clearString() {
    _manualStringIndex = null;
    _endHold();
    _publish();
  }

  Future<void> _changeSaz(SazSettings settings) async {
    _sazSettings = settings;
    _endHold();
    _resetDone();
    _publish();
    await _sazRepository.write(settings);
  }

  void _markEntitlementReady() {
    if (!_entitlementReady.isCompleted) _entitlementReady.complete();
  }

  void _onEntitlement(Entitlement next) {
    _entitlement = next;
    _markEntitlementReady();
    if (!isTuningAvailable(_baseTuning, next)) {
      // Pro dropped away under a Pro tuning: back to the default, not persisted.
      _baseTuning = resolveAvailable(_baseTuning, next);
      _manualStringIndex = null;
      _endHold();
      _resetDone();
    }
    _publish();
  }

  void _onMicError(Object error) {
    _session++;
    unawaited(_cancelSubscription());
    _clearPitch();
    state = MicUnavailable(error: error);
  }

  void _onFrame(PitchFrame frame) {
    if (_chimePlaying || _now() < _mutedUntil) return;
    final frequency = frame.frequency;
    if (frequency == null) _framesWithoutPitch++;
    if (frequency != null) {
      _endHold();
    } else if (frame.startedNewSound &&
        _framesWithoutPitch <= defaultWarmMemoryFrames) {
      // A new pluck is not a new process: the reading stays on screen, faded,
      // and the hold starts over until the new lock replaces it (or the hold
      // runs out). Plucking the same string again continues from here.
      final shown = _frequency ?? (_holdFramesLeft > 0 ? _heldFrequency : null);
      if (shown != null) {
        _heldFrequency = shown;
        _holdFramesLeft = displayHoldFrames;
      }
    } else if (_frequency != null) {
      _heldFrequency = _frequency;
      _holdFramesLeft = displayHoldFrames;
    }
    _frequency = frequency;
    // Only a real frequency feeds the done tracker; a held one never does.
    final match = _match();
    final previousDone = _doneIndices;
    _doneIndices = _tracker.update(
      stringIndex: match?.stringIndex,
      cents: match?.cents,
    );
    _publish();
    if (frequency == null && _holdFramesLeft > 0) _holdFramesLeft--;
    if (_doneIndices.difference(previousDone).isNotEmpty) _celebrate();
  }

  /// Starts the chime and mutes the microphone frames until it has faded.
  ///
  /// The window is armed now and again when playback completes: the first
  /// play may spend a while loading, so the sound can start well after the
  /// request. Frames stay muted for the whole playback in between.
  void _celebrate() {
    _mutedUntil = _now() + _feedbackMute;
    _chimePlaying = true;
    unawaited(
      _report(
        _doneFeedback.play,
        'while playing the done feedback',
      ).whenComplete(() {
        _chimePlaying = false;
        _mutedUntil = _now() + _feedbackMute;
      }),
    );
  }

  /// A failed chime must not break tuning, so it is reported rather than
  /// thrown: `FlutterError.reportError` reaches the global error handler and
  /// the log, unlike a swallowed exception.
  Future<void> _report(Future<void> Function() action, String when) async {
    try {
      await action();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'tinla',
          context: ErrorDescription(when),
        ),
      );
    }
  }

  MatchResult? _match([double? frequency]) {
    frequency ??= _frequency;
    if (frequency == null) return null;
    final tuning = _effectiveTuning;
    final manual = _manualStringIndex;
    return manual == null
        ? matchAuto(tuning, frequency)
        : matchManual(tuning, manual, frequency);
  }

  /// Updates the state from the stored selection, unless there is no microphone.
  void _publish() {
    if (state is PermissionRequired || state is MicUnavailable) return;
    state = _buildState();
  }

  TunerState _buildState() {
    final tuning = _effectiveTuning;
    final stale = _frequency == null;
    final frequency =
        _frequency ?? (_holdFramesLeft > 0 ? _heldFrequency : null);
    final match = _match(frequency);
    return frequency == null || match == null
        ? Listening(
            tuning: tuning,
            manualStringIndex: _manualStringIndex,
            doneIndices: _doneIndices,
            sazSettings: _sazSettings,
            entitlement: _entitlement,
          )
        : Detected(
            tuning: tuning,
            manualStringIndex: _manualStringIndex,
            frequency: frequency,
            match: match,
            doneIndices: _doneIndices,
            sazSettings: _sazSettings,
            stale: stale,
            entitlement: _entitlement,
          );
  }

  void _endHold() {
    _heldFrequency = null;
    _holdFramesLeft = 0;
    _framesWithoutPitch = 0;
  }

  void _clearPitch() {
    _frequency = null;
    _endHold();
    _resetDone();
  }

  void _resetDone() {
    _tracker.reset();
    _doneIndices = const {};
  }

  Future<void> _cancelSubscription() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }
}
