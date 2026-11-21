import 'dart:typed_data';
import 'dart:ui';

/// Builds a [Path] from SVG path data.
///
/// A small parser instead of the `path_drawing` package: the mascot art uses
/// only `M L H V C S Q T Z` (absolute and relative), the package would add a
/// dependency (and a new import the architecture test has to allow) for that.
/// Arcs are not supported: the art generator turns ellipses into [Rect]-based
/// ovals and never emits `A`.
///
/// Throws [FormatException] on a command it does not know or on missing
/// numbers.
Path parseSvgPath(String data) {
  final path = Path();
  final reader = _Reader(data);
  var x = 0.0;
  var y = 0.0;
  var startX = 0.0;
  var startY = 0.0;
  var lastControlX = 0.0;
  var lastControlY = 0.0;
  var lastCommand = '';
  String? command;
  while (true) {
    reader.skipSeparators();
    if (reader.done) break;
    final next = reader.peekCommand();
    if (next != null) {
      command = next;
      reader.advance();
    } else if (command == null) {
      throw FormatException('Path data must start with a command', data);
    } else if (command.toUpperCase() == 'Z') {
      throw FormatException('Numbers after Z are not allowed', data);
    } else if (command == 'M') {
      command = 'L';
    } else if (command == 'm') {
      command = 'l';
    }
    if (next != null && command.toUpperCase() != 'Z') {
      reader.skipSeparators();
      // A bare command without numbers (the art has an empty "M") draws nothing.
      if (reader.done || reader.peekCommand() != null) continue;
    }
    final relative = command == command.toLowerCase();
    final dx = relative ? x : 0.0;
    final dy = relative ? y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        x = reader.number() + dx;
        y = reader.number() + dy;
        startX = x;
        startY = y;
        path.moveTo(x, y);
      case 'L':
        x = reader.number() + dx;
        y = reader.number() + dy;
        path.lineTo(x, y);
      case 'H':
        x = reader.number() + dx;
        path.lineTo(x, y);
      case 'V':
        y = reader.number() + dy;
        path.lineTo(x, y);
      case 'C':
        final x1 = reader.number() + dx;
        final y1 = reader.number() + dy;
        final x2 = reader.number() + dx;
        final y2 = reader.number() + dy;
        x = reader.number() + dx;
        y = reader.number() + dy;
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastControlX = x2;
        lastControlY = y2;
      case 'S':
        final reflected = 'CS'.contains(lastCommand.toUpperCase());
        final x1 = reflected ? 2 * x - lastControlX : x;
        final y1 = reflected ? 2 * y - lastControlY : y;
        final x2 = reader.number() + dx;
        final y2 = reader.number() + dy;
        x = reader.number() + dx;
        y = reader.number() + dy;
        path.cubicTo(x1, y1, x2, y2, x, y);
        lastControlX = x2;
        lastControlY = y2;
      case 'Q':
        final x1 = reader.number() + dx;
        final y1 = reader.number() + dy;
        x = reader.number() + dx;
        y = reader.number() + dy;
        path.quadraticBezierTo(x1, y1, x, y);
        lastControlX = x1;
        lastControlY = y1;
      case 'T':
        final reflected = 'QT'.contains(lastCommand.toUpperCase());
        final x1 = reflected ? 2 * x - lastControlX : x;
        final y1 = reflected ? 2 * y - lastControlY : y;
        x = reader.number() + dx;
        y = reader.number() + dy;
        path.quadraticBezierTo(x1, y1, x, y);
        lastControlX = x1;
        lastControlY = y1;
      case 'Z':
        path.close();
        x = startX;
        y = startY;
      default:
        throw FormatException('Unsupported path command "$command"', data);
    }
    lastCommand = command;
  }
  return path;
}

/// The matrix of an SVG `matrix(a b c d e f)` as a Flutter 4x4 matrix.
Float64List matrixFromSvg(List<double> m) {
  final out = Float64List(16);
  out[0] = m[0];
  out[1] = m[1];
  out[4] = m[2];
  out[5] = m[3];
  out[10] = 1;
  out[12] = m[4];
  out[13] = m[5];
  out[15] = 1;
  return out;
}

class _Reader {
  _Reader(this._text);

  final String _text;
  int _index = 0;

