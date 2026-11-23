import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';
import 'package:tinla/presentation/mascot/mascot_purr_motion.dart';

Duration _ms(num ms) => Duration(microseconds: (ms * 1000).round());

void main() {
  group('MascotPurr', () {
    test('the chest pulses at about 3 Hz between 1.0 and 1.028', () {
      expect(MascotPurr.at(Duration.zero).bodyPulse, 0);
      expect(
        MascotPurr.at(_ms(333 / 2)).bodyPulse,
        closeTo(mascotPurrPulseDepth, 1e-9),
      );
      expect(MascotPurr.at(_ms(333)).bodyPulse, closeTo(0, 1e-9));
      for (var ms = 0; ms < 2000; ms += 7) {
        expect(
          MascotPurr.at(_ms(ms)).bodyPulse,
          inInclusiveRange(0, mascotPurrPulseDepth + 1e-9),
        );
      }
    });

    test('the paws knead 7 units, alternately, over 1.1 s', () {
      var maxLeft = 0.0;
      var maxRight = 0.0;
      for (var ms = 0; ms < 1100; ms += 5) {
        final purr = MascotPurr.at(_ms(ms));
        maxLeft = maxLeft > purr.pawLiftLeft ? maxLeft : purr.pawLiftLeft;
        maxRight = maxRight > purr.pawLiftRight ? maxRight : purr.pawLiftRight;
        expect(
          purr.pawLiftLeft > 0 && purr.pawLiftRight > 0,
          isFalse,
          reason: 'one paw at a time ($ms ms)',
        );
      }
      expect(maxLeft, closeTo(7, 0.01));
      expect(maxRight, closeTo(7, 0.01));
      // The left paw is up in the first half, the right one in the second.
      expect(MascotPurr.at(_ms(1100 * .225)).pawLiftLeft, closeTo(7, 1e-9));
      expect(MascotPurr.at(_ms(1100 * .725)).pawLiftRight, closeTo(7, 1e-9));
      expect(MascotPurr.at(_ms(1100 * .725)).pawLiftLeft, 0);
    });

    test('the head sways inside the cropped art over 2.4 s', () {
      final start = MascotPurr.at(Duration.zero);
      final end = MascotPurr.at(_ms(1200));
      expect(start.headShiftX, -5);
      expect(start.headTilt, -6);
      expect(end.headShiftX, 4);
      expect(end.headTilt, 5);
      expect(start.headShiftY, 3);
      expect(MascotPurr.at(_ms(2400)).headShiftX, closeTo(-5, 1e-9));
    });

    test('the tail follows the head: 12 degrees on the left lean, 3 right', () {
      expect(MascotPurr.at(Duration.zero).tailWag, closeTo(12, 1e-9));
      expect(MascotPurr.at(_ms(1200)).tailWag, closeTo(3, 1e-9));
      expect(MascotPurr.at(_ms(2400)).tailWag, closeTo(12, 1e-9));
      for (var ms = 0; ms < 2400; ms += 25) {
        final purr = MascotPurr.at(_ms(ms));
        // The tail is out wide exactly when the head is, never beside it.
        final lean = (purr.headShiftX + 5) / 9;
        expect(purr.tailWag, closeTo(12 - 9 * lean, 1e-9));
      }
    });

    test('is a pure function of time', () {
      final a = MascotPurr.at(_ms(1234));
      final b = MascotPurr.at(_ms(1234));
      expect(a.bodyPulse, b.bodyPulse);
      expect(a.headShiftX, b.headShiftX);
    });
  });

  group('MascotPose.withPurr', () {
    final loop = MascotPurr.at(_ms(1200));

    test('replaces the driven fields at full purr', () {
      final pose = MascotPose.celebration.withPurr(loop);
      expect(pose.headShiftX, loop.headShiftX);
      expect(pose.tailWag, loop.tailWag);
      expect(pose.bodyPulse, loop.bodyPulse);
      expect(pose.relaxed, 1, reason: 'the rest of the pose is untouched');
    });

    test('leaves a pose without purr alone', () {
      expect(MascotPose.done.withPurr(loop), MascotPose.done);
      expect(MascotPose.idle.withPurr(loop), MascotPose.idle);
    });

    test('fades in with the purr weight', () {
      final half = MascotPose.idle.copyWith(purr: .5).withPurr(loop);
      expect(half.headShiftX, closeTo(loop.headShiftX / 2, 1e-9));
    });
  });
}
