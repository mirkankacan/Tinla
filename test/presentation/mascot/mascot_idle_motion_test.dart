import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_idle_motion.dart';

void main() {
  List<double> blinks(int seed) {
    final motion = MascotIdleMotion(random: Random(seed));
    return [
      for (var ms = 0; ms < 60000; ms += 33)
        motion.at(Duration(milliseconds: ms)).blink,
    ];
  }

  test('the same seed gives the same motion', () {
    expect(blinks(7), blinks(7));
    expect(blinks(7), isNot(blinks(8)));
  });

  test('blinks happen, close fully and open again', () {
    final values = blinks(1);
    expect(values.reduce(max), greaterThan(0.9));
    expect(values.first, 0);
    expect(values.where((v) => v == 0).length, greaterThan(values.length / 2));
  });

  test('blinks are at least 2.5 s apart', () {
    final motion = MascotIdleMotion(random: Random(3));
    final starts = <int>[];
    var wasOpen = true;
    for (var ms = 0; ms < 120000; ms += 10) {
      final blink = motion.at(Duration(milliseconds: ms)).blink;
      if (blink > 0 && wasOpen) starts.add(ms);
      wasOpen = blink == 0;
    }
    expect(starts.length, greaterThan(10));
    for (var i = 1; i < starts.length; i++) {
      expect(starts[i] - starts[i - 1], greaterThanOrEqualTo(2500));
    }
  });

  test('ear twitch, tail wag and look stay within their limits', () {
    final motion = MascotIdleMotion(random: Random(5));
    var sawTwitch = false;
    var sawWag = false;
    for (var ms = 0; ms < 120000; ms += 33) {
      final m = motion.at(Duration(milliseconds: ms));
      expect(m.earTwitchLeft, inInclusiveRange(-11, 7));
      expect(m.earTwitchRight, inInclusiveRange(-7, 11));
      expect(m.tailWag, inInclusiveRange(mascotWagUp, mascotWagDown));
      expect(m.lookX.abs(), lessThanOrEqualTo(mascotLookReach));
      expect(m.breath, inInclusiveRange(0, mascotBreathDepth));
      sawTwitch |= m.earTwitchLeft != 0 || m.earTwitchRight != 0;
      sawWag |= m.tailWag != 0;
    }
    expect(sawTwitch, isTrue);
    expect(sawWag, isTrue);
  });

  test('breathing is a smooth cycle', () {
    final motion = MascotIdleMotion(random: Random(1));
    expect(motion.at(Duration.zero).breath, closeTo(0, 1e-9));
    expect(
      motion.at(const Duration(milliseconds: 1800)).breath,
      closeTo(mascotBreathDepth, 1e-9),
    );
  });
}
