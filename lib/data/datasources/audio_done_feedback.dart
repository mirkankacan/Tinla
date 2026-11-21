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
/// content types mark it as a short UI sound.
final doneChimeAudioContext = AudioContext(
  android: AudioContextAndroid(
    audioFocus: AndroidAudioFocus.none,
    usageType: AndroidUsageType.assistanceSonification,
    contentType: AndroidContentType.sonification,
  ),
);

/// [DoneFeedback] that plays a bundled chime and a haptic pulse together.
///
/// A failure in either part propagates to the caller; the other part still
/// runs.
class AudioDoneFeedback implements DoneFeedback {
  AudioDoneFeedback({
    this._playChime,
    Future<void> Function()? pulse,
  }) : _pulse = pulse ?? HapticFeedback.mediumImpact;

  final Future<void> Function()? _playChime;
  final Future<void> Function() _pulse;
  AudioPlayer? _player;

  @override
  Future<void> play() => Future.wait([_pulse(), (_playChime ?? _playAsset)()]);

  Future<void> _playAsset() async {
    var player = _player;
    if (player == null) {
      player = AudioPlayer();
      _player = player;
      await player.setAudioContext(doneChimeAudioContext);
      await player.setPlayerMode(PlayerMode.lowLatency);
    }
    await player.play(AssetSource(doneChimeAsset));
  }

  /// Releases the native player.
  Future<void> dispose() async => _player?.dispose();
}
