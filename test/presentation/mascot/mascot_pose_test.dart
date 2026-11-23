import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/presentation/mascot/mascot_mood.dart';
import 'package:tinla/presentation/mascot/mascot_pose.dart';

void main() {
  group('mood targets', () {
    test('done is the held slow blink, ears forward, the mouth untouched', () {
      final pose = MascotPose.forMood(MascotMood.done);
      expect(pose.slowBlink, 1);
      expect(pose.relaxed, 1);
      expect(pose.purr, 0);
      expect(pose.tailWag, 8);
      expect(pose.headShiftX, -2);
      expect(pose.headShiftY, 2);
      expect(pose.headTilt, -2);
      expect(pose.bodyPulse, closeTo(0.01, 1e-12));
      expect(pose.tuftPop, 0);
    });

    test('celebration is the purr frame', () {
      final pose = MascotPose.forMood(MascotMood.celebration);
      expect(pose.purr, 1);
      expect(pose.relaxed, 1);
      expect(pose.slowBlink, 0);
      expect(pose.bodyPulse, closeTo(0.025, 1e-12));
      expect(pose.pawLiftLeft, 7);
      expect(pose.pawLiftRight, 0);
      expect(pose.headShiftX, -4);
      expect(pose.headShiftY, 3);
      expect(pose.headTilt, -4);
      expect(pose.tailWag, 5);
    });

    test('the slow blink takes 350 ms into and out of done', () {
      expect(
        MascotPose.durationFor(MascotMood.idle, MascotMood.done),
        mascotSlowBlinkDuration,
      );
      expect(
        MascotPose.durationFor(MascotMood.done, MascotMood.idle),
        mascotSlowBlinkDuration,
      );
      expect(mascotSlowBlinkDuration, const Duration(milliseconds: 350));
      expect(
        MascotPose.durationFor(MascotMood.idle, MascotMood.celebration),
        mascotEnterDuration,
      );
      expect(
        MascotPose.durationFor(MascotMood.done, MascotMood.spooked),
        mascotSpookedInDuration,
      );
    });
  });

  group('idle motion on top of a pose', () {
    const motion = MascotMotion(
      blink: 1,
      earTwitchLeft: 3,
      earTwitchRight: -2,
      tailWag: 4,
      breath: 1.5,
      lookX: 1,
      lookY: .5,
    );

    test('a blink closes the lids of an open eye', () {
      expect(MascotPose.idle.withMotion(motion).blink, 1);
    });

    test('no blink while the slow blink is held, the rest still moves', () {
      final pose = MascotPose.done.withMotion(motion);
      expect(pose.blink, 0);
      expect(pose.earTwitchLeft, 3);
      expect(pose.earTwitchRight, -2);
      expect(pose.tailWag, MascotPose.done.tailWag + 4);
      expect(pose.breath, 1.5);
      expect(pose.lookX, 1);
    });

    test('the blink fades out as the slow blink comes in', () {
      final half = MascotPose.idle.copyWith(slowBlink: .5).withMotion(motion);
      expect(half.blink, closeTo(.5, 1e-9));
    });
  });

  group('value semantics', () {
    test('lerp blends every new field', () {
      final mid = MascotPose.lerp(MascotPose.idle, MascotPose.celebration, .5);
      expect(mid.purr, .5);
      expect(mid.relaxed, .5);
      expect(mid.bodyPulse, closeTo(0.0125, 1e-12));
      expect(mid.pawLiftLeft, 3.5);
      expect(mid.headShiftX, -2);
      expect(mid.headShiftY, 1.5);
      expect(mid.tailWag, 2.5);
      final blink = MascotPose.lerp(MascotPose.idle, MascotPose.done, .5);
      expect(blink.slowBlink, .5);
      expect(
        MascotPose.lerp(MascotPose.done, MascotPose.celebration, 1),
        MascotPose.celebration,
      );
    });

    test('copyWith, equality and hashCode cover every field', () {
      const base = MascotPose.idle;
      final variants = [
        base.copyWith(furrowLeft: .1),
        base.copyWith(furrowRight: .1),
        base.copyWith(pupilDilation: .1),
        base.copyWith(tuftPop: .1),
        base.copyWith(slowBlink: .1),
        base.copyWith(purr: .1),
        base.copyWith(relaxed: .1),
        base.copyWith(curiosity: .1),
        base.copyWith(headTilt: .1),
        base.copyWith(headShiftX: .1),
        base.copyWith(headShiftY: .1),
        base.copyWith(tailWag: .1),
        base.copyWith(bodyPulse: .1),
        base.copyWith(pawLiftLeft: .1),
        base.copyWith(pawLiftRight: .1),
        base.copyWith(blink: .1),
        base.copyWith(earTwitchLeft: .1),
        base.copyWith(earTwitchRight: .1),
        base.copyWith(breath: .1),
        base.copyWith(lookX: .1),
        base.copyWith(lookY: .1),
      ];
      expect(variants, hasLength(21));
      for (final variant in variants) {
        expect(variant, isNot(base));
        expect(variant.hashCode, isNot(base.hashCode));
        expect(variant, variant.copyWith());
      }
      expect(variants.toSet(), hasLength(variants.length));
    });
  });
}
