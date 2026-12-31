part of '../wo_drawing.dart';

/// What a [WoDrawingSegment] is.
enum WoDrawingSegmentKind {
  /// Begins a new line at [WoDrawingSegment.to].
  move,

  /// A straight line.
  line,

  /// A cubic Bézier curve.
  curve,

  /// A straight line back to where the line began, which is closed so.
  close,
}

/// A piece of a [WoDrawingPath], from the end of the one before.
final class WoDrawingSegment {
  const WoDrawingSegment._(this.kind, this.to, [this.control1, this.control2]);

  /// Begins at [to].
  const WoDrawingSegment.move(WoDrawingPoint to) : this._(WoDrawingSegmentKind.move, to);

  /// A straight line to [to].
  const WoDrawingSegment.line(WoDrawingPoint to) : this._(WoDrawingSegmentKind.line, to);

  /// A curve to [to] with two control points.
  const WoDrawingSegment.curve(WoDrawingPoint control1, WoDrawingPoint control2, WoDrawingPoint to)
      : this._(WoDrawingSegmentKind.curve, to, control1, control2);

  /// Closes the line; [to] is where it began.
  const WoDrawingSegment.close(WoDrawingPoint to) : this._(WoDrawingSegmentKind.close, to);

  final WoDrawingSegmentKind kind;

  /// Where it ends.
  final WoDrawingPoint to;

  /// The control points of a curve, otherwise null.
  final WoDrawingPoint? control1;
  final WoDrawingPoint? control2;
}

/// An outline of lines and cubic curves. Quadratic curves and arcs of SVG are
/// turned into cubic ones. A path never changes.
final class WoDrawingPath {
  /// Creates a path; the first segment and one behind a close have to be a move.
  WoDrawingPath(List<WoDrawingSegment> segments) : segments = List<WoDrawingSegment>.unmodifiable(segments);

  /// Straight lines through [points].
  factory WoDrawingPath.polyline(List<WoDrawingPoint> points, {bool closed = false}) =>
      WoDrawingPath(<WoDrawingSegment>[
        for (int i = 0; i < points.length; i++)
          i == 0 ? WoDrawingSegment.move(points[i]) : WoDrawingSegment.line(points[i]),
        if (closed && points.isNotEmpty) WoDrawingSegment.close(points.first),
      ]);

  /// A rectangle, with round corners if [rx] and [ry] are not 0.
  factory WoDrawingPath.rectangle(WoDrawingRect rect, {double rx = 0, double ry = 0}) {
    final double l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
    rx = math.min(rx, rect.width / 2);
    ry = math.min(ry, rect.height / 2);
    if (rx <= 0 || ry <= 0) {
      return WoDrawingPath.polyline(
          <WoDrawingPoint>[WoDrawingPoint(l, t), WoDrawingPoint(r, t), WoDrawingPoint(r, b), WoDrawingPoint(l, b)],
          closed: true);
    }
    final double kx = rx * (1 - _circle), ky = ry * (1 - _circle);
    return WoDrawingPath(<WoDrawingSegment>[
      WoDrawingSegment.move(WoDrawingPoint(l + rx, t)),
      WoDrawingSegment.line(WoDrawingPoint(r - rx, t)),
      _curve(r - kx, t, r, t + ky, r, t + ry),
      WoDrawingSegment.line(WoDrawingPoint(r, b - ry)),
      _curve(r, b - ky, r - kx, b, r - rx, b),
      WoDrawingSegment.line(WoDrawingPoint(l + rx, b)),
      _curve(l + kx, b, l, b - ky, l, b - ry),
      WoDrawingSegment.line(WoDrawingPoint(l, t + ry)),
      _curve(l, t + ky, l + kx, t, l + rx, t),
      WoDrawingSegment.close(WoDrawingPoint(l + rx, t)),
    ]);
  }

  /// The ellipse around ([cx], [cy]) with the radii [rx] and [ry].
  factory WoDrawingPath.ellipse(double cx, double cy, double rx, double ry) {
    final double kx = rx * _circle, ky = ry * _circle;
    return WoDrawingPath(<WoDrawingSegment>[
      WoDrawingSegment.move(WoDrawingPoint(cx + rx, cy)),
      _curve(cx + rx, cy + ky, cx + kx, cy + ry, cx, cy + ry),
      _curve(cx - kx, cy + ry, cx - rx, cy + ky, cx - rx, cy),
      _curve(cx - rx, cy - ky, cx - kx, cy - ry, cx, cy - ry),
      _curve(cx + kx, cy - ry, cx + rx, cy - ky, cx + rx, cy),
      WoDrawingSegment.close(WoDrawingPoint(cx + rx, cy)),
    ]);
  }

