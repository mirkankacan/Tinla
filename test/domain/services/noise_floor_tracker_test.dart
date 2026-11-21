import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/services/noise_floor_tracker.dart';

void main() {
  test('has no floor before the first frame', () {
    expect(NoiseFloorTracker().floor, isNull);
  });

  test('the first frame becomes the floor', () {
    final tracker = NoiseFloorTracker()..update(0.003);
    expect(tracker.floor, 0.003);
  });

  test('falls quickly onto a quieter room', () {
    final tracker = NoiseFloorTracker()..update(0.01);
    for (var i = 0; i < 10; i++) {
      tracker.update(0.001);
    }
    expect(tracker.floor, closeTo(0.001, 0.0001));
  });

  test('rises by at most the rise factor per frame', () {
    final tracker = NoiseFloorTracker()..update(0.001);
    tracker.update(1.0);
    expect(tracker.floor, closeTo(0.001 * noiseFloorRiseFactor, 1e-12));
  });

  test('never rises above the frame that raised it', () {
    final tracker = NoiseFloorTracker()..update(0.001);
    for (var i = 0; i < 300; i++) {
      tracker.update(0.002);
      expect(tracker.floor, lessThanOrEqualTo(0.002));
    }
    expect(tracker.floor, closeTo(0.002, 1e-9));
  });

  test('a 5x louder room is reached within the adaptation time', () {
    final tracker = NoiseFloorTracker()..update(0.002);
    for (var i = 0; i < noiseFloorAdaptationFrames; i++) {
      tracker.update(0.01);
    }
    expect(tracker.floor, closeTo(0.01, 1e-9));
  });

  test('digital silence keeps a tiny positive floor that can recover', () {
    final tracker = NoiseFloorTracker();
    for (var i = 0; i < 20; i++) {
      tracker.update(0);
    }
    expect(tracker.floor, greaterThan(0));
    for (var i = 0; i < 400; i++) {
      tracker.update(0.002);
    }
    expect(tracker.floor, closeTo(0.002, 1e-9));
  });

  test('ignores NaN and infinite levels', () {
    final tracker = NoiseFloorTracker()..update(0.002);
    tracker.update(double.nan);
    tracker.update(double.infinity);
    expect(tracker.floor, 0.002);
  });

  test('reset forgets the floor', () {
    final tracker = NoiseFloorTracker()
      ..update(0.002)
      ..reset();
    expect(tracker.floor, isNull);
  });
}
