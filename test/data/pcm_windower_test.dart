import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/data/datasources/audio_format.dart';
import 'package:tinla/data/datasources/pcm_windower.dart';

/// Little-endian PCM16 bytes for samples startValue, startValue + 1, ...
Uint8List pcmRamp(int sampleCount, {int startValue = 0}) {
  final data = ByteData(sampleCount * 2);
  for (var i = 0; i < sampleCount; i++) {
    data.setInt16(i * 2, startValue + i, Endian.little);
  }
  return data.buffer.asUint8List();
}

/// Splits [bytes] into chunks of the given byte sizes, cycling through [sizes].
Stream<Uint8List> chunked(Uint8List bytes, List<int> sizes) async* {
  var offset = 0;
  var index = 0;
  while (offset < bytes.length) {
    final size = sizes[index % sizes.length];
    final end = (offset + size).clamp(0, bytes.length);
    yield Uint8List.sublistView(bytes, offset, end);
    offset = end;
    index++;
  }
}

void main() {
  test('window constants are the fixed mic format', () {
    expect(windowSize, 4096);
    expect(hopSize, 2048);
    expect(micSampleRate, 44100);
  });

  test('irregular chunk sizes (1000, 5000, 37 samples, odd) give exact, hopped windows',
      () async {
    const totalSamples = windowSize + hopSize * 3; // 10240 samples -> 4 windows
    final bytes = pcmRamp(totalSamples);

    final windows = await windowPcm16(
      chunked(bytes, [1000, 5000, 37 * 2, 1001, 3]),
    ).toList();

    expect(windows, hasLength(4));
    for (var w = 0; w < windows.length; w++) {
      expect(windows[w], hasLength(windowSize));
      // Ramp value i scales to i / 32768, so window w starts at sample w * hop.
      for (final i in [0, 1, 2047, 2048, 4095]) {
        expect(windows[w][i], closeTo((w * hopSize + i) / 32768, 1e-7),
            reason: 'window $w sample $i');
      }
    }
  });

  test('consecutive windows overlap by exactly hopSize samples', () async {
    final windows = await windowPcm16(
      chunked(pcmRamp(windowSize + hopSize), [777]),
    ).toList();

    expect(windows, hasLength(2));
    expect(windows[1].sublist(0, windowSize - hopSize),
        windows[0].sublist(hopSize));
  });

  test('first window appears only once 4096 samples have arrived', () async {
    final controller = StreamController<Uint8List>(onCancel: () {});
    final received = <Float32List>[];
    final subscription = windowPcm16(controller.stream).listen(received.add);

    controller.add(pcmRamp(windowSize - 1));
    await Future<void>.delayed(Duration.zero);
    expect(received, isEmpty);

    controller.add(pcmRamp(1, startValue: windowSize - 1));
    await Future<void>.delayed(Duration.zero);
    expect(received, hasLength(1));

    await subscription.cancel();
    await controller.close();
  });

  test('a sample split across chunks (one byte at a time) is reassembled',
      () async {
    final bytes = pcmRamp(windowSize, startValue: 300);

    final windows = await windowPcm16(chunked(bytes, [1])).toList();

    expect(windows, hasLength(1));
    expect(windows.single[0], closeTo(300 / 32768, 1e-7));
    expect(windows.single[windowSize - 1],
        closeTo((300 + windowSize - 1) / 32768, 1e-7));
  });

  test('scales 32767, -32768 and 0 into [-1, 1]', () async {
    final data = ByteData(windowSize * 2);
    data.setInt16(0, 32767, Endian.little);
    data.setInt16(2, -32768, Endian.little);
    data.setInt16(4, 0, Endian.little);
    data.setInt16(6, -1, Endian.little);

    final windows = await windowPcm16(
      Stream.value(data.buffer.asUint8List()),
    ).toList();

    final window = windows.single;
    expect(window[0], closeTo(32767 / 32768, 1e-7));
    expect(window[0], lessThan(1.0));
    expect(window[1], -1.0);
    expect(window[2], 0.0);
    expect(window[3], closeTo(-1 / 32768, 1e-9));
  });

  test('closing with a partial window emits nothing', () async {
    final windows = await windowPcm16(
      chunked(pcmRamp(windowSize - 1), [1000]),
    ).toList();
    expect(windows, isEmpty);
  });

  test('closing after full windows does not emit the leftover partial window',
      () async {
    final windows = await windowPcm16(
      chunked(pcmRamp(windowSize + hopSize - 1), [1000]),
    ).toList();
    expect(windows, hasLength(1));
  });

  test('source errors are forwarded as stream errors', () async {
    final controller = StreamController<Uint8List>(onCancel: () {});
    final errors = <Object>[];
    final done = Completer<void>();
    windowPcm16(controller.stream).listen(
      (_) {},
      onError: errors.add,
      onDone: done.complete,
    );

    controller.addError(StateError('mic lost'));
    await controller.close();
    await done.future;

    expect(errors, hasLength(1));
    expect(errors.single, isA<StateError>());
  });

  test('every window is a fresh copy, not a view of the internal buffer',
      () async {
    final windows = await windowPcm16(
      chunked(pcmRamp(windowSize + hopSize * 2), [4096]),
    ).toList();

    expect(windows, hasLength(3));
    // If windows shared storage, later windows would have overwritten the first.
    expect(windows[0][0], 0.0);
    expect(windows[0][windowSize - 1], closeTo((windowSize - 1) / 32768, 1e-7));
    expect(identical(windows[0].buffer, windows[1].buffer), isFalse);
  });

  test('cancelling the subscription cancels the source', () async {
    var cancelled = false;
    final controller = StreamController<Uint8List>(
      onCancel: () => cancelled = true,
    );
    final subscription = windowPcm16(controller.stream).listen((_) {});
    controller.add(pcmRamp(10));
    await Future<void>.delayed(Duration.zero);

    await subscription.cancel();

    expect(cancelled, isTrue);
  });
}