  /// A smooth line near [points], those of a line drawn by hand: points that are not
  /// further than [tolerance] from it are left out.
  factory WoDrawingPath.smooth(List<WoDrawingPoint> points, {double tolerance = 1}) {
    if (points.length < 3) return WoDrawingPath.polyline(points);
    final List<bool> kept = List<bool>.filled(points.length, false);
    kept.first = kept.last = true;
    final List<(int, int)> open = <(int, int)>[(0, points.length - 1)];
    while (open.isNotEmpty) {
      final (int from, int to) = open.removeLast();
      int farthest = -1;
      double most = tolerance;
      for (int i = from + 1; i < to; i++) {
        final double d = _distance(points[from], points[to], points[i].x, points[i].y);
        if (d > most) {
          most = d;
          farthest = i;
        }
      }
      if (farthest < 0) continue;
      kept[farthest] = true;
      open
        ..add((from, farthest))
        ..add((farthest, to));
    }
    final List<WoDrawingPoint> p = <WoDrawingPoint>[
      for (int i = 0; i < points.length; i++)
        if (kept[i]) points[i],
    ];
    // At each point the direction from the one before to the one after; the control points are
    // a third of the way to the next.
    WoDrawingPoint control(int i, int next) {
      if (i == 0 || i == p.length - 1) return p[i];
      final WoDrawingPoint before = p[i - 1], after = p[i + 1];
      final double width = before.distanceTo(after);
      if (width == 0) return p[i];
      final double by = p[i].distanceTo(p[next]) / 3 / width * (next > i ? 1 : -1);
      return WoDrawingPoint(p[i].x + (after.x - before.x) * by, p[i].y + (after.y - before.y) * by);
    }

    return WoDrawingPath(<WoDrawingSegment>[
      WoDrawingSegment.move(p.first),
      for (int i = 1; i < p.length; i++) WoDrawingSegment.curve(control(i - 1, i), control(i, i - 1), p[i]),
    ]);
  }

  /// Reads the attribute `d`. It ends before the first error, as SVG wants it.
  factory WoDrawingPath.parse(String text) => _PathReader(text).read();

  // the control points of a quarter of a circle
  static const double _circle = 0.5522847498;

  static WoDrawingSegment _curve(double x1, double y1, double x2, double y2, double x, double y) =>
      WoDrawingSegment.curve(WoDrawingPoint(x1, y1), WoDrawingPoint(x2, y2), WoDrawingPoint(x, y));

  final List<WoDrawingSegment> segments;

  /// Whether nothing is drawn.
  bool get isEmpty => segments.isEmpty;

  /// The value for the attribute `d`.
  String toSvg() => <String>[
        for (final WoDrawingSegment s in segments)
          switch (s.kind) {
            WoDrawingSegmentKind.move => 'M${_pair(s.to)}',
            WoDrawingSegmentKind.line => 'L${_pair(s.to)}',
            WoDrawingSegmentKind.curve => 'C${_pair(s.control1!)} ${_pair(s.control2!)} ${_pair(s.to)}',
            WoDrawingSegmentKind.close => 'Z',
          },
      ].join();

  /// The path after [matrix].
  WoDrawingPath transformed(WoDrawingMatrix matrix) {
    WoDrawingPoint move(WoDrawingPoint p) => matrix.apply(p.x, p.y);
    return WoDrawingPath(<WoDrawingSegment>[
      for (final WoDrawingSegment s in segments)
        WoDrawingSegment._(s.kind, move(s.to), s.control1 == null ? null : move(s.control1!),
            s.control2 == null ? null : move(s.control2!)),
    ]);
  }

  /// The smallest rectangle around it, without the width of the line; null if it
  /// is empty.
  late final WoDrawingRect? bounds = _bounds();

  WoDrawingRect? _bounds() {
    if (segments.isEmpty) return null;
    double left = double.infinity, top = double.infinity, right = -double.infinity, bottom = -double.infinity;
    void add(double x, double y) {
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x);
      bottom = math.max(bottom, y);
    }

