import 'package:flutter_test/flutter_test.dart';
import 'package:tinla/domain/entities/pitch_reading.dart';
import 'package:tinla/domain/services/pitch_smoother.dart';
import 'package:tinla/domain/services/string_matcher.dart';
import 'package:tinla/domain/tunings.dart';

PitchReading _reading(double frequency) =>
    PitchReading(frequency: frequency, clarity: 0.95, level: 0.1);

/// Feeds [frequencies] through the smoother and matches every output.
List<int> _matchedStrings(List<double> frequencies) {
  final smoother = PitchSmoother(acquisitionFrames: 1);
  return [
    for (final frequency in frequencies)
      matchAuto(standardTuning, smoother.add(_reading(frequency))!).stringIndex,
  ];
}

void main() {
  const g3 = 3;
  const a2 = 1;
  const e2 = 0;

  test('the G tail frame read an octave down never maps to the A string', () {
    // Raw sequence of the G pluck ring-out on a phone recording.
    final matched = _matchedStrings([
      ...List.filled(8, 196.0),
      97.8,
      195.4,
      195.6,
    ]);
    expect(matched, everyElement(g3));
  });

  test('a sustained octave-down tail keeps the G string', () {
    final matched = _matchedStrings([
      ...List.filled(6, 196.0),
      ...List.filled(10, 97.8),
    ]);
    expect(matched, everyElement(g3));
  });

  test('the A string read at 55 Hz while it still rings stays on A', () {
    final matched = _matchedStrings([
      ...List.filled(4, 110.0),
      ...List.filled(6, 55.0),
      110.0,
    ]);
    expect(matched, everyElement(a2));
  });

  test('a third harmonic on the E2 string stays on E2', () {
    final matched = _matchedStrings([
      ...List.filled(4, 82.4),
      ...List.filled(6, 247.6),
    ]);
    expect(matched, everyElement(e2));
  });
}
