import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/services/pitch_detector.dart';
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
    final subscription = listenToPitch().listen(values.add);
    input.emitMany(110, 3);
    await pumpEventQueue();
    expect(values, [110.0, 110.0, 110.0]);
    await subscription.cancel();
  });

  test('smooths with a median over recent frames', () async {
    final values = <double?>[];
    final subscription = listenToPitch().listen(values.add);
    input
      ..emit(110)
      ..emit(110)
      ..emit(300);
    await pumpEventQueue();
    expect(values.last, 110.0);
    await subscription.cancel();
  });

  test('emits null once silence outlasts the dropout', () async {
    final values = <double?>[];
    final subscription = listenToPitch().listen(values.add);
    input
      ..emitMany(110, 2)
      ..emitMany(0, 6);
    await pumpEventQueue();
    expect(values.last, isNull);
    await subscription.cancel();
  });

  test('a null frame before any pitch emits null', () async {
    final values = <double?>[];
    final subscription = listenToPitch().listen(values.add);
    input.emit(0);
    await pumpEventQueue();
    expect(values, [null]);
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
    final firstSubscription = listenToPitch().listen(first.add);
    input.emitMany(110, 5);
    await pumpEventQueue();
    await firstSubscription.cancel();

    final second = <double?>[];
    final secondSubscription = listenToPitch().listen(second.add);
    input.emit(220);
    await pumpEventQueue();
    expect(second, [220.0]);
    await secondSubscription.cancel();
  });

  test('unpitched windows still teach the noise floor their level', () async {
    final detector = _ScriptedDetector();
    final scripted = ListenToPitch(input, detector, sampleRate: 44100);
    final values = <double?>[];
    final subscription = scripted().listen(values.add);
    // Room noise: no pitch found, window RMS 0.01.
    detector.script.add(null);
    input.emitWindow(Float32List.fromList(List.filled(8, 0.01)));
    // A pitched reading at 1.5x the room level is below the 2x gate.
    detector.script.add(
      const PitchReading(frequency: 110, clarity: 0.95, level: 0.015),
    );
    input.emitWindow(Float32List.fromList(List.filled(8, 0.015)));
    // One at 3x passes.
    detector.script.add(
      const PitchReading(frequency: 110, clarity: 0.95, level: 0.03),
    );
    input.emitWindow(Float32List.fromList(List.filled(8, 0.03)));
    await pumpEventQueue();
    expect(values, [null, null, 110.0]);
    await subscription.cancel();
  });
}

class _ScriptedDetector implements PitchDetector {
  final script = <PitchReading?>[];

  @override
  Future<PitchReading?> detect(Float32List samples, int sampleRate) async =>
      script.removeAt(0);
}
