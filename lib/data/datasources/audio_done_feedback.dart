import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import '../../domain/services/done_feedback.dart';

/// Asset path relative to `assets/`, as `AssetSource` expects.
const doneChimeAsset = 'sounds/done_chime.wav';

/// The player context that keeps the chime from disturbing the microphone.
///
/// The tuner records while the chime plays, so the player must not request
/// audio focus: focus would make the system pause or duck other audio, and
/// can end the recording of an app that has not asked for it. The usage and
/// content types mark it as a short UI sound. Android only; iOS is out of
/// scope for this app.
final doneChimeAudioContext = AudioContext(
  android: AudioContextAndroid(
    audioFocus: AndroidAudioFocus.none,
    usageType: AndroidUsageType.assistanceSonification,
    contentType: AndroidContentType.sonification,
  ),
);

/// One configured sound that can be played repeatedly.
abstract interface class ChimePlayer {
  /// Sets the audio context and loads the chime; must finish before [play].
  Future<void> configure();

  /// Plays the chime from the start.
  Future<void> play();

  /// Releases the native resources.
  Future<void> dispose();
}

/// [ChimePlayer] backed by `audioplayers` in low-latency mode.
class AudioplayersChimePlayer implements ChimePlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> configure() async {
    await _player.setAudioContext(doneChimeAudioContext);
    await _player.setPlayerMode(PlayerMode.lowLatency);
    await _player.setSource(AssetSource(doneChimeAsset));
  }

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> dispose() => _player.dispose();
}

/// [DoneFeedback] that plays a bundled chime and a haptic pulse together.
///
/// A failure in either part propagates to the caller; the other part still
/// runs. The player is created, configured and loaded once; it is only kept
/// after configuration succeeded, so a failed setup is retried and never
/// plays with the default (audio-focus taking) context.
class AudioDoneFeedback implements DoneFeedback {
  AudioDoneFeedback({
    ChimePlayer Function()? createPlayer,
    Future<void> Function()? pulse,
  }) : _createPlayer = createPlayer ?? AudioplayersChimePlayer.new,
       _pulse = pulse ?? HapticFeedback.mediumImpact;

  final ChimePlayer Function() _createPlayer;
  final Future<void> Function() _pulse;
  Future<ChimePlayer>? _ready;

  @override
  Future<void> prepare() => _player();

  @override
  Future<void> play() => Future.wait([_pulse(), _playChime()]);

  Future<void> _playChime() async => (await _player()).play();

  /// Shared by concurrent callers; cleared again when setup fails.
  Future<ChimePlayer> _player() => _ready ??= _configure();

  Future<ChimePlayer> _configure() async {
    final player = _createPlayer();
    try {
      await player.configure();
    } catch (_) {
      _ready = null;
      await player.dispose();
      rethrow;
    }
    return player;
  }

  /// Releases the native player.
  Future<void> dispose() async {
    final ready = _ready;
    _ready = null;
    if (ready != null) await (await ready).dispose();
  }
}
