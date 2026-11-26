import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/intro/intro_timeline.dart';

Iterable<IntroFrame> _storyboard() sync* {
  for (var ms = 0; ms <= introDuration.inMilliseconds; ms += 5) {
    yield introFrame(Duration(milliseconds: ms));
  }
}

void main() {
  test('starts as the still splash logo', () {
    for (final t in [Duration.zero, const Duration(seconds: -1)]) {
      final frame = introFrame(t);
      expect(frame.bends, everyElement(0));
      expect(frame.lit, everyElement(isFalse));
      expect(frame.swayDegrees, 0);
      expect(frame.curlDraw, 1);
      expect(frame.lift, 0);
      expect(frame.overlayOpacity, 1);
    }
  });

  test('ends settled, with the wordmark up and the overlay gone', () {
    for (final t in [introDuration, introDuration * 2]) {
      final frame = introFrame(t);
      expect(frame.bends, everyElement(closeTo(0, 0.1)));
      expect(frame.lit, everyElement(isFalse));
      expect(frame.curlDraw, 1);
      expect(frame.lift, 1);
      expect(frame.overlayOpacity, 0);
    }
  });

  test('the strings are plucked one after another, first to last', () {
    final order = <int>[];
    for (final frame in _storyboard()) {
      for (var string = 0; string < introStringCount; string++) {
        if (frame.lit[string] && !order.contains(string)) order.add(string);
      }
    }
    expect(order, [0, 1, 2, 3, 4, 5]);
  });

  test('every string really bends and values stay in range', () {
    final peak = List<double>.filled(introStringCount, 0);
    for (final frame in _storyboard()) {
      for (var string = 0; string < introStringCount; string++) {
        final bend = frame.bends[string].abs();
        if (bend > peak[string]) peak[string] = bend;
      }
      expect(frame.curlDraw, inInclusiveRange(0, 1));
      expect(frame.lift, inInclusiveRange(0, 1));
      expect(frame.overlayOpacity, inInclusiveRange(0, 1));
    }
    expect(peak, everyElement(inInclusiveRange(4, 7)));
  });

  test('the overlay only fades after the wordmark is fully shown', () {
    for (final frame in _storyboard()) {
      if (frame.overlayOpacity < 1) expect(frame.lift, 1);
    }
  });
}
