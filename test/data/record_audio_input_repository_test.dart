import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_format.dart';
import 'package:tinla/data/datasources/recorder_gateway.dart';
import 'package:tinla/data/repositories/record_audio_input_repository.dart';

class FakeRecorderGateway implements RecorderGateway {
  late StreamController<Uint8List> controller;
  int startCount = 0;
  int stopCount = 0;
  int? requestedSampleRate;
  int? requestedChannelCount;
  Object? startError;

  @override
  Future<Stream<Uint8List>> startPcm16Stream({
    required int sampleRate,
    required int channelCount,
  }) async {
    startCount++;
    controller = StreamController<Uint8List>(onCancel: () {});
    requestedSampleRate = sampleRate;
    requestedChannelCount = channelCount;
    if (startError case final error?) throw error;
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

/// Gateway whose start completes only when the test says so, and which records
/// the order of start-completed / stop events.
class LateStartRecorderGateway implements RecorderGateway {
  final startCompleter = Completer<Stream<Uint8List>>();
  final events = <String>[];

  @override
  Future<Stream<Uint8List>> startPcm16Stream({
    required int sampleRate,
    required int channelCount,
  }) async {
    final stream = await startCompleter.future;
    events.add('started');
    return stream;
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }
}

Uint8List silence(int sampleCount) => Uint8List(sampleCount * 2);

Future<void> pump() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeRecorderGateway gateway;
  late RecordAudioInputRepository repository;

  setUp(() {
    gateway = FakeRecorderGateway();
    repository = RecordAudioInputRepository(gateway);
  });

  test('the recorder is not started until the stream is listened to', () async {
    repository.windows();
    await pump();
    expect(gateway.startCount, 0);
  });

  test('starts the recorder on first listen at 44100 Hz mono', () async {
    final subscription = repository.windows().listen((_) {});
    await pump();

    expect(gateway.startCount, 1);
    expect(gateway.requestedSampleRate, 44100);
    expect(gateway.requestedSampleRate, micSampleRate);
    expect(gateway.requestedChannelCount, 1);

    await subscription.cancel();
  });

  test('emits 4096-sample windows from recorder bytes', () async {
    final received = <Float32List>[];
    final subscription = repository.windows().listen(received.add);
    await pump();

    gateway.controller.add(silence(windowSize));
    await pump();

    expect(received, hasLength(1));
    expect(received.single, hasLength(windowSize));
    await subscription.cancel();
  });

  test('cancelling the subscription stops the recorder exactly once', () async {
    final subscription = repository.windows().listen((_) {});
    await pump();

    await subscription.cancel();

    expect(gateway.stopCount, 1);
  });

  test('explicit stop() stops the recorder exactly once and ends the stream',
      () async {
    var done = false;
    repository.windows().listen((_) {}, onDone: () => done = true);
    await pump();

    await repository.stop();
    await pump();

    expect(gateway.stopCount, 1);
    expect(done, isTrue);
  });

  test('stop() followed by cancel does not stop twice', () async {
    final subscription = repository.windows().listen((_) {});
    await pump();

    await repository.stop();
    await subscription.cancel();

    expect(gateway.stopCount, 1);
  });

  test('cancel followed by stop() does not stop twice', () async {
    final subscription = repository.windows().listen((_) {});
    await pump();

    await subscription.cancel();
    await repository.stop();

    expect(gateway.stopCount, 1);
  });

  test('stop() without an active stream does nothing', () async {
    await repository.stop();
    expect(gateway.stopCount, 0);
  });

  test('a second windows() while one is active throws StateError', () async {
    final subscription = repository.windows().listen((_) {});
    await pump();

    expect(
      () => repository.windows(),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        contains('already active'),
      )),
    );

    await subscription.cancel();
  });

  test('windows() can be called again after the previous one was cancelled',
      () async {
    final first = repository.windows().listen((_) {});
    await pump();
    await first.cancel();

    final second = repository.windows().listen((_) {});
    await pump();

    expect(gateway.startCount, 2);
    await second.cancel();
    expect(gateway.stopCount, 2);
  });

  test('a recorder start failure propagates as a stream error', () async {
    gateway.startError = StateError('no microphone');
    final errors = <Object>[];
    final done = Completer<void>();
    repository.windows().listen(
          (_) {},
          onError: errors.add,
          onDone: done.complete,
        );

    await done.future;

    expect(errors.single, isA<StateError>());
    // Nothing was started, so there is nothing to stop; a new stream is allowed.
    expect(gateway.stopCount, 0);
    gateway.startError = null;
    final retry = repository.windows().listen((_) {});
    await pump();
    expect(gateway.startCount, 2);
    await retry.cancel();
  });

  test('a recorder stream error propagates to the consumer', () async {
    final errors = <Object>[];
    final subscription =
        repository.windows().listen((_) {}, onError: errors.add);
    await pump();

    gateway.controller.addError(StateError('route lost'));
    await pump();

    expect(errors.single, isA<StateError>());
    await subscription.cancel();
  });

  test('the recorder ending on its own closes the stream and stops once',
      () async {
    var done = false;
    repository.windows().listen((_) {}, onDone: () => done = true);
    await pump();

    await gateway.controller.close();
    await pump();

    expect(done, isTrue);
    expect(gateway.stopCount, 1);
  });

  group('cancelled while the recorder is still starting', () {
    late LateStartRecorderGateway lateGateway;
    late RecordAudioInputRepository lateRepository;

    setUp(() {
      lateGateway = LateStartRecorderGateway();
      lateRepository = RecordAudioInputRepository(lateGateway);
    });

    test('cancel before start completes leaves no recorder running', () async {
      final subscription = lateRepository.windows().listen((_) {});
      await pump();

      await subscription.cancel();
      lateGateway.startCompleter.complete(const Stream<Uint8List>.empty());
      await pump();

      expect(lateGateway.events, contains('started'));
      expect(lateGateway.events.last, 'stop');
      expect(lateGateway.events.indexOf('started'),
          lessThan(lateGateway.events.lastIndexOf('stop')));
    });

    test('stop() before start completes leaves no recorder running', () async {
      lateRepository.windows().listen((_) {});
      await pump();

      await lateRepository.stop();
      lateGateway.startCompleter.complete(const Stream<Uint8List>.empty());
      await pump();

      expect(lateGateway.events, contains('started'));
      expect(lateGateway.events.last, 'stop');
      expect(lateGateway.events.indexOf('started'),
          lessThan(lateGateway.events.lastIndexOf('stop')));
    });
  });
}