  bool get done => _index >= _text.length;

  void advance() => _index++;

  void skipSeparators() {
    while (_index < _text.length) {
      final unit = _text.codeUnitAt(_index);
      if (unit == 0x20 || unit == 0x2C || unit == 0x0A || unit == 0x09) {
        _index++;
      } else {
        break;
      }
    }
  }

  /// The command letter at the cursor, or null when a number starts there.
  String? peekCommand() {
    final unit = _text.codeUnitAt(_index);
    final isLetter =
        (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);
    return isLetter ? _text[_index] : null;
  }

  double number() {
    skipSeparators();
    final start = _index;
    if (_index < _text.length && '+-'.contains(_text[_index])) _index++;
    var seenDot = false;
    while (_index < _text.length) {
      final char = _text[_index];
      final isDigit = char.codeUnitAt(0) >= 0x30 && char.codeUnitAt(0) <= 0x39;
      if (isDigit) {
        _index++;
      } else if (char == '.' && !seenDot) {
        seenDot = true;
        _index++;
      } else if ((char == 'e' || char == 'E') && _index > start) {
        _index++;
        if (_index < _text.length && '+-'.contains(_text[_index])) _index++;
      } else {
        break;
      }
    }
    final value = double.tryParse(_text.substring(start, _index));
    if (value == null) {
      throw FormatException('Number expected', _text, start);
    }
    return value;
  }
}

/// Two polygons of the same structure (`M`, `L` and `Z` only) that can be
/// blended point by point. Flutter's [Path] has no `lerp`.
class SvgPolygonMorph {
  /// Parses [from] and [to]; throws [FormatException] when their commands or
  /// point counts differ or they use anything but `M`, `L` and `Z`.
  factory SvgPolygonMorph(String from, String to) {
    final a = _tokens(from);
    final b = _tokens(to);
    if (a.commands.join() != b.commands.join() ||
        a.numbers.length != b.numbers.length) {
      throw FormatException('Polygons differ in structure', from);
    }
    return SvgPolygonMorph._(a.commands, a.numbers, b.numbers);
  }

  SvgPolygonMorph._(this._commands, this._from, this._to);

  final List<String> _commands;
  final List<double> _from;
  final List<double> _to;

  /// The polygon [t] of the way from the first to the second.
  Path at(double t) {
    final path = Path();
    var n = 0;
    for (final command in _commands) {
      switch (command) {
        case 'Z':
          path.close();
        default:
          if (n >= _from.length) continue; // the empty "M" of the art
          final x = _from[n] + (_to[n] - _from[n]) * t;
          final y = _from[n + 1] + (_to[n + 1] - _from[n + 1]) * t;
          n += 2;
          command == 'M' ? path.moveTo(x, y) : path.lineTo(x, y);
      }
    }
    return path;
  }

  static ({List<String> commands, List<double> numbers}) _tokens(String d) {
    final commands = <String>[];
    final numbers = <double>[];
    for (final match in _token.allMatches(d)) {
      final letter = match[2];
      if (letter != null) {
        if (!'MLZ'.contains(letter)) {
          throw FormatException('Unsupported command "$letter"', d);
        }
        commands.add(letter);
      } else {
        numbers.add(double.parse(match[1]!));
      }
    }
    return (commands: commands, numbers: numbers);
  }

  static final _token = RegExp(
    r'([+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)|([A-Za-z])',
  );
}

/// The tight bounding box of [path], like an SVG `objectBoundingBox`.
///
/// `Path.getBounds` includes the control points of curves; the SVG box does
/// not, and bounding-box gradients are laid out on it. Samples the outline
/// every [step] units (0.5 is well below a pixel at the sizes the cat has).
Rect tightPathBounds(Path path, {double step = 0.5}) {
  Rect? bounds;
  void include(Offset point) {
    bounds = bounds == null
        ? Rect.fromPoints(point, point)
        : bounds!.expandToInclude(Rect.fromPoints(point, point));
  }

  for (final metric in path.computeMetrics()) {
    for (var distance = 0.0; distance < metric.length; distance += step) {
      include(metric.getTangentForOffset(distance)!.position);
    }
    include(metric.getTangentForOffset(metric.length)!.position);
  }
  return bounds ?? path.getBounds();
}
