import 'dart:async';
import 'dart:typed_data';

import '../../domain/repositories/audio_input_repository.dart';
import '../datasources/audio_format.dart';
import '../datasources/pcm_windower.dart';
import '../datasources/recorder_gateway.dart';

/// [AudioInputRepository] that windows the mono PCM16 stream of a [RecorderGateway].
class RecordAudioInputRepository implements AudioInputRepository {
  RecordAudioInputRepository(this._gateway);

  static const int _channelCount = 1;

  final RecorderGateway _gateway;
  StreamController<Float32List>? _active;
  StreamSubscription<Float32List>? _source;
  bool _recorderRunning = false;

  @override
  Stream<Float32List> windows() {
    if (_active != null) {
      throw StateError(
        'An audio window stream is already active. Cancel it or call stop() first.',
      );
    }
    final controller = StreamController<Float32List>(
      onListen: _start,
      onCancel: () => _shutdown(closeController: false),
    );
    _active = controller;
    return controller.stream;
  }

  @override
  Future<void> stop() => _shutdown(closeController: true);

  Future<void> _start() async {
    final controller = _active!;
    _recorderRunning = true;
    final Stream<Uint8List> bytes;
    try {
      bytes = await _gateway.startPcm16Stream(
        sampleRate: micSampleRate,
        channelCount: _channelCount,
      );
    } on Object catch (error, stackTrace) {
      // Forwarded to the stream consumer below, not silenced.
      // Not started, so nothing to stop: report the failure and free the slot.
      _recorderRunning = false;
      if (identical(_active, controller)) _active = null;
      controller.addError(error, stackTrace);
      await controller.close();
      return;
    }
    if (!identical(_active, controller)) {
      // Cancelled while starting: _shutdown's stop() ran before the recorder
      // was actually up, so stop it now (gateway stop() is idempotent).
      await _gateway.stop();
      return;
    }
    _source = windowPcm16(bytes).listen(
      controller.add,
      onError: controller.addError,
      onDone: () => _shutdown(closeController: true),
    );
  }

  Future<void> _shutdown({required bool closeController}) async {
    final controller = _active;
    if (controller == null) return;
    _active = null;
    final source = _source;
    _source = null;
    await source?.cancel();
    if (_recorderRunning) {
      _recorderRunning = false;
      await _gateway.stop();
    }
    if (closeController) await controller.close();
  }
}
