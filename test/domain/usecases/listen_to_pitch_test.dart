import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/pitch_frame.dart';
import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/services/pitch_detector.dart';
import 'package:tinla/domain/services/pitch_smoother.dart';
import 'package:tinla/domain/usecases/listen_to_pitch.dart';

import '../../support/fake_audio.dart';

void main() {
  late FakeAudioInputRepository input;
  late ListenToPitch listenToPitch;

  setUp(() {
    input = FakeAudioInputRepository();
    listenToPitch = ListenToPitch(
      input,
      FakePitchDetector(),
      sampleRate: 44100,
    );
  });

  test('emits the smoothed frequency for steady input', () async {
    final values = <double?>[];
    final subscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(values.add);
    input.emitMany(110, defaultAcquisitionFrames + 2);
    await pumpEventQueue();
    // Silent until the pitch has been stable for the acquisition frames.
    expect(values, [
      ...List<double?>.filled(defaultAcquisitionFrames - 1, null),
      110.0,
      110.0,
      110.0,
    ]);
    await subscription.cancel();
  });

  test('smooths with a median over recent frames', () async {
    final values = <double?>[];
    final subscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(values.add);
    input
      ..emitMany(110, defaultAcquisitionFrames)
      ..emit(300);
    await pumpEventQueue();
    expect(values.last, 110.0);
    await subscription.cancel();
  });

  test('emits null once silence outlasts the dropout', () async {
    final values = <double?>[];
    final subscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(values.add);
    input
      ..emitMany(110, defaultAcquisitionFrames)
      ..emitMany(0, 6);
    await pumpEventQueue();
    expect(values[defaultAcquisitionFrames - 1], 110.0);
    expect(values.last, isNull);
    await subscription.cancel();
  });

  test('a null frame before any pitch emits null', () async {
    final values = <double?>[];
    final subscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(values.add);
    input.emit(0);
    await pumpEventQueue();
    expect(values, [null]);
    await subscription.cancel();
  });

  test('a level jump emits a frame flagged as a new sound', () async {
    final detector = _ScriptedDetector();
    final scripted = ListenToPitch(
      input,
      detector,
      sampleRate: 44100,
      acquisitionFrames: 1,
    );
    final frames = <PitchFrame>[];
    final subscription = scripted().listen(frames.add);
    for (final level in [0.1, 0.1, 0.5]) {
      detector.script.add(
        PitchReading(frequency: 110, clarity: 0.95, level: level),
      );
      input.emitWindow(Float32List.fromList(List.filled(8, level)));
    }
    await pumpEventQueue();
    expect(frames.map((frame) => frame.startedNewSound), [false, false, true]);
    await subscription.cancel();
  });

  test('cancelling the stream stops the input', () async {
    final subscription = listenToPitch().listen((_) {});
    await pumpEventQueue();
    expect(input.isListening, isTrue);
    await subscription.cancel();
    expect(input.cancelCount, 1);
  });

  test('each call gets a fresh smoother', () async {
    final first = <double?>[];
    final firstSubscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(first.add);
    input.emitMany(110, defaultAcquisitionFrames);
    await pumpEventQueue();
    await firstSubscription.cancel();

    final second = <double?>[];
    final secondSubscription = listenToPitch()
        .map((frame) => frame.frequency)
        .listen(second.add);
    input.emitMany(220, defaultAcquisitionFrames);
    await pumpEventQueue();
    expect(second.last, 220.0);
    expect(second.where((value) => value != null), hasLength(1));
    await secondSubscription.cancel();
  });

  test('unpitched windows still teach the noise floor their level', () async {
    final detector = _ScriptedDetector();
    final scripted = ListenToPitch(input, detector, sampleRate: 44100);
    final values = <double?>[];
    final subscription = scripted()
        .map((frame) => frame.frequency)
        .listen(values.add);
    // Room noise: no pitch found, window RMS 0.01.
    detector.script.add(null);
    input.emitWindow(Float32List.fromList(List.filled(8, 0.01)));
    // A pitched reading at 1.5x the room level is below the 2x gate.
    detector.script.add(
      const PitchReading(frequency: 110, clarity: 0.95, level: 0.015),
    );
    input.emitWindow(Float32List.fromList(List.filled(8, 0.015)));
    // Stable readings at 3x pass and lock after the acquisition frames.
    for (var i = 0; i < defaultAcquisitionFrames; i++) {
      detector.script.add(
        const PitchReading(frequency: 110, clarity: 0.95, level: 0.03),
      );
      input.emitWindow(Float32List.fromList(List.filled(8, 0.03)));
    }
    await pumpEventQueue();
    expect(values.take(defaultAcquisitionFrames + 1), everyElement(isNull));
    expect(values.last, 110.0);
    await subscription.cancel();
  });
}

class _ScriptedDetector implements PitchDetector {
  final script = <PitchReading?>[];

  @override
  Future<PitchReading?> detect(Float32List samples, int sampleRate) async =>
      script.removeAt(0);
}
