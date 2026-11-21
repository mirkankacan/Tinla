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
      final smoother = PitchSmoother();
      expect(smoother.add(null), isNull);
      expect(smoother.add(_reading(110, clarity: 0.84)), isNull);
      expect(smoother.add(_reading(54.9)), isNull);
      expect(smoother.add(_reading(1000.1)), isNull);
    });
    test('boundary values are accepted', () {
      expect(PitchSmoother().add(_reading(55.0)), 55.0);
      expect(PitchSmoother().add(_reading(1000.0)), 1000.0);
      expect(PitchSmoother().add(_reading(110, clarity: 0.85)), 110.0);
    });
    test('NaN and infinite values are rejected without throwing', () {
      final smoother = PitchSmoother();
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
      final smoother = PitchSmoother();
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
      final smoother = PitchSmoother();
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
      final smoother = PitchSmoother();
      double? result;
      for (final frequency in [110.0, 110.2, 109.8, 110.1, 180.0]) {
        result = smoother.add(_reading(frequency));
      }
      expect(result, closeTo(110.1, 1e-9));
    });
    test('even count uses the mean of the two middle values', () {
      final smoother = PitchSmoother();
      smoother.add(_reading(100));
      expect(smoother.add(_reading(110)), closeTo(105, 1e-9));
    });
    test('window is bounded to the last windowSize accepted readings', () {
      final smoother = PitchSmoother(windowSize: 3);
      for (final frequency in [100.0, 100.0, 100.0]) {
        smoother.add(_reading(frequency));
      }
      // A fifth away is a new note (an octave would be remapped).
      smoother.add(_reading(150));
      expect(smoother.add(_reading(150)), 150.0);
    });
  });

  group('octave correction', () {
    PitchSmoother ringing(double frequency, {int frames = 4}) {
      final smoother = PitchSmoother();
      for (var i = 0; i < frames; i++) {
        smoother.add(_reading(frequency));
      }
      return smoother;
    }

    test('an octave-down reading mid-ring is mapped into the ringing octave',
        () {
      final smoother = ringing(196.0);
      expect(smoother.add(_reading(97.8)), closeTo(196.0, 0.01));
      expect(smoother.add(_reading(97.8)), closeTo(196.0, 0.01));
      expect(smoother.add(_reading(97.8)), closeTo(196.0, 0.5));
    });

    test('an octave-up reading mid-ring is mapped into the ringing octave', () {
      final smoother = ringing(110.0);
      for (var i = 0; i < 4; i++) {
        expect(smoother.add(_reading(220.5)), closeTo(110.0, 0.5));
      }
    });

    test('a third harmonic and a third subharmonic are mapped too', () {
      final up = ringing(82.41);
      expect(up.add(_reading(247.6)), closeTo(82.41, 0.3));
      final down = ringing(196.0);
      expect(down.add(_reading(65.2)), closeTo(196.0, 0.5));
    });

    test('the correction is exact: the remapped value is reading / factor', () {
      final smoother = PitchSmoother(windowSize: 4);
      for (final frequency in [100.0, 110.0, 120.0]) {
        smoother.add(_reading(frequency));
      }
      // Median 110; 222 Hz is remapped to 111, giving (110 + 111) / 2.
      expect(smoother.add(_reading(222.0)), closeTo(110.5, 1e-9));
    });

    test('a pluck (level jump) starts a new history', () {
      final smoother = ringing(110.0);
      // 3x the level and 3x the pitch: a new note, not a harmonic error.
      expect(smoother.add(_reading(330.0, level: 0.3)), 330.0);
    });

    test('the first readings are never remapped', () {
      final smoother = ringing(110.0, frames: 1);
      expect(smoother.add(_reading(220.0)), closeTo(165.0, 1e-9));
    });

    test('a genuine new note a fifth away is not remapped', () {
      final smoother = ringing(110.0);
      for (var i = 0; i < 5; i++) {
        smoother.add(_reading(165.0));
      }
      expect(smoother.add(_reading(165.0)), closeTo(165.0, 1e-9));
    });

    test('readings just outside the 40 cent band are left alone', () {
      // 2x plus 50 cents.
      final smoother = PitchSmoother(windowSize: 4);
      for (final frequency in [100.0, 110.0, 120.0]) {
        smoother.add(_reading(frequency));
      }
      final outside = 220.0 * 1.0293; // +50 cents
      // Unchanged: the median of (100, 110, 120, outside) is 115.
      expect(smoother.add(_reading(outside)), closeTo(115.0, 1e-9));
    });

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
        final smoother = PitchSmoother();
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
      final smoother = PitchSmoother();
      smoother.add(_reading(110));
      for (var i = 0; i < 5; i++) {
        expect(smoother.add(null), 110.0, reason: 'frame ${i + 1}');
      }
      expect(smoother.add(null), isNull);
      expect(smoother.add(null), isNull);
    });
    test('a single rejected frame keeps the last median', () {
      final smoother = PitchSmoother();
      smoother.add(_reading(110));
      expect(smoother.add(_reading(110, level: 0)), 110.0);
      expect(smoother.add(_reading(110)), 110.0);
    });
    test('rejected counter resets on an accepted frame', () {
      final smoother = PitchSmoother();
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
      final smoother = PitchSmoother();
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
    final smoother = PitchSmoother();
    for (var i = 0; i < 5; i++) {
      smoother.add(_reading(110));
    }
    smoother.reset();
    expect(smoother.add(_reading(220)), 220.0);
  });

  test('reset after dropout clears the rejected counter', () {
    final smoother = PitchSmoother();
    smoother.add(_reading(110));
    for (var i = 0; i < 6; i++) {
      smoother.add(null);
    }
    smoother.reset();
    smoother.add(_reading(110));
    expect(smoother.add(null), 110.0);
  });

  test('constructor validates arguments', () {
    expect(() => PitchSmoother(windowSize: 0), throwsArgumentError);
    expect(() => PitchSmoother(dropoutFrames: 0), throwsArgumentError);
  });
}