    WoDrawingPoint from = segments.first.to;
    for (final WoDrawingSegment s in segments) {
      add(s.to.x, s.to.y);
      if (s.kind == WoDrawingSegmentKind.curve) {
        for (final double t in <double>[
          ..._extremes(from.x, s.control1!.x, s.control2!.x, s.to.x),
          ..._extremes(from.y, s.control1!.y, s.control2!.y, s.to.y),
        ]) {
          final WoDrawingPoint p = _pointOf(from, s, t);
          add(p.x, p.y);
        }
      }
      from = s.to;
    }
    return WoDrawingRect(left, top, right - left, bottom - top);
  }

  // where one coordinate of a curve turns back
  static Iterable<double> _extremes(double p0, double p1, double p2, double p3) {
    final double a = p3 - 3 * p2 + 3 * p1 - p0;
    final double b = 2 * (p2 - 2 * p1 + p0);
    final double c = p1 - p0;
    final List<double> result = <double>[];
    if (a.abs() < 1e-12 * (b.abs() + c.abs())) {
      if (b != 0) result.add(-c / b);
    } else {
      final double root = b * b - 4 * a * c;
      if (root >= 0) {
        result.add((-b + math.sqrt(root)) / (2 * a));
        result.add((-b - math.sqrt(root)) / (2 * a));
      }
    }
    return result.where((double t) => t > 0 && t < 1);
  }

  static WoDrawingPoint _pointOf(WoDrawingPoint from, WoDrawingSegment s, double t) {
    final double u = 1 - t;
    final double k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t;
    return WoDrawingPoint(k0 * from.x + k1 * s.control1!.x + k2 * s.control2!.x + k3 * s.to.x,
        k0 * from.y + k1 * s.control1!.y + k2 * s.control2!.y + k3 * s.to.y);
  }

  /// The path as straight lines, which are at most [tolerance] away from it.
  List<List<WoDrawingPoint>> flattened(double tolerance) {
    final List<List<WoDrawingPoint>> result = <List<WoDrawingPoint>>[];
    for (final WoDrawingSegment s in segments) {
      if (s.kind == WoDrawingSegmentKind.move || result.isEmpty) {
        result.add(<WoDrawingPoint>[s.to]);
        continue;
      }
      final List<WoDrawingPoint> line = result.last;
      final WoDrawingPoint from = line.last;
      if (s.kind == WoDrawingSegmentKind.curve) {
        final WoDrawingPoint c1 = s.control1!, c2 = s.control2!;
        final double bend = math.max(
            WoDrawingPoint(from.x - 2 * c1.x + c2.x, from.y - 2 * c1.y + c2.y).distanceTo(const WoDrawingPoint(0, 0)),
            WoDrawingPoint(c1.x - 2 * c2.x + s.to.x, c1.y - 2 * c2.y + s.to.y).distanceTo(const WoDrawingPoint(0, 0)));
        final double steps = math.sqrt(0.75 * bend / math.max(tolerance, 1e-9));
        final int count = steps.isFinite ? steps.ceil().clamp(1, 200) : 1;
        for (int i = 1; i < count; i++) {
          line.add(_pointOf(from, s, i / count));
        }
      }
      line.add(s.to);
    }
    return result;
  }

  /// The dashes of a line along the path: [dashes] has the lengths of dashes and gaps in turn, an
  /// even number, and [offset] is where in them the path begins. Curves become
  /// lines that are not further than [tolerance] from them.
  WoDrawingPath dashed(List<double> dashes, {double offset = 0, double tolerance = 0.1}) {
    final double period = dashes.fold(0, (double sum, double d) => sum + d);
    if (dashes.isEmpty || !(period > 0) || !period.isFinite) return this;
    final List<WoDrawingSegment> result = <WoDrawingSegment>[];
    for (final List<WoDrawingPoint> line in flattened(tolerance)) {
      double length = 0;
      for (int i = 1; i < line.length; i++) {
        length += line[i].distanceTo(line[i - 1]);
      }
      // (so many that they cannot be told apart)
      if (length / period > 20000) return this;
      int part = 0;
      double left = offset % period;
      while (left >= dashes[part]) {
        left -= dashes[part];
        part = (part + 1) % dashes.length;
      }
      left = dashes[part] - left;
      if (part.isEven) result.add(WoDrawingSegment.move(line.first));
      for (int i = 1; i < line.length; i++) {
        final WoDrawingPoint from = line[i - 1], to = line[i];
        final double size = from.distanceTo(to);
        double at = 0;
        while (size - at > left) {
          at += left;
          final WoDrawingPoint p =
              WoDrawingPoint(from.x + (to.x - from.x) * at / size, from.y + (to.y - from.y) * at / size);
          result.add(part.isEven ? WoDrawingSegment.line(p) : WoDrawingSegment.move(p));
          part = (part + 1) % dashes.length;
          left = dashes[part];
        }
        left -= size - at;
        if (part.isEven) result.add(WoDrawingSegment.line(to));
      }
    }
    return WoDrawingPath(result);
  }

  /// Whether the point is inside; by the rule `evenodd` or else `nonzero` of SVG. Open
  /// lines count as closed.
  bool contains(double x, double y, {bool evenOdd = false, double tolerance = 0.1}) {
    int around = 0;
    int crossings = 0;
    for (final List<WoDrawingPoint> line in flattened(tolerance)) {
      for (int i = 0; i < line.length; i++) {
        final WoDrawingPoint a = line[i];
        final WoDrawingPoint b = line[(i + 1) % line.length];
        if ((a.y <= y) == (b.y <= y)) continue;
        if (a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y) <= x) continue;
        crossings++;
        around += a.y < b.y ? 1 : -1;
      }
    }
    return evenOdd ? crossings.isOdd : around != 0;
  }

  /// The distance of the point to the line, infinite if the path is empty.
  double distanceTo(double x, double y, {double tolerance = 0.1}) {
    double result = double.infinity;
    final WoDrawingPoint p = WoDrawingPoint(x, y);
    for (final List<WoDrawingPoint> line in flattened(tolerance)) {
      if (line.length == 1) result = math.min(result, p.distanceTo(line.single));
      for (int i = 0; i + 1 < line.length; i++) {
        result = math.min(result, _distance(line[i], line[i + 1], x, y));
      }
    }
    return result;
  }
}

