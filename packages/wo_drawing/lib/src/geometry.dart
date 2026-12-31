part of '../wo_drawing.dart';

/// A point of a drawing; y goes down.
final class WoDrawingPoint {
  /// Creates a point.
  const WoDrawingPoint(this.x, this.y);

  final double x;
  final double y;

  /// The distance to [other].
  double distanceTo(WoDrawingPoint other) => math.sqrt((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y));

  @override
  bool operator ==(Object other) => other is WoDrawingPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '(${_format(x)}, ${_format(y)})';
}

/// A rectangle of a drawing. A line has one without width or height.
final class WoDrawingRect {
  /// Creates a rectangle; [width] and [height] are not negative.
  const WoDrawingRect(this.left, this.top, this.width, this.height);

  /// The rectangle between two corners, in any order.
  factory WoDrawingRect.fromCorners(double x0, double y0, double x1, double y1) =>
      WoDrawingRect(math.min(x0, x1), math.min(y0, y1), (x1 - x0).abs(), (y1 - y0).abs());

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;

  /// The point in the middle.
  WoDrawingPoint get centre => WoDrawingPoint(left + width / 2, top + height / 2);

  /// The smallest rectangle around both.
  WoDrawingRect union(WoDrawingRect other) {
    final double x = math.min(left, other.left);
    final double y = math.min(top, other.top);
    return WoDrawingRect(x, y, math.max(right, other.right) - x, math.max(bottom, other.bottom) - y);
  }

  /// The rectangle with [margin] more on every side.
  WoDrawingRect inflated(double margin) =>
      WoDrawingRect(left - margin, top - margin, width + 2 * margin, height + 2 * margin);

  /// Whether the point is in it or on its edge.
  bool contains(double x, double y) => x >= left && x <= right && y >= top && y <= bottom;

  /// Whether all of [other] is in it.
  bool containsRect(WoDrawingRect other) =>
      other.left >= left && other.right <= right && other.top >= top && other.bottom <= bottom;

  /// The smallest rectangle around this one after [matrix].
  WoDrawingRect transformed(WoDrawingMatrix matrix) => WoDrawingPath.rectangle(this).transformed(matrix).bounds!;

  @override
  bool operator ==(Object other) =>
      other is WoDrawingRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'WoDrawingRect(${_format(left)}, ${_format(top)}, ${_format(width)}, ${_format(height)})';
}

/// An affine transformation with the six numbers of `matrix()` in SVG: a point
/// goes to (a x + c y + e, b x + d y + f).
final class WoDrawingMatrix {
  /// Creates the matrix.
  const WoDrawingMatrix(this.a, this.b, this.c, this.d, this.e, this.f);

  /// Moves by ([x], [y]).
  const WoDrawingMatrix.translation(double x, double y) : this(1, 0, 0, 1, x, y);

  /// Scales by [x] and [y] around the point ([cx], [cy]), which stays.
  const WoDrawingMatrix.scaling(double x, double y, {double cx = 0, double cy = 0})
      : this(x, 0, 0, y, cx - x * cx, cy - y * cy);

  /// Turns clockwise by [degrees] around the point ([cx], [cy]).
  factory WoDrawingMatrix.rotation(double degrees, {double cx = 0, double cy = 0}) {
    // (exact for the right angles)
    final double quarter = degrees / 90;
    final double turn = degrees * math.pi / 180;
    final bool isRight = quarter == quarter.roundToDouble();
    final double cos = isRight ? const <double>[1, 0, -1, 0][quarter.round() % 4] : math.cos(turn);
    final double sin = isRight ? const <double>[0, 1, 0, -1][quarter.round() % 4] : math.sin(turn);
    return WoDrawingMatrix(cos, sin, -sin, cos, cx - cos * cx + sin * cy, cy - sin * cx - cos * cy);
  }

  /// Changes nothing.
  static const WoDrawingMatrix identity = WoDrawingMatrix(1, 0, 0, 1, 0, 0);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  /// First [other], then this one.
  WoDrawingMatrix times(WoDrawingMatrix other) => WoDrawingMatrix(
        a * other.a + c * other.b,
        b * other.a + d * other.b,
        a * other.c + c * other.d,
        b * other.c + d * other.d,
        a * other.e + c * other.f + e,
        b * other.e + d * other.f + f,
      );

  /// Where the point ([x], [y]) goes.
  WoDrawingPoint apply(double x, double y) => WoDrawingPoint(a * x + c * y + e, b * x + d * y + f);

  /// The matrix back; null if there is none, because everything goes to a line.
  WoDrawingMatrix? get inverse {
    final double det = a * d - b * c;
    if (det == 0 || !det.isFinite) return null;
    return WoDrawingMatrix(
        d / det, -b / det, -c / det, a / det, (c * f - d * e) / det, (b * e - a * f) / det);
  }

  /// The factor for lengths; in the middle if it depends on the direction.
  double get scale => math.sqrt((a * d - b * c).abs());

  /// The same as turning by [turnBefore], scaling by [x] and [y] and turning by [turnAfter]
  /// (in radians), then moving by ([e], [f]): for graphics libraries that know
  /// only these.
  ({double turnBefore, double x, double y, double turnAfter}) get parts {
    if (_isUpright) return (turnBefore: 0, x: a, y: d, turnAfter: 0);
    final double p = (a + d) / 2, q = (a - d) / 2, r = (b + c) / 2, s = (b - c) / 2;
    final double sum = math.sqrt(p * p + s * s), difference = math.sqrt(q * q + r * r);
    final double first = difference < 1e-12 * sum ? 0 : math.atan2(r, q), second = math.atan2(s, p);
    return (
      turnBefore: (second - first) / 2,
      x: sum + difference,
      y: sum - difference,
      turnAfter: (second + first) / 2,
    );
  }

