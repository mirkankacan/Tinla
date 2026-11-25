import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/intro/intro_timeline.dart';

void main() {
  test('starts on the logo with nothing plucked', () {
    final frame = introFrame(Duration.zero);
    expect(frame.logoOpacity, 1);
    expect(frame.headstockOpacity, 0);
    expect(frame.activeString, isNull);
    expect(frame.doneCount, 0);
    expect(frame.catOpacity, 0);
    expect(frame.overlayOpacity, 1);
  });

  test('ends with every string done, the cat shown and the overlay gone', () {
    for (final t in [introDuration, introDuration * 2]) {
      final frame = introFrame(t);
      expect(frame.doneCount, introStringCount);
      expect(frame.activeString, isNull);
      expect(frame.catBlink, 1);
      expect(frame.headstockOpacity, 1);
      expect(frame.logoOpacity, 0);
      expect(frame.overlayOpacity, 0);
    }
  });

  test('negative time is clamped to the start', () {
    expect(introFrame(const Duration(seconds: -1)).overlayOpacity, 1);
    expect(introFrame(const Duration(seconds: -1)).doneCount, 0);
  });

  test('strings are plucked in order, one at a time, and stay done', () {
    final seen = <int>[];
    var lastDone = 0;
    for (var ms = 0; ms <= introDuration.inMilliseconds; ms += 10) {
      final frame = introFrame(Duration(milliseconds: ms));
      expect(frame.doneCount, greaterThanOrEqualTo(lastDone));
      lastDone = frame.doneCount;
      final active = frame.activeString;
      if (active != null) {
        expect(active, frame.doneCount, reason: 'active is the next string');
        if (seen.isEmpty || seen.last != active) seen.add(active);
      }
    }
    expect(seen, [0, 1, 2, 3, 4, 5]);
  });

  test('logo and headstock cross-fade and values stay in range', () {
    for (var ms = 0; ms <= introDuration.inMilliseconds; ms += 10) {
      final frame = introFrame(Duration(milliseconds: ms));
      expect(frame.logoOpacity + frame.headstockOpacity, closeTo(1, 1e-9));
      for (final value in [
        frame.logoOpacity,
        frame.headstockOpacity,
        frame.catOpacity,
        frame.catBlink,
        frame.overlayOpacity,
      ]) {
        expect(value, inInclusiveRange(0, 1));
      }
      expect(frame.logoScale, greaterThanOrEqualTo(1));
    }
  });

  test('the overlay only fades after every string is done', () {
    for (var ms = 0; ms <= introDuration.inMilliseconds; ms += 10) {
      final frame = introFrame(Duration(milliseconds: ms));
      if (frame.overlayOpacity < 1) {
        expect(frame.doneCount, introStringCount);
      }
    }
  });
}
