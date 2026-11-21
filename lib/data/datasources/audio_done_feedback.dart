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

/// The `audioplayers` calls [AudioplayersChimePlayer] needs, as a seam so the
/// replay logic can be tested without the platform channel.
abstract interface class SoundVoice {
  Future<void> setContext(AudioContext context);
  Future<void> setLowLatency();
  Future<void> keepAfterStop();
  Future<void> load(String asset);
  Future<void> stop();
  Future<void> resume();
  Future<void> dispose();
}

/// [SoundVoice] on a real `AudioPlayer`.
class AudioPlayerVoice implements SoundVoice {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> setContext(AudioContext context) =>
      _player.setAudioContext(context);

  @override
  Future<void> setLowLatency() => _player.setPlayerMode(PlayerMode.lowLatency);

  @override
  Future<void> keepAfterStop() => _player.setReleaseMode(ReleaseMode.stop);

  @override
  Future<void> load(String asset) => _player.setSource(AssetSource(asset));

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> dispose() => _player.dispose();
}

/// [ChimePlayer] backed by `audioplayers` in low-latency (SoundPool) mode.
class AudioplayersChimePlayer implements ChimePlayer {
  AudioplayersChimePlayer([SoundVoice? voice])
    : _voice = voice ?? AudioPlayerVoice();

  final SoundVoice _voice;

  @override
  Future<void> configure() async {
    await _voice.setContext(doneChimeAudioContext);
    await _voice.setLowLatency();
    // The default release mode makes the native player release itself on
    // `stop()` and when the sound completes, after which `play()` does nothing
    // (audioplayers_android 5.3.0, WrappedPlayer.stop/onCompletion). With
    // `ReleaseMode.stop` it only stops and rewinds, so it can play again.
    await _voice.keepAfterStop();
    await _voice.load(doneChimeAsset);
  }

  /// `stop()` before `resume()` on purpose: in SoundPool mode the native
  /// player keeps its finished stream id, and `resume()` on it plays nothing.
  /// `stop()` drops the stream, so the following `resume()` starts a new one
  /// from the beginning (audioplayers_android 5.3.0, SoundPoolPlayer.start).
  @override
  Future<void> play() async {
    await _voice.stop();
    await _voice.resume();
  }

  @override
  Future<void> dispose() => _voice.dispose();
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