  /// Whether it changes nothing, except for errors of rounding.
  bool get isIdentity => _isUpright && _near(a, 1) && _near(d, 1) && e.abs() < 1e-9 && f.abs() < 1e-9;

  // only scales and moves, along the axes
  bool get _isUpright {
    final double size = a.abs() + d.abs();
    return size > 0 && (b.abs() + c.abs()) < size * 1e-9;
  }

  static bool _near(double value, double other) => (value - other).abs() < 1e-9;

  /// Reads the value of the attribute `transform`; the identity if [text] is null or
  /// has an error, as browsers do.
  static WoDrawingMatrix parse(String? text) {
    WoDrawingMatrix result = identity;
    if (text == null || text.trim().isEmpty || text.trim() == 'none') return result;
    final RegExp function = RegExp(r'[\s,]*([a-zA-Z]+)\s*\(([^()]*)\)[\s,]*');
    int at = 0;
    while (at < text.length) {
      final Match? m = function.matchAsPrefix(text, at);
      final List<double>? v = m == null ? null : _numbers(m[2]!.replaceAll(RegExp(r'(?<=\d)(px|deg)'), ''));
      final WoDrawingMatrix? next = v == null
          ? null
          : switch ((m![1]!, v.length)) {
              ('matrix', 6) => WoDrawingMatrix(v[0], v[1], v[2], v[3], v[4], v[5]),
              ('translate', 1) => WoDrawingMatrix.translation(v[0], 0),
              ('translate', 2) => WoDrawingMatrix.translation(v[0], v[1]),
              ('scale', 1) => WoDrawingMatrix.scaling(v[0], v[0]),
              ('scale', 2) => WoDrawingMatrix.scaling(v[0], v[1]),
              ('rotate', 1) => WoDrawingMatrix.rotation(v[0]),
              ('rotate', 3) => WoDrawingMatrix.rotation(v[0], cx: v[1], cy: v[2]),
              ('skewX', 1) => WoDrawingMatrix(1, 0, math.tan(v[0] * math.pi / 180), 1, 0, 0),
              ('skewY', 1) => WoDrawingMatrix(1, math.tan(v[0] * math.pi / 180), 0, 1, 0, 0),
              _ => null,
            };
      if (next == null) return identity;
      result = result.times(next);
      at = m!.end;
    }
    return result;
  }

  /// The value for the attribute `transform`.
  String toSvg() => _isUpright && _near(a, 1) && _near(d, 1)
      ? 'translate(${_format(e)} ${_format(f)})'
      : 'matrix(${<double>[a, b, c, d].map((double v) => _format(v, digits: 9)).join(' ')} ${_format(e)} ${_format(f)})';

  @override
  bool operator ==(Object other) =>
      other is WoDrawingMatrix &&
      other.a == a &&
      other.b == b &&
      other.c == c &&
      other.d == d &&
      other.e == e &&
      other.f == f;

  @override
  int get hashCode => Object.hash(a, b, c, d, e, f);

  @override
  String toString() => toSvg();
}

/// [value] as it is written in a drawing, e.g. for [WoSetAttributes].
String woSvgNumber(double value) => _format(value);

// [value] for a file, with as many decimals as [digits] digits need: a drawing
// may be 1 or 10000 units wide.
String _format(double value, {int digits = 7}) {
  if (!value.isFinite) return '0';
  int whole = 1;
  for (double v = value.abs(); v >= 10 && whole < digits; v /= 10) {
    whole++;
  }
  String s = value.toStringAsFixed(digits - whole);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s == '-0' ? '0' : s;
}

const String _number = r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?';

// Numbers separated by spaces or commas, or only by their signs; null if there
// is anything else.
List<double>? _numbers(String text) {
  final RegExp number = RegExp('[\\s,]*($_number)[\\s,]*');
  final List<double> result = <double>[];
  int at = 0;
  while (at < text.length) {
    final Match? m = number.matchAsPrefix(text, at);
    if (m == null) return text.trim().isEmpty ? result : null;
    result.add(double.parse(m[1]!));
    at = m.end;
  }
  return result;
}

// A length in user units; percentages are of [whole], em of [fontSize]. Null
// if [text] is none.
double? _length(String? text, {double whole = 0, double fontSize = 16}) {
  final RegExpMatch? m = _lengthPattern.firstMatch(text ?? '');
  if (m == null) return null;
  final double value = double.parse(m[1]!);
  if (m[2] == '%') return value * whole / 100;
  return value *
      switch (m[2]!.toLowerCase()) {
        'pt' => 96 / 72,
        'pc' => 16,
        'in' => 96,
        'cm' => 96 / 2.54,
        'mm' => 96 / 25.4,
        'q' => 96 / 101.6,
        'em' || 'rem' => fontSize,
        'ex' => fontSize / 2,
        _ => 1,
      };
}

final RegExp _lengthPattern = RegExp('^\\s*($_number)\\s*(px|pt|pc|in|cm|mm|q|em|rem|ex|%|)\\s*\$', caseSensitive: false);