// How far ([x], [y]) is from the line between [a] and [b].
double _distance(WoDrawingPoint a, WoDrawingPoint b, double x, double y) {
  final double dx = b.x - a.x, dy = b.y - a.y;
  final double length = dx * dx + dy * dy;
  final double t = length == 0 ? 0 : (((x - a.x) * dx + (y - a.y) * dy) / length).clamp(0.0, 1.0);
  return WoDrawingPoint(x, y).distanceTo(WoDrawingPoint(a.x + t * dx, a.y + t * dy));
}

String _pair(WoDrawingPoint p) => '${_format(p.x)} ${_format(p.y)}';

class _PathReader {
  _PathReader(this.text);

  final String text;
  final List<WoDrawingSegment> _result = <WoDrawingSegment>[];
  int _at = 0;
  double _x = 0, _y = 0;
  WoDrawingPoint _start = const WoDrawingPoint(0, 0);

  static final RegExp _space = RegExp(r'[\s,]*');
  static final RegExp _numberPattern = RegExp(_number);
  static final RegExp _flag = RegExp('[01]');

  void _skip() => _at = _space.matchAsPrefix(text, _at)!.end;

  double? _next([RegExp? pattern]) {
    _skip();
    final Match? m = (pattern ?? _numberPattern).matchAsPrefix(text, _at);
    if (m == null) return null;
    _at = m.end;
    return double.parse(m[0]!);
  }

