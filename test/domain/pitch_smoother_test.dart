import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/services/noise_floor_tracker.dart';
import 'package:tinla/domain/services/pitch_smoother.dart';

PitchReading _reading(
  double frequency, {
  double clarity = 0.95,
  double level = 0.1,
}) => PitchReading(frequency: frequency, clarity: clarity, level: level);

void main() {
  test('gate constants', () {
    expect(minClarity, 0.85);
    expect(noiseFloorFactor, 2.0);
    expect(absoluteMinLevel, 2e-4);
    expect(minFrequency, 55.0);
    expect(maxFrequency, 1000.0);
  });

  group('gating', () {
    test('rejected readings return null before any accepted reading', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      expect(smoother.add(null), isNull);
      expect(smoother.add(_reading(110, clarity: 0.84)), isNull);
      expect(smoother.add(_reading(54.9)), isNull);
      expect(smoother.add(_reading(1000.1)), isNull);
    });
    test('boundary values are accepted', () {
      expect(PitchSmoother(acquisitionFrames: 1).add(_reading(55.0)), 55.0);
      expect(PitchSmoother(acquisitionFrames: 1).add(_reading(1000.0)), 1000.0);
      expect(
        PitchSmoother(acquisitionFrames: 1).add(_reading(110, clarity: 0.85)),
        110.0,
      );
    });
    test('NaN and infinite values are rejected without throwing', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      expect(smoother.add(_reading(double.nan)), isNull);
      expect(smoother.add(_reading(double.infinity)), isNull);
      expect(smoother.add(_reading(110, clarity: double.nan)), isNull);
      expect(smoother.add(_reading(110, level: double.nan)), isNull);
      expect(smoother.add(_reading(110, clarity: double.infinity)), isNull);
      expect(smoother.add(_reading(110, level: double.infinity)), isNull);
    });
  });

  group('relative level gate', () {
    PitchSmoother warmed({double ambient = 0.002, int frames = 5}) {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      for (var i = 0; i < frames; i++) {
        smoother.add(null, level: ambient);
      }
      return smoother;
    }

    test('a note below factor times the learned floor is rejected', () {
      final smoother = warmed();
      expect(
        smoother.add(_reading(110, level: 0.002 * noiseFloorFactor * 0.99)),
        isNull,
      );
    });
    test('a note at factor times the learned floor is accepted', () {
      final smoother = warmed();
      expect(
        smoother.add(_reading(110, level: 0.002 * noiseFloorFactor)),
        110.0,
      );
    });
    test(
      'a quiet room lets a quiet note through where a noisy one blocks it',
      () {
        final quiet = warmed(ambient: 0.0005);
        final noisy = warmed(ambient: 0.004);
        expect(quiet.add(_reading(110, level: 0.003)), 110.0);
        expect(noisy.add(_reading(110, level: 0.003)), isNull);
      },
    );
    test('digital silence never passes, even with a zero floor', () {
      final smoother = warmed(ambient: 0);
      expect(smoother.add(_reading(110, level: 0)), isNull);
      expect(
        smoother.add(_reading(110, level: absoluteMinLevel * 0.9)),
        isNull,
      );
      expect(smoother.add(_reading(110, level: absoluteMinLevel)), 110.0);
    });
    test('the floor learns from frames without a reading', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      smoother.add(null, level: 0.004);
      // level 0.004 is the floor now, so 0.005 is below factor * floor.
      expect(smoother.add(_reading(110, level: 0.005)), isNull);
    });
    test('a decaying note stays accepted until it nears the floor', () {
      final smoother = warmed(ambient: 0.002);
      var level = 0.3;
      var acceptedFrames = 0;
      var lastAcceptedLevel = level;
      // Decays by about 4 dB per second (frame is 46 ms): 8 s ring-out.
      for (var frame = 0; frame < 250; frame++) {
        if (smoother.add(_reading(110, level: level)) != null) {
          acceptedFrames++;
          lastAcceptedLevel = level;
        }
        level *= 0.97;
      }
      // Accepted for a long run and until close to the (low) ambient floor.
      expect(acceptedFrames, greaterThan(120));
      expect(lastAcceptedLevel, lessThan(0.002 * 8));
    });
    test('a ringing note does not teach the floor its own level', () {
      final smoother = warmed(ambient: 0.002);
      var level = 0.3;
      // 8 s of ring-out, then the string is gone: the room is still 0.002.
      for (var frame = 0; frame < 170; frame++) {
        smoother.add(_reading(110, level: level));
        level *= 0.97;
      }
      // A note of 0.01 (5x the room) must still be accepted afterwards.
      expect(smoother.add(_reading(110, level: 0.01)), isNotNull);
    });
    test('a steady noisy room raises the floor within the adaptation time', () {
      final smoother = warmed(ambient: 0.002);
      // Room gets 5x louder; readings at that level pass at first...
      expect(smoother.add(_reading(110, level: 0.01)), 110.0);
      for (var i = 0; i < noiseFloorAdaptationFrames; i++) {
        smoother.add(null, level: 0.01);
      }
      // ...but after the adaptation time the same level is just room noise.
      expect(smoother.add(_reading(110, level: 0.01)), isNull);
    });
    test('reset forgets the floor', () {
      final smoother = warmed(ambient: 0.01);
      expect(smoother.add(_reading(110, level: 0.015)), isNull);
      smoother.reset();
      smoother.add(null, level: 0.001);
      expect(smoother.add(_reading(110, level: 0.015)), 110.0);
    });
  });

  group('smoothing', () {
    test('median ignores a single outlier', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      double? result;
      for (final frequency in [110.0, 110.2, 109.8, 110.1, 113.0]) {
        result = smoother.add(_reading(frequency));
      }
      expect(result, closeTo(110.1, 1e-9));
    });
    test('even count uses the mean of the two middle values', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      smoother.add(_reading(100));
      expect(smoother.add(_reading(102)), closeTo(101, 1e-9));
    });
    test('window is bounded to the last windowSize accepted readings', () {
      final smoother = PitchSmoother(acquisitionFrames: 1, windowSize: 3);
      for (final frequency in [100.0, 100.0, 100.0]) {
        smoother.add(_reading(frequency));
      }
      smoother.add(_reading(102));
      expect(smoother.add(_reading(102)), 102.0);
    });
  });

  group('octave correction', () {
    PitchSmoother ringing(double frequency, {int frames = 4}) {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      for (var i = 0; i < frames; i++) {
        smoother.add(_reading(frequency));
      }
      return smoother;
    }

    // One case per factor. A frame that is not mapped is out of the 50 cent
    // continuation band and counts as a reject, so eight such frames drop the
    // lock (null after six): only the mapping keeps every output non-null.
    for (final (ringingPitch, offPitch, label) in [
      (110.0, 220.5, 'octave up (2x)'),
      (196.0, 97.8, 'octave down (1/2)'),
      (82.41, 247.6, 'twelfth up (3x)'),
      (196.0, 65.2, 'twelfth down (1/3)'),
    ]) {
      test('$label: a ringing note read off-octave stays in its octave', () {
        final smoother = ringing(ringingPitch);
        for (var i = 0; i < 8; i++) {
          expect(
            smoother.add(_reading(offPitch)),
            closeTo(ringingPitch, 0.5),
            reason: 'frame $i',
          );
        }
      });
    }

    for (final (ringingPitch, factor) in [
      (110.0, 2.0),
      (196.0, 0.5),
      (82.41, 3.0),
      (196.0, 1 / 3),
    ]) {
      for (final sign in [1, -1]) {
        double pitchAt(int cents) =>
            ringingPitch * factor * math.pow(2, sign * cents / 1200);
        test(
          'x$factor at ${sign * 39} cents is mapped, ${sign * 41} is not',
          () {
            List<double?> run(double pitch) {
              final smoother = ringing(ringingPitch);
              return [
                for (var i = 0; i < 8; i++) smoother.add(_reading(pitch)),
              ];
            }

            final mapped = run(pitchAt(39));
            expect(mapped, everyElement(isNotNull));
            // Mapped values lie within 39 cents of the ringing pitch.
            expect(
              mapped.last,
              closeTo(ringingPitch, ringingPitch * 0.0228 + 0.01),
            );
            // Not mapped: rejects, so the lock drops after the dropout.
            expect(run(pitchAt(41)), contains(isNull));
          },
        );
      }
    }

    test('the correction is exact: the remapped value is reading / factor', () {
      final smoother = PitchSmoother(acquisitionFrames: 1, windowSize: 4);
      for (final frequency in [100.0, 101.0, 102.0]) {
        smoother.add(_reading(frequency));
      }
      // Median 101; 203 Hz is mapped to 101.5, giving (101 + 101.5) / 2.
      expect(smoother.add(_reading(203.0)), closeTo(101.25, 1e-9));
    });

    test('a pluck (level jump) starts a new history', () {
      final smoother = ringing(110.0);
      // 3x the level and 3x the pitch: a new note, not a harmonic error.
      expect(smoother.add(_reading(330.0, level: 0.3)), 330.0);
    });

    test('the first readings are never remapped', () {
      // With fewer than 3 readings the octave is not trusted: the far frame
      // is outside the continuation band and only counts as a reject.
      final smoother = ringing(110.0, frames: 2);
      expect(smoother.add(_reading(220.0)), closeTo(110.0, 1e-9));
    });

    test('a genuine new note a fifth away is not remapped', () {
      final smoother = ringing(110.0);
      // Beyond the continuation band it is a reject until the dropout, then
      // the new note is acquired as it is.
      for (var i = 0; i < 6; i++) {
        smoother.add(_reading(165.0));
      }
      expect(smoother.add(_reading(165.0)), closeTo(165.0, 1e-9));
    });

    test('readings just outside the 40 cent band are left alone', () {
      // 2x plus 50 cents.
      final smoother = ringing(110.0);
      final outside = 220.0 * 1.0293; // +50 cents
      // Not mapped, and beyond the continuation band: a reject, median held.
      expect(smoother.add(_reading(outside)), closeTo(110.0, 1e-9));
    });

    test('history of 2 readings is not enough to map, 3 is', () {
      for (final (frames, mapped) in [(2, false), (3, true)]) {
        final smoother = ringing(110.0, frames: frames);
        final outputs = [
          for (var i = 0; i < 8; i++) smoother.add(_reading(220.0)),
        ];
        expect(outputs.contains(null), !mapped, reason: '$frames');
      }
    });

    test('a level rise below newNoteLevelRatio keeps the history', () {
      final smoother = ringing(110.0);
      // Known limit: a soft pluck at 3x of the ringing pitch that does not
      // rise enough is mapped back into the ringing octave.
      final level = 0.1 * newNoteLevelRatio - 1e-6;
      expect(smoother.add(_reading(330.0, level: level)), closeTo(110.0, 0.5));
    });

    test('a level rise of exactly newNoteLevelRatio is a new note', () {
      final smoother = ringing(110.0);
      final level = 0.1 * newNoteLevelRatio;
      expect(smoother.add(_reading(330.0, level: level)), 330.0);
    });

    test('a level rise above newNoteLevelRatio is a new note', () {
      final smoother = ringing(110.0);
      expect(
        smoother.add(_reading(330.0, level: 0.1 * newNoteLevelRatio + 0.01)),
        330.0,
      );
    });

    test('a mapped value outside the accepted range is not mapped', () {
      // 109 Hz would map to 54.5 Hz, below minFrequency: a reject instead.
      List<double?> run(double pitch) {
        final smoother = ringing(minFrequency);
        return [for (var i = 0; i < 8; i++) smoother.add(_reading(pitch))];
      }

      expect(run(109.0), contains(isNull));
      expect(run(110.0), everyElement(isNotNull));
    });

    test(
      'known limit: a wrong anchor holds until a dropout or a new pluck',
      () {
        // Anchored an octave too high, the true pitch is mapped up for as long
        // as it rings. Recovery paths: a dropout, or a level jump.
        final stuck = ringing(165.0);
        for (var i = 0; i < 20; i++) {
          expect(stuck.add(_reading(82.5)), closeTo(165.0, 0.5));
        }
        final afterJump = ringing(165.0);
        expect(afterJump.add(_reading(82.5, level: 0.5)), 82.5);
        final afterDropout = ringing(165.0);
        for (var i = 0; i < 6; i++) {
          afterDropout.add(null);
        }
        expect(afterDropout.add(_reading(82.5)), 82.5);
      },
    );

    test('after a dropout the octave is established afresh', () {
      final smoother = ringing(196.0);
      for (var i = 0; i < 6; i++) {
        smoother.add(null);
      }
      expect(smoother.add(_reading(98.0)), 98.0);
      expect(smoother.add(_reading(98.0)), 98.0);
    });

    test('after reset the octave is established afresh', () {
      final smoother = ringing(196.0)..reset();
      expect(smoother.add(_reading(98.0)), 98.0);
    });

    test('is deterministic', () {
      List<double?> run() {
        final smoother = PitchSmoother(acquisitionFrames: 1);
        return [
          for (final f in [196.0, 196.0, 97.8, 195.4, 392.0, 196.2])
            smoother.add(_reading(f)),
        ];
      }

      expect(run(), run());
    });
  });

  group('dropout', () {
    test('null after dropoutFrames consecutive rejected frames', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      smoother.add(_reading(110));
      for (var i = 0; i < 5; i++) {
        expect(smoother.add(null), 110.0, reason: 'frame ${i + 1}');
      }
      expect(smoother.add(null), isNull);
      expect(smoother.add(null), isNull);
    });
    test('a single rejected frame keeps the last median', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      smoother.add(_reading(110));
      expect(smoother.add(_reading(110, level: 0)), 110.0);
      expect(smoother.add(_reading(110)), 110.0);
    });
    test('rejected counter resets on an accepted frame', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      smoother.add(_reading(110));
      for (var i = 0; i < 5; i++) {
        smoother.add(null);
      }
      smoother.add(_reading(110));
      for (var i = 0; i < 5; i++) {
        expect(smoother.add(null), 110.0);
      }
      expect(smoother.add(null), isNull);
    });
    test('old history never reappears after dropout', () {
      final smoother = PitchSmoother(acquisitionFrames: 1);
      for (var i = 0; i < 5; i++) {
        smoother.add(_reading(110));
      }
      for (var i = 0; i < 6; i++) {
        smoother.add(null);
      }
      expect(smoother.add(_reading(220)), 220.0);
    });
  });

  test('reset clears history', () {
    final smoother = PitchSmoother(acquisitionFrames: 1);
    for (var i = 0; i < 5; i++) {
      smoother.add(_reading(110));
    }
    smoother.reset();
    expect(smoother.add(_reading(220)), 220.0);
  });

  test('reset after dropout clears the rejected counter', () {
    final smoother = PitchSmoother(acquisitionFrames: 1);
    smoother.add(_reading(110));
    for (var i = 0; i < 6; i++) {
      smoother.add(null);
    }
    smoother.reset();
    smoother.add(_reading(110));
    expect(smoother.add(null), 110.0);
  });

  test('constructor validates arguments', () {
    expect(
      () => PitchSmoother(acquisitionFrames: 1, windowSize: 0),
      throwsArgumentError,
    );
    expect(
      () => PitchSmoother(acquisitionFrames: 1, dropoutFrames: 0),
      throwsArgumentError,
    );
    // The octave correction needs octaveMinHistory readings of history.
    expect(
      () => PitchSmoother(windowSize: octaveMinHistory - 1),
      throwsArgumentError,
    );
    expect(PitchSmoother(windowSize: octaveMinHistory), isNotNull);
    expect(() => PitchSmoother(acquisitionFrames: 0), throwsArgumentError);
    expect(
      () => PitchSmoother(acquisitionToleranceCents: 0),
      throwsArgumentError,
    );
  });

  group('acquisition and continuation', () {
    PitchSmoother gated({int frames = 4, double tolerance = 15}) =>
        PitchSmoother(
          acquisitionFrames: frames,
          acquisitionToleranceCents: tolerance,
          warmMemoryFrames: 0,
        );

    double centsUp(double frequency, double cents) =>
        frequency * math.pow(2, cents / 1200);

    PitchSmoother locked({double frequency = 110}) {
      final smoother = gated();
      for (var i = 0; i < 4; i++) {
        smoother.add(_reading(frequency));
      }
      return smoother;
    }

    test('defaults are the named constants', () {
      expect(defaultAcquisitionFrames, 5);
      expect(defaultAcquisitionToleranceCents, 6.0);
      expect(continuationToleranceCents, 50.0);
    });

    test('exactly K stable frames lock; K - 1 give null', () {
      final smoother = gated();
      for (var i = 0; i < 3; i++) {
        expect(smoother.add(_reading(110)), isNull, reason: 'frame $i');
      }
      expect(smoother.add(_reading(110)), 110.0);
    });

    test('a speech-like sequence never locks', () {
      final smoother = gated();
      final speech = [120.0, 150.0, 132.0, 180.0, 110.0, 145.0, 128.0, 170.0];
      for (var round = 0; round < 5; round++) {
        for (final frequency in speech) {
          expect(smoother.add(_reading(frequency)), isNull);
        }
      }
    });

    test('a hum that wobbles beyond the tolerance never locks', () {
      final smoother = gated();
      for (var i = 0; i < 40; i++) {
        final wobble = centsUp(120, i.isEven ? -20 : 20);
        expect(smoother.add(_reading(wobble)), isNull);
      }
    });

    test('an octave-jumping tone is not stable', () {
      final smoother = gated();
      for (var i = 0; i < 40; i++) {
        expect(smoother.add(_reading(i.isEven ? 110 : 220)), isNull);
      }
    });

    test('a rejected frame restarts the acquisition count', () {
      final smoother = gated();
      for (var i = 0; i < 3; i++) {
        smoother.add(_reading(110));
      }
      expect(smoother.add(null), isNull);
      for (var i = 0; i < 3; i++) {
        expect(smoother.add(_reading(110)), isNull, reason: 'frame $i');
      }
      expect(smoother.add(_reading(110)), 110.0);
    });

    test('a slow drift inside the tolerance still locks', () {
      final smoother = gated();
      double? result;
      for (var i = 0; i < 4; i++) {
        result = smoother.add(_reading(centsUp(110, i * 4.0)));
      }
      expect(result, isNotNull);
    });

    test('the lock survives a glide of 10 cents per frame', () {
      final smoother = locked();
      for (var i = 1; i <= 30; i++) {
        expect(
          smoother.add(_reading(centsUp(110, i * 10.0))),
          isNotNull,
          reason: 'frame $i',
        );
      }
    });

    test('a frame beyond 50 cents is a reject: the median is held', () {
      final smoother = locked();
      final result = smoother.add(_reading(centsUp(110, 100)));
      expect(result, closeTo(110.0, 1e-9));
    });

    test('a frame at 49 cents continues the lock', () {
      final smoother = locked();
      double? result;
      for (var i = 0; i < 4; i++) {
        result = smoother.add(_reading(centsUp(110, 49)));
        expect(result, isNotNull, reason: 'frame $i');
      }
      expect(result, greaterThan(110.0));
    });

    test('out-of-band frames count toward the dropout and drop the lock', () {
      final smoother = locked();
      final far = _reading(centsUp(110, 150));
      for (var i = 0; i < 5; i++) {
        expect(smoother.add(far), closeTo(110.0, 1e-9), reason: 'frame $i');
      }
      expect(smoother.add(far), isNull);
      // Acquisition starts afresh: the far note needs K stable frames.
      for (var i = 0; i < 3; i++) {
        expect(smoother.add(far), isNull, reason: 'frame $i');
      }
      expect(smoother.add(far), closeTo(centsUp(110, 150), 1e-9));
    });

    test('after a dropout K stable frames are needed again', () {
      final smoother = locked();
      for (var i = 0; i < 6; i++) {
        smoother.add(null);
      }
      for (var i = 0; i < 3; i++) {
        expect(smoother.add(_reading(110)), isNull, reason: 'frame $i');
      }
      expect(smoother.add(_reading(110)), 110.0);
    });

    test('a new pluck (level jump) acquires afresh: K frames, then lock', () {
      final smoother = locked();
      // The jump frame and the next two only fill the acquisition buffer.
      for (var i = 0; i < 3; i++) {
        expect(smoother.add(_reading(220, level: 0.5)), isNull, reason: '$i');
        expect(smoother.startedNewSound, i == 0, reason: 'flag $i');
      }
      expect(smoother.add(_reading(220, level: 0.5)), 220.0);
      expect(smoother.startedNewSound, isFalse);
    });

    test(
      'a rise between the two ratios drops the lock but is no new pluck',
      () {
        final smoother = locked();
        final level = 0.1 * (newNoteLevelRatio + newPluckLevelRatio) / 2;
        expect(smoother.add(_reading(110, level: level)), isNull);
        expect(smoother.startedNewSound, isFalse);
      },
    );

    test('startedNewSound needs a rise of newPluckLevelRatio', () {
      final below = locked()
        ..add(_reading(110, level: 0.1 * newPluckLevelRatio - 1e-6));
      expect(below.startedNewSound, isFalse);
      final at = locked()..add(_reading(110, level: 0.1 * newPluckLevelRatio));
      expect(at.startedNewSound, isTrue);
    });

    test(
      'a pluck after a dropout or with unclear attack frames is flagged',
      () {
        final dropped = locked();
        for (var i = 0; i < 6; i++) {
          dropped.add(null, level: 0.01);
        }
        dropped.add(_reading(110, level: 0.5));
        expect(dropped.startedNewSound, isTrue);
        final unclear = locked();
        unclear.add(_reading(110, clarity: 0.5, level: 0.5));
        expect(unclear.startedNewSound, isTrue);
      },
    );

    test('a rise below the level gate is no pluck', () {
      final smoother = PitchSmoother();
      smoother.add(null, level: 1e-5);
      smoother.add(null, level: 1.5e-4);
      expect(smoother.startedNewSound, isFalse);
    });

    test('startedNewSound is false for a dropout and for plain rejects', () {
      final smoother = locked();
      for (var i = 0; i < 6; i++) {
        smoother.add(null);
        expect(smoother.startedNewSound, isFalse);
      }
    });

    test('an octave error keeps the lock and is mapped', () {
      final smoother = locked(frequency: 196);
      expect(smoother.add(_reading(97.8)), closeTo(196.0, 0.5));
      expect(smoother.add(_reading(196)), closeTo(196.0, 0.5));
    });

    test('is deterministic', () {
      List<double?> run() {
        final smoother = gated();
        return [
          for (final f in [110.0, 110.5, 111.0, 110.2, 110.1, 150.0, 110.0])
            smoother.add(_reading(f)),
        ];
      }

      expect(run(), run());
    });
  });

  group('at the default parameters', () {
    double centsUp(double frequency, double cents) =>
        frequency * math.pow(2, cents / 1200);

    List<double?> feed(PitchSmoother smoother, List<double> frequencies) => [
      for (final frequency in frequencies) smoother.add(_reading(frequency)),
    ];

    test('locks after exactly defaultAcquisitionFrames steady frames', () {
      final outputs = feed(
        PitchSmoother(),
        List.filled(defaultAcquisitionFrames + 2, 110.0),
      );
      expect(outputs.take(defaultAcquisitionFrames - 1), everyElement(isNull));
      expect(outputs.skip(defaultAcquisitionFrames - 1), everyElement(110.0));
    });

    test('frames are compared to the window median: spread may be 2x tol', () {
      // Each frame is within tol of the median (110 Hz) but the extremes are
      // 2 * tol apart; a pairwise rule would refuse this.
      final inside = defaultAcquisitionToleranceCents - 0.01;
      final outputs = feed(PitchSmoother(), [
        centsUp(110, -inside),
        110,
        110,
        110,
        centsUp(110, inside),
      ]);
      expect(outputs.last, isNotNull);
    });

    test('a frame just beyond the tolerance of the median blocks the lock', () {
      final outside = defaultAcquisitionToleranceCents + 0.01;
      final outputs = feed(PitchSmoother(), [
        centsUp(110, -outside),
        110,
        110,
        110,
        110,
      ]);
      expect(outputs.last, isNull);
    });

    test('speech-like wandering never emits', () {
      final smoother = PitchSmoother();
      for (var i = 0; i < 60; i++) {
        final wander = centsUp(130, 40 * math.sin(i * 1.3));
        expect(smoother.add(_reading(wander)), isNull, reason: 'frame $i');
      }
    });

    test('a steady pitch survives a 100 cents per second glide', () {
      // One hop is about 46 ms: 100 cents/s is 4.6 cents per frame.
      final smoother = PitchSmoother();
      feed(smoother, List.filled(defaultAcquisitionFrames, 110.0));
      for (var i = 1; i <= 100; i++) {
        final output = smoother.add(_reading(centsUp(110, 4.6 * i)));
        expect(output, isNotNull, reason: 'frame $i');
      }
    });

    test(
      'the lock drops after the dropout and a far pitch needs all frames',
      () {
        final smoother = PitchSmoother();
        feed(smoother, List.filled(defaultAcquisitionFrames, 110.0));
        for (var i = 0; i < 6; i++) {
          smoother.add(null);
        }
        // 165 Hz is a fifth away from the remembered 110 Hz: no warm start.
        final outputs = feed(
          smoother,
          List.filled(defaultAcquisitionFrames, 165.0),
        );
        expect(
          outputs.take(defaultAcquisitionFrames - 1),
          everyElement(isNull),
        );
        expect(outputs.last, 165.0);
      },
    );
  });

  group('warm re-acquisition', () {
    double centsUp(double frequency, double cents) =>
        frequency * math.pow(2, cents / 1200);

    PitchSmoother lockedAt110({int memory = 110}) {
      final smoother = PitchSmoother(warmMemoryFrames: memory);
      // A string rings: the lock must outlast warmMinLockFrames to count.
      for (var i = 0; i < defaultWarmMinLockFrames + 4; i++) {
        smoother.add(_reading(110));
      }
      return smoother;
    }

    void dropout(PitchSmoother smoother) {
      for (var i = 0; i < 6; i++) {
        smoother.add(null);
      }
    }

    List<double?> feed(PitchSmoother smoother, double frequency, int count) => [
      for (var i = 0; i < count; i++) smoother.add(_reading(frequency)),
    ];

    test('constants', () {
      expect(defaultWarmAcquisitionFrames, 2);
      expect(defaultWarmToleranceCents, 50.0);
      expect(defaultWarmMemoryFrames, 110);
      expect(defaultWarmMinLockFrames, 12);
      expect(defaultWarmAttackSkipFrames, 2);
    });

    test('after a dropout the same pitch needs only the warm frames', () {
      final smoother = lockedAt110();
      dropout(smoother);
      final outputs = feed(smoother, centsUp(110, 20), 3);
      expect(outputs[0], isNull);
      expect(outputs[1], closeTo(centsUp(110, 20), 1e-9));
      expect(outputs[2], isNotNull);
    });

    test(
      'after a pluck the same pitch warm starts once the attack is over',
      () {
        final smoother = lockedAt110();
        // The pluck frame and the next warmAttackSkipFrames - 1 frames never
        // count toward the warm start; then 2 stable frames lock.
        final outputs = [
          for (var i = 0; i < defaultWarmAttackSkipFrames + 2; i++)
            smoother.add(_reading(110, level: 0.5)),
        ];
        expect(
          outputs.take(defaultWarmAttackSkipFrames + 1),
          everyElement(isNull),
        );
        expect(outputs.last, 110.0);
      },
    );

    test(
      'the attack frames of a pluck never warm lock the previous string',
      () {
        // B3 was ringing; the E2 pluck attack reads its 3rd harmonic (247 Hz)
        // for two frames, then the true pitch.
        final smoother = PitchSmoother();
        feed(smoother, 246.94, defaultWarmMinLockFrames + 4);
        final attack = [
          smoother.add(_reading(247.2, level: 0.5)),
          smoother.add(_reading(246.8, level: 0.5)),
          smoother.add(_reading(82.9, level: 0.5)),
          smoother.add(_reading(82.7, level: 0.5)),
        ];
        expect(attack, everyElement(isNull));
      },
    );

    test('frames after a dropout without a pluck warm start at once', () {
      final smoother = lockedAt110();
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, 110.0);
    });

    test(
      'a pitch just inside the warm band warm starts, outside it is cold',
      () {
        for (final (cents, warm) in [(49.0, true), (51.0, false)]) {
          final smoother = lockedAt110();
          dropout(smoother);
          final outputs = feed(smoother, centsUp(110, cents), 2);
          expect(outputs.last != null, warm, reason: '$cents cents');
          // The cold rule is unchanged: the full frames lock it.
          final more = feed(smoother, centsUp(110, cents), 3);
          expect(more.last, isNotNull);
        }
      },
    );

    test('two unstable frames near the remembered pitch do not lock', () {
      final smoother = lockedAt110();
      dropout(smoother);
      // 30 cents apart: beyond the acquisition tolerance of 6 cents.
      expect(smoother.add(_reading(centsUp(110, -15))), isNull);
      expect(smoother.add(_reading(centsUp(110, 15))), isNull);
    });

    test('speech jumping around the remembered pitch never locks', () {
      // Consecutive frames at least 20 cents apart: a pair within the 6 cent
      // tolerance would lock (the known warm start risk, see the report).
      final smoother = lockedAt110();
      dropout(smoother);
      const pattern = [-40.0, 0.0, 40.0, -20.0, 20.0];
      for (var i = 0; i < 60; i++) {
        final frame = centsUp(110, pattern[i % pattern.length]);
        expect(smoother.add(_reading(frame)), isNull, reason: 'frame $i');
      }
    });

    test('known risk: two steady frames near the remembered pitch lock', () {
      final smoother = lockedAt110();
      dropout(smoother);
      smoother.add(_reading(centsUp(110, 30)));
      expect(smoother.add(_reading(centsUp(110, 32))), isNotNull);
    });

    test('the memory lasts warmMemoryFrames after the lock ended', () {
      for (final (gap, warm) in [(8, true), (9, false)]) {
        // The dropout frame is frame 0; the lock may form on frame <= 10.
        final smoother = lockedAt110(memory: 10);
        dropout(smoother);
        for (var i = 0; i < gap; i++) {
          smoother.add(null);
        }
        final outputs = feed(smoother, 110, 2);
        expect(outputs.last != null, warm, reason: 'gap $gap');
      }
    });

    test('a lock shorter than warmMinLockFrames is not remembered', () {
      final smoother = PitchSmoother();
      feed(smoother, 110, defaultWarmMinLockFrames - 2);
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, isNull);
    });

    test('a lock of warmMinLockFrames is remembered', () {
      final smoother = PitchSmoother();
      feed(smoother, 110, defaultWarmMinLockFrames + 4);
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, isNotNull);
    });

    test('a short lock keeps the older memory', () {
      final smoother = lockedAt110();
      dropout(smoother);
      feed(smoother, 165, defaultAcquisitionFrames);
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, isNotNull);
    });

    test('a pitch that never locked leaves nothing to remember', () {
      final smoother = PitchSmoother();
      for (var i = 0; i < defaultAcquisitionFrames - 1; i++) {
        smoother.add(_reading(110));
      }
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, isNull);
    });

    test('reset forgets the remembered pitch', () {
      final smoother = lockedAt110()..reset();
      expect(feed(smoother, 110, 2).last, isNull);
    });

    test('warmMemoryFrames 0 turns the warm start off', () {
      final smoother = lockedAt110(memory: 0);
      dropout(smoother);
      expect(feed(smoother, 110, 2).last, isNull);
    });

    test('the pitch to remember is the last locked median', () {
      final smoother = lockedAt110();
      // The pitch drifts to 140 cents up while locked (slow glide), then lost.
      for (var i = 1; i <= 14; i++) {
        smoother.add(_reading(centsUp(110, 10.0 * i)));
      }
      dropout(smoother);
      // Near the new pitch: warm. Near the old pitch (110): cold.
      expect(feed(smoother, centsUp(110, 135), 2).last, isNotNull);
      final other = lockedAt110();
      for (var i = 1; i <= 14; i++) {
        other.add(_reading(centsUp(110, 10.0 * i)));
      }
      dropout(other);
      expect(feed(other, 110, 2).last, isNull);
    });

    test('constructor validates the warm parameters', () {
      expect(
        () => PitchSmoother(warmAcquisitionFrames: 0),
        throwsArgumentError,
      );
      expect(() => PitchSmoother(warmToleranceCents: 0), throwsArgumentError);
      expect(() => PitchSmoother(warmMemoryFrames: -1), throwsArgumentError);
      expect(() => PitchSmoother(warmMinLockFrames: -1), throwsArgumentError);
    });
  });
}