  WoDrawingPath read() {
    String? command;
    String before = '';
    // the control point before, for S and T
    double lastX = 0, lastY = 0;
    while (true) {
      _skip();
      if (_at >= text.length) break;
      if (RegExp('[A-Za-z]').hasMatch(text[_at])) {
        command = text[_at++];
      } else if (command == null || command == 'Z' || command == 'z') {
        break;
      } else if (command == 'M') {
        command = 'L';
      } else if (command == 'm') {
        command = 'l';
      }
      final String kind = command.toUpperCase();
      if (_result.isEmpty && kind != 'M') break;
      final int count = const <String, int>{
            'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, 'Q': 4, 'T': 2, 'A': 7, 'Z': 0, //
          }[kind] ??
          -1;
      if (count < 0) break;
      final List<double> v = <double>[];
      for (int i = 0; i < count; i++) {
        final double? value = _next(kind == 'A' && (i == 3 || i == 4) ? _flag : null);
        if (value == null) return WoDrawingPath(_result);
        v.add(value);
      }
      if (command != kind && kind != 'Z') {
        if (kind == 'V') {
          v[0] += _y;
        } else if (kind == 'A') {
          v[5] += _x;
          v[6] += _y;
        } else {
          for (int i = 0; i < count; i++) {
            v[i] += i.isEven ? _x : _y;
          }
        }
      }
      // after closing, a line begins where the closed one did
      if (before == 'Z' && kind != 'M' && kind != 'Z') _result.add(WoDrawingSegment.move(_start));
      switch (kind) {
        case 'M':
          _start = WoDrawingPoint(v[0], v[1]);
          _result.add(WoDrawingSegment.move(_start));
        case 'L':
          _result.add(WoDrawingSegment.line(WoDrawingPoint(v[0], v[1])));
        case 'H':
          _result.add(WoDrawingSegment.line(WoDrawingPoint(v[0], _y)));
        case 'V':
          _result.add(WoDrawingSegment.line(WoDrawingPoint(_x, v[0])));
        case 'C':
          _result.add(WoDrawingPath._curve(v[0], v[1], v[2], v[3], v[4], v[5]));
          (lastX, lastY) = (v[2], v[3]);
        case 'S':
          final bool smooth = before == 'C' || before == 'S';
          _result.add(WoDrawingPath._curve(
              smooth ? 2 * _x - lastX : _x, smooth ? 2 * _y - lastY : _y, v[0], v[1], v[2], v[3]));
          (lastX, lastY) = (v[0], v[1]);
        case 'Q' || 'T':
          final bool smooth = before == 'Q' || before == 'T';
          final double cx = kind == 'Q' ? v[0] : (smooth ? 2 * _x - lastX : _x);
          final double cy = kind == 'Q' ? v[1] : (smooth ? 2 * _y - lastY : _y);
          final double x = v[count - 2], y = v[count - 1];
          _result.add(WoDrawingPath._curve(_x + (cx - _x) * 2 / 3, _y + (cy - _y) * 2 / 3, x + (cx - x) * 2 / 3,
              y + (cy - y) * 2 / 3, x, y));
          (lastX, lastY) = (cx, cy);
        case 'A':
          _arc(v[0].abs(), v[1].abs(), v[2] * math.pi / 180, v[3] == 1, v[4] == 1, v[5], v[6]);
        case 'Z':
          if (before != 'Z') _result.add(WoDrawingSegment.close(_start));
      }
      before = kind;
      _x = _result.last.to.x;
      _y = _result.last.to.y;
    }
    return WoDrawingPath(_result);
  }

  // An arc as curves of at most a quarter each (SVG 1.1, F.6.5).
  void _arc(double rx, double ry, double turn, bool large, bool sweep, double x, double y) {
    if (x == _x && y == _y) return;
    if (rx == 0 || ry == 0) {
      _result.add(WoDrawingSegment.line(WoDrawingPoint(x, y)));
      return;
    }
    final double cos = math.cos(turn), sin = math.sin(turn);
    final double dx = (_x - x) / 2, dy = (_y - y) / 2;
    final double px = cos * dx + sin * dy, py = cos * dy - sin * dx;
    final double size = px * px / (rx * rx) + py * py / (ry * ry);
    if (size > 1) {
      rx *= math.sqrt(size);
      ry *= math.sqrt(size);
    }
    final double below = rx * rx * py * py + ry * ry * px * px;
    final double k = math.sqrt(math.max(0, rx * rx * ry * ry / below - 1)) * (large == sweep ? -1 : 1);
    final double cx = k * rx * py / ry, cy = -k * ry * px / rx;
    final double from = math.atan2((py - cy) / ry, (px - cx) / rx);
    double angle = math.atan2((-py - cy) / ry, (-px - cx) / rx) - from;
    if (sweep && angle < 0) angle += 2 * math.pi;
    if (!sweep && angle > 0) angle -= 2 * math.pi;
    final WoDrawingMatrix place = WoDrawingMatrix(
        cos * rx, sin * rx, -sin * ry, cos * ry, cos * cx - sin * cy + (_x + x) / 2, sin * cx + cos * cy + (_y + y) / 2);
    final int count = math.max(1, (angle.abs() / (math.pi / 2) - 1e-6).ceil());
    final double step = angle / count;
    final double reach = 4 / 3 * math.tan(step / 4);
    for (int i = 0; i < count; i++) {
      final double a = from + i * step, b = a + step;
      _result.add(WoDrawingSegment.curve(
        place.apply(math.cos(a) - reach * math.sin(a), math.sin(a) + reach * math.cos(a)),
        place.apply(math.cos(b) + reach * math.sin(b), math.sin(b) - reach * math.cos(b)),
        i == count - 1 ? WoDrawingPoint(x, y) : place.apply(math.cos(b), math.sin(b)),
      ));
    }
  }
}
