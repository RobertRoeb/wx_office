// The outlines of shapes: the presets of DrawingML (`a:prstGeom`), with the
// formulas of ECMA-376 part 1, 20.1.9, and those a file brings along
// (`a:custGeom`).

part of '../../wo_docx.dart';

/// How a path of a shape is filled, compared with the fill of the shape.
enum _PathFill { normal, none, lighter, lightest, darker, darkest }

// A path of a shape in its own coordinates, as SVG.
class _ShapePath {
  _ShapePath({this.fill = _PathFill.normal, this.stroke = true});

  final _PathFill fill;
  final bool stroke;

  // the commands: M, L (2 numbers), C (6), Z (none)
  final List<(String, List<double>)> commands = <(String, List<double>)>[];
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;

  void move(double x, double y) {
    commands.add(('M', <double>[x, y]));
    _startX = _x = x;
    _startY = _y = y;
  }

  void line(double x, double y) {
    commands.add(('L', <double>[x, y]));
    _x = x;
    _y = y;
  }

  void curve(double x1, double y1, double x2, double y2, double x, double y) {
    commands.add(('C', <double>[x1, y1, x2, y2, x, y]));
    _x = x;
    _y = y;
  }

  void quad(double x1, double y1, double x, double y) =>
      curve(_x + (x1 - _x) * 2 / 3, _y + (y1 - _y) * 2 / 3, x + (x1 - x) * 2 / 3, y + (y1 - y) * 2 / 3, x, y);

  void close() {
    commands.add(('Z', const <double>[]));
    _x = _startX;
    _y = _startY;
  }

  // An arc of an ellipse with the radii [rx] and [ry] from the current point,
  // which is at the angle [start], over [sweep] degrees (clockwise).
  void arc(double rx, double ry, double start, double sweep) {
    if (sweep == 0) return;
    // the angles are those seen from the centre, not those of the ellipse
    double inner(double degrees) {
      final double turns = (degrees / 360).floorToDouble();
      final double a = (degrees - turns * 360) * pi / 180;
      if (rx == 0 || ry == 0 || rx == ry) return degrees * pi / 180;
      double t = atan2(rx * sin(a), ry * cos(a));
      if (t < -1e-9) t += 2 * pi;
      return t + turns * 2 * pi;
    }

    final double from = inner(start);
    final double to = inner(start + sweep);
    final double cx = _x - rx * cos(from);
    final double cy = _y - ry * sin(from);
    final int parts = max(1, ((to - from).abs() / (pi / 2) - 1e-6).ceil());
    final double step = (to - from) / parts;
    final double k = 4 / 3 * tan(step / 4);
    for (int i = 0; i < parts; i++) {
      final double a = from + i * step;
      final double b = a + step;
      curve(cx + rx * (cos(a) - k * sin(a)), cy + ry * (sin(a) + k * cos(a)), cx + rx * (cos(b) + k * sin(b)),
          cy + ry * (sin(b) - k * cos(b)), cx + rx * cos(b), cy + ry * sin(b));
    }
  }

  void poly(List<double> points, {bool closed = true}) {
    for (int i = 0; i + 1 < points.length; i += 2) {
      i == 0 ? move(points[0], points[1]) : line(points[i], points[i + 1]);
    }
    if (closed) close();
  }

  void rect(double left, double top, double right, double bottom) =>
      poly(<double>[left, top, right, top, right, bottom, left, bottom]);

  // (the other way round with [reverse]: a hole)
  void ellipse(double left, double top, double right, double bottom, {bool reverse = false}) {
    move(left, (top + bottom) / 2);
    arc((right - left) / 2, (bottom - top) / 2, 180, reverse ? -360 : 360);
    close();
  }

  // The same with every point moved by [map].
  _ShapePath mapped((double, double) Function(double x, double y) map) {
    final _ShapePath result = _ShapePath(fill: fill, stroke: stroke);
    for (final (String command, List<double> v) in commands) {
      result.commands.add((
        command,
        <double>[
          for (int i = 0; i + 1 < v.length; i += 2) ...<double>[map(v[i], v[i + 1]).$1, map(v[i], v[i + 1]).$2],
        ]
      ));
    }
    return result;
  }

  String get svg => <String>[
        for (final (String command, List<double> v) in commands) '$command${v.map(_short).join(' ')}',
      ].join();

  static String _short(double v) {
    final double r = (v * 100).roundToDouble() / 100;
    return r == r.truncateToDouble() ? '${r.toInt()}' : '$r';
  }
}

// The rectangle for the text in a shape.
typedef _TextBounds = ({double left, double top, double right, double bottom});

// The outline of a shape.
class _ShapeGeometry {
  _ShapeGeometry(this.paths, this.text);

  final List<_ShapePath> paths;
  final _TextBounds text;
}

// The preset [name] in the size [w] x [h]; [given] are the values of its
// handles in the file (`a:avLst`). One that is not known is a rectangle.
_ShapeGeometry _presetGeometry(String name, double w, double h, Map<String, double> given) {
  if (!name.startsWith('line') && !name.contains('Connector')) {
    // (the formulas divide by them)
    w = max(w, 1);
    h = max(h, 1);
  }
  final double ss = min(w, h);
  final double hc = w / 2;
  final double vc = h / 2;
  _TextBounds text = (left: 0, top: 0, right: w, bottom: h);
  void inside(double left, double top, double right, double bottom) =>
      text = (left: left, top: top, right: right, bottom: bottom);
  final List<_ShapePath> paths = <_ShapePath>[];
  _ShapePath path({_PathFill fill = _PathFill.normal, bool stroke = true}) {
    final _ShapePath p = _ShapePath(fill: fill, stroke: stroke);
    paths.add(p);
    return p;
  }

  // a handle as a part of 1, not below [least] or above [most]
  double adj(String handle, double usual, {double least = 0, double most = double.infinity}) =>
      max(least, min(most, (given[handle] ?? given[handle == 'adj' ? 'adj1' : handle] ?? usual) / 100000));
  double angle(String handle, double usual) => (given[handle] ?? usual * 60000) / 60000 % 360;
  double turn(double from, double to) => (to - from) % 360 == 0 ? 360 : (to - from) % 360;
  void ellipseText() {
    final double x = hc * (1 - sqrt1_2), y = vc * (1 - sqrt1_2);
    inside(x, y, w - x, h - y);
  }

  // A shape pointing to the right, made by [make] in its own width and height,
  // turned so that it points to [to].
  void pointing(String to, void Function(_ShapePath p, double w, double h) make) {
    final bool upright = to == 'up' || to == 'down';
    final _ShapePath p = _ShapePath();
    make(p, upright ? h : w, upright ? w : h);
    paths.add(switch (to) {
      'left' => p.mapped((double x, double y) => (w - x, y)),
      'down' => p.mapped((double x, double y) => (y, x)),
      'up' => p.mapped((double x, double y) => (y, h - x)),
      _ => p,
    });
  }

  // A rectangle whose corners are round or cut off ([cut]), from the top left
  // one clockwise.
  void corners(List<double> size, List<bool> cut) {
    final _ShapePath p = path();
    p.move(0, size[0]);
    void corner(int i, double x, double y, double start) => cut[i]
        ? p.line(x, y)
        : p.arc(size[i], size[i], start, size[i] == 0 ? 0 : 90);
    corner(0, size[0], 0, 180);
    p.line(w - size[1], 0);
    corner(1, w, size[1], 270);
    p.line(w, h - size[2]);
    corner(2, w - size[2], h, 0);
    p.line(size[3], h);
    corner(3, 0, h - size[3], 90);
    p.close();
    final double in_ = size.reduce(max) * (cut.contains(true) ? 0.5 : 1 - sqrt1_2);
    inside(in_, in_, w - in_, h - in_);
  }

  void star(int points, double inner, {double hf = 1, double vf = 1}) {
    final double r = adj('adj', inner, most: 0.5) * 2;
    final double rx = hc * hf, ry = vc * vf, cy = vc * vf;
    final List<double> all = <double>[
      for (int i = 0; i < 2 * points; i++) ...<double>[
        hc + rx * (i.isEven ? 1 : r) * sin(i * pi / points),
        cy - ry * (i.isEven ? 1 : r) * cos(i * pi / points),
      ],
    ];
    path().poly(all);
    final double x = rx * r * sqrt1_2, y = ry * r * sqrt1_2;
    inside(hc - x, cy - y, hc + x, min(h, cy + y));
  }

  // A regular polygon with a corner at the top.
  void regular(int sides, double hf, double vf) => path().poly(<double>[
        for (int i = 0; i < sides; i++) ...<double>[
          hc + hc * hf * sin(2 * pi * i / sides),
          vc * vf - vc * vf * cos(2 * pi * i / sides),
        ],
      ]);

  // A callout: [lines] is the number of pieces of its line.
  void lineCallout(int lines, {required bool border, required bool accent}) {
    path(stroke: border).rect(0, 0, w, h);
    const List<List<double>> usual = <List<double>>[
      <double>[18750, -8333, 112500, -38333],
      <double>[18750, -8333, 18750, -16667, 112500, -46667],
      <double>[18750, -8333, 18750, -16667, 100000, -16667, 112963, -8333],
    ];
    double at(int i) => adj('adj${i + 1}', usual[lines - 1][i], least: double.negativeInfinity);
    final double x = w * at(1);
    if (accent) path(fill: _PathFill.none).poly(<double>[x, 0, x, h], closed: false);
    path(fill: _PathFill.none).poly(
        <double>[for (int i = 0; i <= lines; i++) ...<double>[w * at(2 * i + 1), h * at(2 * i)]], closed: false);
  }

  // A rectangle with a tip; round corners of [r].
  void tipped(double r) {
    final double dx = w * adj('adj1', -20833, least: double.negativeInfinity);
    final double dy = h * adj('adj2', 62500, least: double.negativeInfinity);
    final double tx = hc + dx, ty = vc + dy;
    final bool upright = dy.abs() >= (dx * h / w).abs();
    final double x1 = w * (dx > 0 ? 7 : 2) / 12, x2 = w * (dx > 0 ? 10 : 5) / 12;
    final double y1 = h * (dy > 0 ? 7 : 2) / 12, y2 = h * (dy > 0 ? 10 : 5) / 12;
    final _ShapePath p = path();
    p.move(0, r);
    p.arc(r, r, 180, r == 0 ? 0 : 90);
    if (upright && dy < 0) p..line(x1, 0)..line(tx, ty)..line(x2, 0);
    p.line(w - r, 0);
    p.arc(r, r, 270, r == 0 ? 0 : 90);
    if (!upright && dx > 0) p..line(w, y1)..line(tx, ty)..line(w, y2);
    p.line(w, h - r);
    p.arc(r, r, 0, r == 0 ? 0 : 90);
    if (upright && dy >= 0) p..line(x2, h)..line(tx, ty)..line(x1, h);
    p.line(r, h);
    p.arc(r, r, 90, r == 0 ? 0 : 90);
    if (!upright && dx <= 0) p..line(0, y2)..line(tx, ty)..line(0, y1);
    p.close();
    final double in_ = r * (1 - sqrt1_2);
    inside(in_, in_, w - in_, h - in_);
  }

  void cloud() {
    final _ShapePath p = _ShapePath()..move(3900, 14370);
    for (final List<double> a in const <List<double>>[
      <double>[6753, 9190, -11429249, 7426832], <double>[5333, 7267, -8646143, 5396714],
      <double>[4365, 5945, -8748475, 5983381], <double>[4857, 6595, -7859164, 7034504],
      <double>[5333, 7273, -4722533, 6541615], <double>[6775, 9220, -2776035, 7816140],
      <double>[5785, 7867, 37501, 6842000], <double>[6752, 9215, 1347096, 6910353],
      <double>[7720, 10543, 3974558, 4542661], <double>[4360, 5918, -16496525, 8804134],
      <double>[4345, 5945, -14809710, 9151131], //
    ]) {
      p.arc(a[0], a[1], a[2] / 60000, a[3] / 60000);
    }
    p.close();
    paths.add(p.mapped((double x, double y) => (x * w / 43200, y * h / 43200)));
    inside(w * 2977 / 21600, h * 3262 / 21600, w * 17087 / 21600, h * 17337 / 21600);
  }

  // [points] in a grid of [n] x [n]
  void grid(double n, List<double> points, {_PathFill fill = _PathFill.normal, bool stroke = true, bool closed = true}) =>
      path(fill: fill, stroke: stroke).poly(
          <double>[for (int i = 0; i < points.length; i++) points[i] * (i.isEven ? w : h) / n], closed: closed);

  void innerLines(List<List<double>> lines) {
    for (final List<double> l in lines) {
      path(fill: _PathFill.none).poly(l, closed: false);
    }
  }

  // The outline of a brace or bracket is drawn, the area beside it filled.
  void open(void Function(_ShapePath p) make, {bool closed = false}) {
    final _ShapePath area = path(stroke: false);
    make(area);
    area.close();
    make(path(fill: _PathFill.none));
  }

  switch (name) {
    case 'roundRect' || 'flowChartAlternateProcess':
      final double r = ss * (name == 'roundRect' ? adj('adj', 16667, most: 0.5) : 1 / 6);
      corners(<double>[r, r, r, r], const <bool>[false, false, false, false]);
    case 'round1Rect':
      corners(<double>[0, ss * adj('adj', 16667, most: 0.5), 0, 0], const <bool>[false, false, false, false]);
    case 'round2SameRect' || 'snip2SameRect':
      final double a = ss * adj('adj1', 16667, most: 0.5), b = ss * adj('adj2', 0, most: 0.5);
      corners(<double>[a, a, b, b], List<bool>.filled(4, name.startsWith('snip')));
    case 'round2DiagRect' || 'snip2DiagRect':
      final bool snip = name.startsWith('snip');
      final double a = ss * adj('adj1', snip ? 0 : 16667, most: 0.5), b = ss * adj('adj2', snip ? 16667 : 0, most: 0.5);
      corners(<double>[a, b, a, b], List<bool>.filled(4, snip));
    case 'snip1Rect':
      corners(<double>[0, ss * adj('adj', 16667, most: 0.5), 0, 0], const <bool>[true, true, true, true]);
    case 'snipRoundRect':
      corners(<double>[ss * adj('adj1', 16667, most: 0.5), ss * adj('adj2', 16667, most: 0.5), 0, 0],
          const <bool>[false, true, true, true]);
    case 'plaque':
      final double r = ss * adj('adj', 16667, most: 0.5);
      path()
        ..move(0, r)
        ..arc(r, r, 90, -90)
        ..line(w - r, 0)
        ..arc(r, r, 180, -90)
        ..line(w, h - r)
        ..arc(r, r, 270, -90)
        ..line(r, h)
        ..arc(r, r, 0, -90)
        ..close();
      inside(r * sqrt1_2, r * sqrt1_2, w - r * sqrt1_2, h - r * sqrt1_2);
    case 'ellipse' || 'flowChartConnector':
      path().ellipse(0, 0, w, h);
      ellipseText();
    case 'triangle' || 'flowChartExtract':
      final double x = w * adj('adj', 50000, most: 1);
      path().poly(<double>[x, 0, w, h, 0, h]);
      inside(x / 2, vc, x / 2 + hc, h);
    case 'rtTriangle':
      path().poly(<double>[0, 0, w, h, 0, h]);
      inside(w / 12, h * 7 / 12, w * 7 / 12, h * 11 / 12);
    case 'diamond' || 'flowChartDecision' || 'flowChartSort':
      path().poly(<double>[hc, 0, w, vc, hc, h, 0, vc]);
      if (name == 'flowChartSort') innerLines(<List<double>>[<double>[0, vc, w, vc]]);
      inside(w / 4, h / 4, w * 3 / 4, h * 3 / 4);
    case 'parallelogram' || 'flowChartInputOutput':
      final double x = name == 'parallelogram' ? min(w, ss * adj('adj', 25000)) : w / 5;
      path().poly(<double>[0, h, x, 0, w, 0, w - x, h]);
      inside(x / 2 + w / 12, h / 12, w - x / 2 - w / 12, h * 11 / 12);
    case 'trapezoid' || 'nonIsoscelesTrapezoid':
      final bool even = name == 'trapezoid';
      final double a = min(hc, ss * adj(even ? 'adj' : 'adj1', 25000));
      final double b = even ? a : min(hc, ss * adj('adj2', 25000));
      path().poly(<double>[0, h, a, 0, w - b, 0, w, h]);
      inside(a * 2 / 3, h * a / w * 2 / 3, w - b * 2 / 3, h);
    case 'pentagon':
      regular(5, 1.05146, 1.10557);
      inside(w * 0.191, h * 0.236, w * 0.809, h);
    case 'hexagon':
      final double x = min(hc, ss * adj('adj', 25000));
      path().poly(<double>[0, vc, x, 0, w - x, 0, w, vc, w - x, h, x, h]);
      inside(x / 2, h * x / w / 2, w - x / 2, h - h * x / w / 2);
    case 'heptagon':
      regular(7, 1.02572, 1.05210);
      inside(w * 0.1, h * 0.198, w * 0.9, h * 0.8);
    case 'octagon':
      final double x = ss * adj('adj', 29289, most: 0.5);
      path().poly(<double>[0, x, x, 0, w - x, 0, w, x, w, h - x, w - x, h, x, h, 0, h - x]);
      inside(x / 2, x / 2, w - x / 2, h - x / 2);
    case 'decagon':
      path().poly(<double>[
        for (int i = 0; i < 10; i++) ...<double>[hc - hc * cos(pi * i / 5), vc - vc * 1.05146 * sin(pi * i / 5)],
      ]);
      inside(w * 0.096, h * 0.19, w * 0.904, h * 0.81);
    case 'dodecagon':
      grid(21600, const <double>[
        0, 7906, 2894, 2894, 7906, 0, 13694, 0, 18706, 2894, 21600, 7906, //
        21600, 13694, 18706, 18706, 13694, 21600, 7906, 21600, 2894, 18706, 0, 13694,
      ]);
      inside(w * 0.134, h * 0.134, w * 0.866, h * 0.866);
    case 'star4':
      star(4, 12500);
    case 'star5':
      star(5, 19098, hf: (given['hf'] ?? 105146) / 100000, vf: (given['vf'] ?? 110557) / 100000);
    case 'star6':
      star(6, 28868, hf: (given['hf'] ?? 115470) / 100000);
    case 'star7':
      star(7, 34601, hf: (given['hf'] ?? 102572) / 100000, vf: (given['vf'] ?? 105210) / 100000);
    case 'star10':
      star(10, 42533, hf: (given['hf'] ?? 105146) / 100000);
    case 'star8' || 'star12' || 'star16' || 'star24' || 'star32':
      star(int.parse(name.substring(4)), 37500);
    case 'irregularSeal1':
      grid(21600, const <double>[
        10800, 5800, 14522, 0, 14155, 5325, 18380, 4457, 16702, 7315, 21097, 8137, 17607, 10475, 21600, 13290, //
        16837, 12942, 18145, 18095, 14020, 14457, 13247, 19737, 10532, 14935, 8485, 21600, 7715, 15627, 4762, 17617,
        5667, 13937, 135, 14587, 3722, 11775, 0, 8615, 4627, 7617, 370, 2295, 7312, 6320, 8352, 2295,
      ]);
      inside(w * 4627 / 21600, h * 6320 / 21600, w * 16702 / 21600, h * 13937 / 21600);
    case 'irregularSeal2':
      grid(21600, const <double>[
        11462, 4342, 14790, 0, 14525, 5777, 18007, 3172, 16380, 6532, 21600, 6645, 16985, 9402, 18270, 11290, //
        16380, 12310, 18877, 15632, 14640, 14350, 14942, 17370, 12180, 15935, 11612, 18842, 9872, 17370, 8700, 19712,
        7527, 18125, 4917, 21600, 4805, 18240, 1285, 17825, 3330, 15370, 0, 12877, 3935, 11592, 1172, 8270,
        5372, 7817, 4502, 3625, 8550, 6382, 9722, 1887,
      ]);
      inside(w * 5372 / 21600, h * 6382 / 21600, w * 14640 / 21600, h * 15935 / 21600);
    case 'plus':
      final double x = ss * adj('adj', 25000, most: 0.5);
      path().poly(<double>[
        0, x, x, x, x, 0, w - x, 0, w - x, x, w, x, w, h - x, w - x, h - x, w - x, h, x, h, x, h - x, 0, h - x, //
      ]);
      w >= h ? inside(0, x, w, h - x) : inside(x, 0, w - x, h);
    case 'donut':
      final double d = ss * adj('adj', 25000, most: 0.5);
      path()
        ..ellipse(0, 0, w, h)
        ..ellipse(d, d, w - d, h - d, reverse: true);
      ellipseText();
    case 'noSmoking':
      final double d = ss * adj('adj', 18750, most: 0.5);
      final double rx = hc - d, ry = vc - d;
      final double a = atan2(h, w);
      final double m = rx * ry / sqrt(pow(ry * cos(a), 2) + pow(rx * sin(a), 2));
      final double da = atan(d / 2 / m) * 180 / pi;
      final double start = a * 180 / pi;
      final _ShapePath p = path()..ellipse(0, 0, w, h);
      for (final double from in <double>[start - da, start - da + 180]) {
        final double t = atan2(rx * sin(from * pi / 180), ry * cos(from * pi / 180));
        p
          ..move(hc + rx * cos(t), vc + ry * sin(t))
          ..arc(rx, ry, from, -180 + 2 * da)
          ..close();
      }
      ellipseText();
    case 'blockArc':
      final double from = angle('adj1', 180), to = angle('adj2', 0);
      final double d = ss * adj('adj3', 25000, most: 0.5), sweep = turn(from, to);
      final _ShapePath p = path();
      (double, double) at(double rx, double ry, double a) {
        final double t = atan2(rx * sin(a * pi / 180), ry * cos(a * pi / 180));
        return (hc + rx * cos(t), vc + ry * sin(t));
      }

      final (double x1, double y1) = at(hc, vc, from);
      final (double x2, double y2) = at(hc - d, vc - d, to);
      p
        ..move(x1, y1)
        ..arc(hc, vc, from, sweep)
        ..line(x2, y2)
        ..arc(hc - d, vc - d, to, -sweep)
        ..close();
    case 'pie' || 'chord' || 'arc':
      final double from = angle('adj1', name == 'pie' ? 0 : (name == 'chord' ? 45 : 270));
      final double to = angle('adj2', name == 'arc' ? 0 : 270);
      final double t = atan2(hc * sin(from * pi / 180), vc * cos(from * pi / 180));
      void round(_ShapePath p) => p
        ..move(hc + hc * cos(t), vc + vc * sin(t))
        ..arc(hc, vc, from, turn(from, to));
      final _ShapePath p = path(stroke: name != 'arc');
      round(p);
      if (name != 'chord') p.line(hc, vc);
      p.close();
      if (name == 'arc') round(path(fill: _PathFill.none));
      if (name != 'arc') ellipseText();
    case 'pieWedge':
      path()
        ..move(0, h)
        ..arc(w, h, 180, 90)
        ..line(w, h)
        ..close();
      inside(w * (1 - sqrt1_2), h * (1 - sqrt1_2), w, h);
    case 'teardrop':
      final double a = adj('adj', 100000, most: 2);
      final double x = hc + hc * a, y = vc - vc * a;
      path()
        ..move(0, vc)
        ..arc(hc, vc, 180, 90)
        ..quad((hc + x) / 2, 0, x, y)
        ..quad(w, (vc + y) / 2, w, vc)
        ..arc(hc, vc, 0, 180)
        ..close();
      ellipseText();
    case 'frame':
      final double d = ss * adj('adj1', 12500, most: 0.5);
      path()
        ..rect(0, 0, w, h)
        ..poly(<double>[d, d, d, h - d, w - d, h - d, w - d, d]);
      inside(d, d, w - d, h - d);
    case 'bevel':
      final double d = ss * adj('adj', 12500, most: 0.5);
      path(stroke: false).rect(d, d, w - d, h - d);
      path(fill: _PathFill.lighter, stroke: false).poly(<double>[0, 0, w, 0, w - d, d, d, d]);
      path(fill: _PathFill.darker, stroke: false).poly(<double>[0, h, d, h - d, w - d, h - d, w, h]);
      path(fill: _PathFill.lightest, stroke: false).poly(<double>[0, 0, d, d, d, h - d, 0, h]);
      path(fill: _PathFill.darkest, stroke: false).poly(<double>[w, 0, w, h, w - d, h - d, w - d, d]);
      path(fill: _PathFill.none)
        ..rect(0, 0, w, h)
        ..rect(d, d, w - d, h - d);
      innerLines(<List<double>>[
        <double>[0, 0, d, d], <double>[0, h, d, h - d], <double>[w, 0, w - d, d], <double>[w, h, w - d, h - d], //
      ]);
      inside(d, d, w - d, h - d);
    case 'halfFrame':
      final double x = min(w, ss * adj('adj2', 33333)), y = min(h - h * x / w, ss * adj('adj1', 33333));
      path().poly(<double>[0, 0, w, 0, w - y * w / h, y, x, y, x, h - x * h / w, 0, h]);
      inside(0, 0, w - y * w / h / 2, y);
    case 'corner':
      final double y = min(h, ss * adj('adj1', 50000)), x = min(w, ss * adj('adj2', 50000));
      path().poly(<double>[0, 0, x, 0, x, h - y, w, h - y, w, h, 0, h]);
      w >= h ? inside(0, h - y, w, h) : inside(0, 0, x, h);
    case 'diagStripe':
      final double a = adj('adj', 50000, most: 1);
      path().poly(<double>[0, h * a, w * a, 0, w, 0, 0, h]);
      inside(0, 0, w * (1 + a) / 2, h * (1 + a) / 2);
    case 'cube':
      final double d = ss * adj('adj', 25000, most: 1);
      path(stroke: false).rect(0, d, w - d, h);
      path(fill: _PathFill.lighter, stroke: false).poly(<double>[0, d, d, 0, w, 0, w - d, d]);
      path(fill: _PathFill.darker, stroke: false).poly(<double>[w - d, d, w, 0, w, h - d, w - d, h]);
      path(fill: _PathFill.none).poly(<double>[0, d, d, 0, w, 0, w, h - d, w - d, h, 0, h]);
      innerLines(<List<double>>[<double>[0, d, w - d, d, w, 0], <double>[w - d, d, w - d, h]]);
      inside(0, d, w - d, h);
    case 'can' || 'flowChartMagneticDisk':
      final double r = name == 'can' ? min(h / 4, ss * adj('adj', 25000) / 2) : h / 6;
      path(stroke: false)
        ..move(0, r)
        ..arc(hc, r, 180, -180)
        ..line(w, h - r)
        ..arc(hc, r, 0, 180)
        ..close();
      path(fill: name == 'can' ? _PathFill.lightest : _PathFill.normal, stroke: false).ellipse(0, 0, w, 2 * r);
      path(fill: _PathFill.none)
        ..move(w, r)
        ..arc(hc, r, 0, 180)
        ..arc(hc, r, 180, 180)
        ..line(w, h - r)
        ..arc(hc, r, 0, 180)
        ..line(0, r);
      inside(0, 2 * r, w, h - r);
    case 'flowChartMagneticDrum':
      final double r = w / 6;
      path(stroke: false)
        ..move(r, 0)
        ..line(w - r, 0)
        ..arc(r, vc, 270, 180)
        ..line(r, h)
        ..arc(r, vc, 90, 180)
        ..close();
      path(fill: _PathFill.none)
        ..move(w - r, h)
        ..arc(r, vc, 90, 180);
      path(fill: _PathFill.none)
        ..move(r, 0)
        ..line(w - r, 0)
        ..arc(r, vc, 270, 180)
        ..line(r, h)
        ..arc(r, vc, 90, 180)
        ..close();
      inside(r, 0, w * 4 / 6, h);
    case 'foldedCorner':
      final double d = ss * adj('adj', 16667, most: 0.5);
      final double x = w - d, y = h - d;
      path(stroke: false).poly(<double>[0, 0, w, 0, w, y, x, h, 0, h]);
      path(fill: _PathFill.darker, stroke: false).poly(<double>[x, h, x + d / 5, y + d / 5, w, y]);
      path(fill: _PathFill.none)
          .poly(<double>[x, h, x + d / 5, y + d / 5, w, y, x, h, 0, h, 0, 0, w, 0, w, y], closed: false);
      inside(0, 0, w, y);
    case 'smileyFace':
      path(stroke: false).ellipse(0, 0, w, h);
      final double rx = w * 1125 / 21600, ry = h * 1125 / 21600, y = h * 7570 / 21600;
      final _ShapePath eyes = path(fill: _PathFill.darker);
      for (final double x in <double>[w * 7340 / 21600, w * 14260 / 21600]) {
        eyes.ellipse(x - rx, y - ry, x + rx, y + ry);
      }
      final double d = h * adj('adj', 4653, least: -0.04653, most: 0.04653), m = h * 16515 / 21600;
      path(fill: _PathFill.none)
        ..move(w * 4969 / 21600, m - d)
        ..quad(hc, m + 3 * d, w * 16631 / 21600, m - d);
      path(fill: _PathFill.none).ellipse(0, 0, w, h);
      ellipseText();
    case 'heart':
      final double x1 = w * 49 / 48, x2 = w * 10 / 48;
      path()
        ..move(hc, h / 4)
        ..curve(hc + x2, -h / 3, hc + x1, h / 4, hc, h)
        ..curve(hc - x1, h / 4, hc - x2, -h / 3, hc, h / 4)
        ..close();
      inside(w / 6, h / 4, w * 5 / 6, h * 2 / 3);
    case 'lightningBolt':
      grid(21600, const <double>[
        8472, 0, 12860, 6080, 11050, 6797, 16577, 12007, 14767, 12877, 21600, 21600, //
        10012, 14915, 12222, 13987, 5022, 9705, 7602, 8382, 0, 3890,
      ]);
      inside(w * 8757 / 21600, h * 7437 / 21600, w * 13917 / 21600, h * 14277 / 21600);
    case 'sun':
      final double a = adj('adj', 25000, least: 0.125, most: 0.46875);
      final double r = 0.5 - a;
      final double g5 = 0.5 - r * 30274 / 32768, g6 = 0.5 - r * 12540 / 32768;
      final double g10 = g5 * 0.75, g11 = g6 * 0.75, g12 = g10 + 0.03662, g13 = g11 + 0.03662, g14 = g11 + 0.125;
      const double o1 = 18436 / 21600, o2 = 3163 / 21600;
      final _ShapePath p = path();
      for (final List<double> t in <List<double>>[
        <double>[1, .5, 1 - g10, 1 - g14, 1 - g10, g14],
        <double>[o1, o2, 1 - g12, g13, 1 - g13, g12],
        <double>[.5, 0, 1 - g14, g10, g14, g10],
        <double>[o2, o2, g13, g12, g12, g13],
        <double>[0, .5, g10, g14, g10, 1 - g14],
        <double>[o2, o1, g12, 1 - g13, g13, 1 - g12],
        <double>[.5, 1, g14, 1 - g10, 1 - g14, 1 - g10],
        <double>[o1, o1, 1 - g13, 1 - g12, 1 - g12, 1 - g13],
      ]) {
        p.poly(<double>[for (int i = 0; i < 6; i++) t[i] * (i.isEven ? w : h)]);
      }
      p.ellipse(w * a, h * a, w * (1 - a), h * (1 - a));
      final double in_ = 0.5 - r * sqrt1_2;
      inside(w * in_, h * in_, w * (1 - in_), h * (1 - in_));
    case 'moon':
      final double g = min(0.875, adj('adj', 50000));
      // the inner arc goes through both tips and the thickest place
      final double r = ((1 - g) * (1 - g) + 1) / (2 * (1 - g));
      final double end = atan2(1 * vc, (1 - g - r) * w) * 180 / pi;
      path()
        ..move(w, h)
        ..arc(w, vc, 90, 180)
        ..arc(r * w, r * vc, 360 - end, 2 * end - 360)
        ..close();
      inside(w * g / 4, h / 4, w * g, h * 3 / 4);
    case 'wave' || 'doubleWave':
      final bool twice = name == 'doubleWave';
      final double y = h * adj('adj1', twice ? 6250 : 12500, most: twice ? 0.125 : 0.2);
      final double shift = w * adj('adj2', 0, least: -0.1, most: 0.1) * 2;
      final double d = y * 10 / 3, top = max(0, -shift), bottom = max(0, shift), width = w - shift.abs();
      final int n = twice ? 2 : 1;
      final double part = width / n;
      final _ShapePath p = path()..move(top, y);
      for (int i = 0; i < n; i++) {
        final double x = top + i * part;
        p.curve(x + part / 3, y - d, x + part * 2 / 3, y + d, x + part, y);
      }
      p.line(bottom + width, h - y);
      for (int i = n; i > 0; i--) {
        final double x = bottom + i * part;
        p.curve(x - part / 3, h - y + d, x - part * 2 / 3, h - y - d, x - part, h - y);
      }
      p.close();
      inside(shift.abs(), 2 * y, w - shift.abs(), h - 2 * y);
    case 'cloud':
      cloud();
    case 'cloudCallout':
      cloud();
      final double dx = w * adj('adj1', -20833, least: double.negativeInfinity);
      final double dy = h * adj('adj2', 62500, least: double.negativeInfinity);
      // three bubbles on the way from the edge to the tip
      final double t = atan2(dy * w, dx * h);
      final double ex = hc + hc * cos(t), ey = vc + vc * sin(t), tx = hc + dx, ty = vc + dy;
      for (final (double at, double r) in <(double, double)>[(1, 1800 / 43200), (0.6, 1200 / 21600), (0.15, 1800 / 21600)]) {
        final double x = ex + (tx - ex) * at, y = ey + (ty - ey) * at;
        path().ellipse(x - ss * r, y - ss * r, x + ss * r, y + ss * r);
      }
    case 'wedgeRectCallout':
      tipped(0);
    case 'wedgeRoundRectCallout':
      tipped(ss * adj('adj3', 16667, most: 0.5));
    case 'wedgeEllipseCallout':
      final double dx = w * adj('adj1', -20833, least: double.negativeInfinity);
      final double dy = h * adj('adj2', 62500, least: double.negativeInfinity);
      final double a = atan2(dy * w, dx * h) + 11 * pi / 180;
      final double x = hc + hc * cos(a), y = vc + vc * sin(a);
      final _ShapePath p = path()..move(hc + dx, vc + dy)..line(x, y);
      // (in steps of the angle in the ellipse)
      for (int i = 0; i < 4; i++) {
        const double step = 338 / 4 * pi / 180;
        final double b = a + i * step, c = b + step, k = 4 / 3 * tan(step / 4);
        p.curve(hc + hc * (cos(b) - k * sin(b)), vc + vc * (sin(b) + k * cos(b)), hc + hc * (cos(c) + k * sin(c)),
            vc + vc * (sin(c) - k * cos(c)), hc + hc * cos(c), vc + vc * sin(c));
      }
      p.close();
      ellipseText();
    case 'borderCallout1' || 'borderCallout2' || 'borderCallout3' || 'callout1' || 'callout2' || 'callout3' || //
          'accentCallout1' || 'accentCallout2' || 'accentCallout3' || //
          'accentBorderCallout1' || 'accentBorderCallout2' || 'accentBorderCallout3':
      lineCallout(int.parse(name.substring(name.length - 1)),
          border: name.toLowerCase().contains('border'), accent: name.startsWith('accent'));
    case 'rightArrow' || 'leftArrow' || 'upArrow' || 'downArrow' || 'notchedRightArrow' || 'stripedRightArrow':
      final String to = name.startsWith('left') ? 'left' : (name.startsWith('up') ? 'up' : (name.startsWith('down') ? 'down' : 'right'));
      final double a = adj('adj1', 50000, most: 1), head = ss * adj('adj2', 50000);
      pointing(to, (_ShapePath p, double w, double h) {
        final double x = max(0, w - head), y = h / 2 * (1 - a);
        if (name == 'stripedRightArrow') {
          p
            ..rect(0, y, ss / 32, h - y)
            ..rect(ss / 16, y, ss / 8, h - y)
            ..poly(<double>[ss * 5 / 32, y, x, y, x, 0, w, h / 2, x, h, x, h - y, ss * 5 / 32, h - y]);
          return;
        }
        p.poly(<double>[
          0, y, x, y, x, 0, w, h / 2, x, h, x, h - y, 0, h - y, //
          if (name == 'notchedRightArrow') ...<double>[min(x, head) * a, h / 2],
        ]);
      });
      if (to == 'up' || to == 'down') {
        final double tip = min(h, head) * a;
        inside(hc * (1 - a), to == 'up' ? min(h, head) - tip : 0, w - hc * (1 - a), to == 'up' ? h : h - min(h, head) + tip);
      } else {
        final double tip = min(w, head) * a;
        inside(to == 'left' ? min(w, head) - tip : 0, vc * (1 - a), to == 'left' ? w : w - min(w, head) + tip, h - vc * (1 - a));
      }
    case 'leftRightArrow' || 'upDownArrow':
      final bool upright = name == 'upDownArrow';
      final double a = adj('adj1', 50000, most: 1), head = ss * adj('adj2', 50000);
      pointing(upright ? 'down' : 'right', (_ShapePath p, double w, double h) {
        final double x = min(w / 2, head), y = h / 2 * (1 - a);
        p.poly(<double>[
          0, h / 2, x, 0, x, y, w - x, y, w - x, 0, w, h / 2, w - x, h, w - x, h - y, x, h - y, x, h, //
        ]);
      });
      upright ? inside(hc * (1 - a), 0, w - hc * (1 - a), h) : inside(0, vc * (1 - a), w, h - vc * (1 - a));
    case 'rightArrowCallout' || 'leftArrowCallout' || 'upArrowCallout' || 'downArrowCallout' || //
          'leftRightArrowCallout' || 'upDownArrowCallout':
      final bool both = name.startsWith('leftRight') || name.startsWith('upDown');
      final String to = both
          ? (name.startsWith('up') ? 'down' : 'right')
          : name.substring(0, name.indexOf('Arrow'));
      final double across = to == 'up' || to == 'down' ? w : h;
      final double a2 = adj('adj2', 25000, most: across / ss / 2), a1 = adj('adj1', 25000, most: 2 * a2);
      final double head = ss * adj('adj3', 25000), box = adj('adj4', both ? 48123 : 64977, most: 1);
      pointing(to, (_ShapePath p, double w, double h) {
        final double m = h / 2, n = ss * a1 / 2, o = ss * a2, x = w - head;
        final double end = both ? w / 2 * (1 + box) : w * box;
        p.poly(<double>[
          if (both) ...<double>[
            0, m, head, m - o, head, m - n, w - end, m - n, w - end, 0, //
          ] else ...<double>[0, 0],
          end, 0, end, m - n, x, m - n, x, m - o, w, m, x, m + o, x, m + n, end, m + n, end, h, //
          if (both) ...<double>[
            w - end, h, w - end, m + n, head, m + n, head, m + o, //
          ] else ...<double>[0, h],
        ]);
      });
      final double rest = both ? (1 - box) / 2 : 1 - box;
      switch (to) {
        case 'down':
          inside(0, both ? h * rest : 0, w, h * (1 - rest));
        case 'up':
          inside(0, h * rest, w, h);
        case 'left':
          inside(w * rest, 0, w, h);
        default:
          inside(both ? w * rest : 0, 0, w * (1 - rest), h);
      }
    case 'quadArrow':
      final double a2 = adj('adj2', 22500, most: 0.5), a1 = adj('adj1', 22500, most: 2 * a2);
      final double x = ss * adj('adj3', 22500, most: 0.5 - a2), o = ss * a2, n = ss * a1 / 2;
      path().poly(<double>[
        0, vc, x, vc - o, x, vc - n, hc - n, vc - n, hc - n, x, hc - o, x, hc, 0, hc + o, x, hc + n, x, hc + n, vc - n, //
        w - x, vc - n, w - x, vc - o, w, vc, w - x, vc + o, w - x, vc + n, hc + n, vc + n, hc + n, h - x, hc + o, h - x,
        hc, h, hc - o, h - x, hc - n, h - x, hc - n, vc + n, x, vc + n, x, vc + o,
      ]);
      inside(x, vc - n, w - x, vc + n);
    case 'quadArrowCallout':
      final double a2 = adj('adj2', 18515, most: 0.5), a1 = adj('adj1', 18515, most: 2 * a2);
      final double x = ss * adj('adj3', 18515, most: 0.5 - a2), o = ss * a2, n = ss * a1 / 2;
      final double box = adj('adj4', 48123, most: 1), bx = hc * (1 - box), by = vc * (1 - box);
      path().poly(<double>[
        0, vc, x, vc - o, x, vc - n, bx, vc - n, bx, by, hc - n, by, hc - n, x, hc - o, x, hc, 0, hc + o, x, hc + n, x, //
        hc + n, by, w - bx, by, w - bx, vc - n, w - x, vc - n, w - x, vc - o, w, vc, w - x, vc + o, w - x, vc + n,
        w - bx, vc + n, w - bx, h - by, hc + n, h - by, hc + n, h - x, hc + o, h - x, hc, h, hc - o, h - x, hc - n, h - x,
        hc - n, h - by, bx, h - by, bx, vc + n, x, vc + n, x, vc + o,
      ]);
      inside(bx, by, w - bx, h - by);
    case 'chartPlus' || 'chartStar' || 'chartX':
      path(stroke: false).rect(0, 0, w, h);
      innerLines(<List<double>>[
        if (name != 'chartPlus') ...<List<double>>[<double>[0, 0, w, h], <double>[w, 0, 0, h]],
        if (name != 'chartX') <double>[hc, 0, hc, h],
        if (name == 'chartPlus') <double>[0, vc, w, vc],
      ]);
    case 'leftRightUpArrow':
      final double a2 = adj('adj2', 25000, most: 0.5), a1 = adj('adj1', 25000, most: 2 * a2), x = ss * adj('adj3', 25000);
      final double o = ss * a2, n = ss * a1 / 2, y = h - o;
      path().poly(<double>[
        0, y, x, h - 2 * o, x, y - n, hc - n, y - n, hc - n, x, hc - o, x, hc, 0, hc + o, x, hc + n, x, hc + n, y - n, //
        w - x, y - n, w - x, h - 2 * o, w, y, w - x, h, w - x, y + n, x, y + n, x, h,
      ]);
      inside(x, y - n, w - x, y + n);
    case 'leftUpArrow':
      final double a2 = adj('adj2', 25000, most: 0.5), a1 = adj('adj1', 25000, most: 2 * a2), x = ss * adj('adj3', 25000);
      final double o = ss * a2, n = ss * a1 / 2, y = h - o, m = w - o;
      path().poly(<double>[
        0, y, x, h - 2 * o, x, y - n, m - n, y - n, m - n, x, w - 2 * o, x, m, 0, w, x, m + n, x, m + n, y + n, x, y + n, x, h, //
      ]);
      inside(x, y - n, m + n, y + n);
    case 'bentUpArrow':
      final double a1 = adj('adj1', 25000, most: 0.5), a2 = adj('adj2', 25000, most: 0.5), y = ss * adj('adj3', 25000, most: 0.5);
      final double o = ss * a2, n = ss * a1 / 2, m = w - o;
      path().poly(<double>[
        0, h - 2 * n, m - n, h - 2 * n, m - n, y, w - 2 * o, y, m, 0, w, y, m + n, y, m + n, h, 0, h, //
      ]);
      inside(0, h - 2 * n, m + n, h);
    case 'bentArrow':
      final double a2 = adj('adj2', 25000, most: 0.5), a1 = adj('adj1', 25000, most: 2 * a2);
      final double th = ss * a1, aw = ss * a2, d = aw - th / 2, head = ss * adj('adj3', 25000, most: 0.5);
      final double r = min(ss * adj('adj4', 43750), min(w - head, h - d)), inner = max(0, r - th);
      path()
        ..move(0, h)
        ..line(0, d + r)
        ..arc(r, r, 180, 90)
        ..line(w - head, d)
        ..line(w - head, 0)
        ..line(w, aw)
        ..line(w - head, 2 * aw)
        ..line(w - head, d + th)
        ..line(th + inner, d + th)
        ..arc(inner, inner, 270, -90)
        ..line(th, h)
        ..close();
    case 'uturnArrow':
      final double a2 = adj('adj2', 25000, most: 0.25), a1 = adj('adj1', 25000, most: 2 * a2);
      final double th = ss * a1, aw = ss * a2, d = aw - th / 2, y5 = h * adj('adj5', 75000, most: 1);
      final double y4 = max(0, y5 - ss * adj('adj3', 25000)), x9 = w - d;
      final double r = min(ss * adj('adj4', 43750), min(x9 / 2, y4)), inner = max(0, r - th);
      path()
        ..move(0, h)
        ..line(0, r)
        ..arc(r, r, 180, 90)
        ..line(x9 - r, 0)
        ..arc(r, r, 270, 90)
        ..line(x9, y4)
        ..line(w, y4)
        ..line(w - aw, y5)
        ..line(w - 2 * aw, y4)
        ..line(x9 - th, y4)
        ..line(x9 - th, th + inner)
        ..arc(inner, inner, 0, -90)
        ..line(th + inner, th)
        ..arc(inner, inner, 270, -90)
        ..line(th, h)
        ..close();
    case 'homePlate' || 'chevron':
      final double x = min(w, ss * adj('adj', 50000));
      path().poly(<double>[0, 0, w - x, 0, w, vc, w - x, h, 0, h, if (name == 'chevron') ...<double>[x, vc]]);
      name == 'chevron' && w > 2 * x ? inside(x, 0, w - x, h) : inside(0, 0, w - x / 2, h);
    case 'leftBracket' || 'rightBracket':
      final double y = min(vc, ss * adj('adj', 8333));
      double at(double x) => name == 'leftBracket' ? x : w - x;
      open((_ShapePath p) {
        if (name == 'leftBracket') {
          p..move(w, h)..arc(w, y, 90, 90)..line(0, y)..arc(w, y, 180, 90);
        } else {
          p..move(0, 0)..arc(w, y, 270, 90)..line(w, h - y)..arc(w, y, 0, 90);
        }
      });
      final double in_ = w * (1 - sqrt1_2);
      inside(min(at(in_), at(w)), y * (1 - sqrt1_2), max(at(in_), at(w)), h - y * (1 - sqrt1_2));
    case 'leftBrace' || 'rightBrace':
      final double m = h * adj('adj2', 50000, most: 1);
      final double y = min(ss * adj('adj1', 8333), min(m, h - m) / 2);
      open((_ShapePath p) {
        if (name == 'leftBrace') {
          p
            ..move(w, h)..arc(hc, y, 90, 90)..line(hc, m + y)..arc(hc, y, 0, -90)
            ..arc(hc, y, 90, -90)..line(hc, y)..arc(hc, y, 180, 90);
        } else {
          p
            ..move(0, 0)..arc(hc, y, 270, 90)..line(hc, m - y)..arc(hc, y, 180, -90)
            ..arc(hc, y, 270, -90)..line(hc, h - y)..arc(hc, y, 0, 90);
        }
      });
      name == 'leftBrace' ? inside(w * 0.65, 0, w, h) : inside(0, 0, w * 0.35, h);
    case 'bracketPair':
      final double r = ss * adj('adj', 16667, most: 0.5);
      path(stroke: false)
        ..move(0, r)..arc(r, r, 180, 90)..line(w - r, 0)..arc(r, r, 270, 90)
        ..line(w, h - r)..arc(r, r, 0, 90)..line(r, h)..arc(r, r, 90, 90)..close();
      path(fill: _PathFill.none)
        ..move(r, h)..arc(r, r, 90, 90)..line(0, r)..arc(r, r, 180, 90)
        ..move(w - r, 0)..arc(r, r, 270, 90)..line(w, h - r)..arc(r, r, 0, 90);
      final double in_ = r * (1 - sqrt1_2);
      inside(in_, in_, w - in_, h - in_);
    case 'bracePair':
      final double r = ss * adj('adj', 8333, most: 0.25);
      void left(_ShapePath p) => p
        ..arc(r, r, 90, 90)..line(r, vc + r)..arc(r, r, 0, -90)..arc(r, r, 90, -90)..line(r, r)..arc(r, r, 180, 90);
      void right(_ShapePath p) => p
        ..arc(r, r, 270, 90)..line(w - r, vc - r)..arc(r, r, 180, -90)..arc(r, r, 270, -90)..line(w - r, h - r)..arc(r, r, 0, 90);
      final _ShapePath area = path(stroke: false)..move(2 * r, h);
      left(area);
      area.line(w - 2 * r, 0);
      right(area);
      area.close();
      final _ShapePath lines = path(fill: _PathFill.none)..move(2 * r, h);
      left(lines);
      lines.move(w - 2 * r, 0);
      right(lines);
      inside(r * 1.29, r * 0.29, w - r * 1.29, h - r * 0.29);
    case 'mathPlus' || 'mathMinus' || 'mathMultiply' || 'mathEqual' || 'mathDivide':
      final double lx = w * 73490 / 200000, ly = h * 73490 / 200000;
      final double t = name == 'mathMinus' || name == 'mathDivide' || name == 'mathEqual' ? h : ss;
      final double d = t * adj('adj1', 23520, most: 0.7349) / 2;
      switch (name) {
        case 'mathPlus':
          path().poly(<double>[
            hc - lx, vc - d, hc - d, vc - d, hc - d, vc - ly, hc + d, vc - ly, hc + d, vc - d, hc + lx, vc - d, //
            hc + lx, vc + d, hc + d, vc + d, hc + d, vc + ly, hc - d, vc + ly, hc - d, vc + d, hc - lx, vc + d,
          ]);
        case 'mathMinus':
          path().rect(hc - lx, vc - d, hc + lx, vc + d);
        case 'mathEqual':
          final double gap = h * adj('adj2', 11760) / 2;
          path()
            ..rect(hc - lx, vc - gap - 2 * d, hc + lx, vc - gap)
            ..rect(hc - lx, vc + gap, hc + lx, vc + gap + 2 * d);
        case 'mathDivide':
          final double gap = h * adj('adj2', 5880) / 2, r = h * adj('adj3', 11760);
          path()
            ..ellipse(hc - r, vc - d - gap - 2 * r, hc + r, vc - d - gap)
            ..rect(hc - lx, vc - d, hc + lx, vc + d)
            ..ellipse(hc - r, vc + d + gap, hc + r, vc + d + gap + 2 * r);
        default:
          // two bars along the diagonals, 51965 / 100000 of them long
          final double l = sqrt(w * w + h * h), c = w / l, s = h / l, m = l * 51965 / 200000;
          final double along = d / s, up = d / c;
          final List<double> q = <double>[
            0, -up, m * c - d * s, -m * s - d * c, m * c + d * s, -m * s + d * c, along, 0, //
            m * c + d * s, m * s - d * c, m * c - d * s, m * s + d * c, 0, up,
            -m * c + d * s, m * s + d * c, -m * c - d * s, m * s - d * c, -along, 0,
            -m * c - d * s, -m * s + d * c, -m * c + d * s, -m * s - d * c,
          ];
          path().poly(<double>[for (int i = 0; i < q.length; i++) q[i] + (i.isEven ? hc : vc)]);
      }
      inside(hc - lx, vc - ly, hc + lx, vc + ly);
    case 'line' || 'straightConnector1':
      path(fill: _PathFill.none).poly(<double>[0, 0, w, h], closed: false);
    case 'lineInv':
      path(fill: _PathFill.none).poly(<double>[0, h, w, 0], closed: false);
    case 'bentConnector2':
      path(fill: _PathFill.none).poly(<double>[0, 0, w, 0, w, h], closed: false);
    case 'bentConnector3' || 'bentConnector4' || 'bentConnector5':
      final double x = w * adj('adj1', 50000, least: double.negativeInfinity);
      final double y = name == 'bentConnector3' ? h : h * adj('adj2', 50000, least: double.negativeInfinity);
      final double x2 = name == 'bentConnector5' ? w * adj('adj3', 50000, least: double.negativeInfinity) : w;
      path(fill: _PathFill.none).poly(<double>[
        0, 0, x, 0, x, y, x2, y, if (name != 'bentConnector3') ...<double>[x2, h], if (name == 'bentConnector5') ...<double>[w, h], //
      ], closed: false);
    case 'curvedConnector2':
      path(fill: _PathFill.none)..move(0, 0)..curve(hc, 0, w, vc, w, h);
    case 'curvedConnector3':
      final double x = w * adj('adj1', 50000, least: double.negativeInfinity);
      path(fill: _PathFill.none)
        ..move(0, 0)..curve(x / 2, 0, x, h / 4, x, vc)..curve(x, h * 3 / 4, (w + x) / 2, h, w, h);
    case 'curvedConnector4' || 'curvedConnector5':
      final double x = w * adj('adj1', 50000, least: double.negativeInfinity);
      final double y = h * adj('adj2', 50000, least: double.negativeInfinity);
      final double x2 = name == 'curvedConnector5' ? w * adj('adj3', 50000, least: double.negativeInfinity) : w;
      final double m = (x + x2) / 2;
      final _ShapePath p = path(fill: _PathFill.none)
        ..move(0, 0)
        ..curve(x / 2, 0, x, y / 4, x, y / 2)
        ..curve(x, y * 3 / 4, (x + m) / 2, y, m, y);
      if (name == 'curvedConnector4') {
        p.curve((m + w) / 2, y, w, (y + h) / 2, w, h);
      } else {
        p
          ..curve((m + x2) / 2, y, x2, (3 * y + h) / 4, x2, (y + h) / 2)
          ..curve(x2, (y + 3 * h) / 4, (x2 + w) / 2, h, w, h);
      }
    case 'flowChartTerminator':
      final double x = w * 3475 / 21600;
      path()..move(x, 0)..line(w - x, 0)..arc(x, vc, 270, 180)..line(x, h)..arc(x, vc, 90, 180)..close();
      inside(w * 1018 / 21600, h * 3163 / 21600, w * 20582 / 21600, h * 18437 / 21600);
    case 'flowChartDocument':
      path()
        ..poly(<double>[0, 0, w, 0, w, h * 17322 / 21600], closed: false)
        ..curve(hc, h * 17322 / 21600, hc, h * 23922 / 21600, 0, h * 20172 / 21600)
        ..close();
      inside(0, 0, w, h * 17322 / 21600);
    case 'flowChartMultidocument':
      for (int i = 2; i >= 0; i--) {
        final double x = w * i * 1482 / 21600, y = h * (2 - i) * 1852 / 21600, r = x + w * 18595 / 21600;
        final double a = y + h * 14392 / 21600;
        path()
          ..poly(<double>[x, y, r, y, r, a], closed: false)
          ..curve((x + r) / 2, a, (x + r) / 2, a + h * 5698 / 21600, x, a + h * 2370 / 21600)
          ..close();
      }
      inside(0, h * 3675 / 21600, w * 18595 / 21600, h * 18022 / 21600);
    case 'flowChartDelay':
      path()..move(0, 0)..line(hc, 0)..arc(hc, vc, 270, 180)..line(0, h)..close();
      inside(0, h * (1 - sqrt1_2) / 2, hc + hc * sqrt1_2, h - h * (1 - sqrt1_2) / 2);
    case 'flowChartDisplay':
      path()..move(0, vc)..line(w / 6, 0)..line(w * 5 / 6, 0)..arc(w / 6, vc, 270, 180)..line(w / 6, h)..close();
      inside(w / 6, 0, w * 5 / 6, h);
    case 'flowChartPredefinedProcess':
      path().rect(0, 0, w, h);
      innerLines(<List<double>>[<double>[w / 8, 0, w / 8, h], <double>[w * 7 / 8, 0, w * 7 / 8, h]]);
      inside(w / 8, 0, w * 7 / 8, h);
    case 'flowChartInternalStorage':
      path().rect(0, 0, w, h);
      innerLines(<List<double>>[<double>[w / 8, 0, w / 8, h], <double>[0, h / 8, w, h / 8]]);
      inside(w / 8, h / 8, w, h);
    case 'flowChartManualInput':
      grid(5, const <double>[0, 1, 5, 0, 5, 5, 0, 5]);
      inside(0, h / 5, w, h);
    case 'flowChartManualOperation':
      grid(5, const <double>[0, 0, 5, 0, 4, 5, 1, 5]);
      inside(w / 5, 0, w * 4 / 5, h);
    case 'flowChartMerge':
      grid(2, const <double>[0, 0, 2, 0, 1, 2]);
      inside(w / 4, 0, w * 3 / 4, vc);
    case 'flowChartOfflineStorage':
      grid(2, const <double>[0, 0, 2, 0, 1, 2]);
      innerLines(<List<double>>[<double>[w * 2 / 5, h * 4 / 5, w * 3 / 5, h * 4 / 5]]);
      inside(w / 4, 0, w * 3 / 4, vc);
    case 'flowChartPreparation':
      grid(10, const <double>[0, 5, 2, 0, 8, 0, 10, 5, 8, 10, 2, 10]);
      inside(w / 5, 0, w * 4 / 5, h);
    case 'flowChartOffpageConnector':
      grid(10, const <double>[0, 0, 10, 0, 10, 8, 5, 10, 0, 8]);
      inside(0, 0, w, h * 4 / 5);
    case 'flowChartPunchedCard':
      grid(5, const <double>[0, 1, 1, 0, 5, 0, 5, 5, 0, 5]);
      inside(0, h / 5, w, h);
    case 'flowChartCollate':
      grid(2, const <double>[0, 0, 2, 0, 1, 1, 2, 2, 0, 2, 1, 1]);
      inside(w / 4, h / 4, w * 3 / 4, h * 3 / 4);
    case 'flowChartOr' || 'flowChartSummingJunction':
      path().ellipse(0, 0, w, h);
      final double x = hc * (1 - sqrt1_2), y = vc * (1 - sqrt1_2);
      innerLines(name == 'flowChartOr'
          ? <List<double>>[<double>[hc, 0, hc, h], <double>[0, vc, w, vc]]
          : <List<double>>[<double>[x, y, w - x, h - y], <double>[w - x, y, x, h - y]]);
      ellipseText();
    case 'flowChartOnlineStorage':
      path()
        ..move(w / 6, 0)..line(w, 0)..arc(w / 6, vc, 270, -180)..line(w / 6, h)..arc(w / 6, vc, 90, 180)..close();
      inside(w / 6, 0, w * 5 / 6, h);
    case 'flowChartMagneticTape':
      final double a = atan2(h, w) * 180 / pi;
      path()
        ..move(hc, h)..arc(hc, vc, 90, 270)..arc(hc, vc, 0, a)
        ..line(w, vc + vc * sqrt1_2)..line(w, h)..close();
      ellipseText();
    case 'flowChartPunchedTape':
      path()
        ..move(0, h / 10)..arc(w / 4, h / 10, 180, -180)..arc(w / 4, h / 10, 180, 180)
        ..line(w, h * 9 / 10)..arc(w / 4, h / 10, 0, -180)..arc(w / 4, h / 10, 0, 180)..close();
      inside(0, h / 5, w, h * 4 / 5);
    default:
      path().rect(0, 0, w, h);
  }
  return _ShapeGeometry(paths, text);
}

// The outline that [element] (`a:custGeom`) describes, in the size [w] x [h].
_ShapeGeometry _customGeometry(XmlElement element, double w, double h) {
  // the formulas count in EMU
  final double width = w * _emuPerTwip, height = h * _emuPerTwip;
  final double ss = min(width, height);
  final Map<String, double> values = <String, double>{
    'l': 0, 't': 0, 'r': width, 'b': height, 'w': width, 'h': height, 'hc': width / 2, 'vc': height / 2, //
    'ss': ss, 'ls': max(width, height),
    for (final int n in const <int>[2, 3, 4, 5, 6, 8, 10, 12, 16, 32]) ...<String, double>{
      'wd$n': width / n, 'hd$n': height / n, 'ssd$n': ss / n, //
    },
    'cd2': 10800000, 'cd4': 5400000, 'cd8': 2700000, '3cd4': 16200000, '3cd8': 8100000, '5cd8': 13500000, '7cd8': 18900000,
  };
  double value(String? name) => name == null ? 0 : values[name] ?? double.tryParse(name) ?? 0;
  for (final String list in const <String>['avLst', 'gdLst']) {
    for (final XmlElement guide in _childNs(element, _woNsA, list)?.childElements ?? const <XmlElement>[]) {
      final List<String> f = (guide.getAttribute('fmla') ?? '').trim().split(RegExp(r'\s+'));
      double v(int i) => value(i < f.length ? f[i] : null);
      double angle(double a) => a / 60000 * pi / 180;
      final double result = switch (f.first) {
        '*/' => v(3) == 0 ? 0 : v(1) * v(2) / v(3),
        '+-' => v(1) + v(2) - v(3),
        '+/' => v(3) == 0 ? 0 : (v(1) + v(2)) / v(3),
        '?:' => v(1) > 0 ? v(2) : v(3),
        'abs' => v(1).abs(),
        'at2' => atan2(v(2), v(1)) * 180 / pi * 60000,
        'cat2' => v(1) * cos(atan2(v(3), v(2))),
        'cos' => v(1) * cos(angle(v(2))),
        'max' => max(v(1), v(2)),
        'min' => min(v(1), v(2)),
        'mod' => sqrt(v(1) * v(1) + v(2) * v(2) + v(3) * v(3)),
        'pin' => v(2) < v(1) ? v(1) : (v(2) > v(3) ? v(3) : v(2)),
        'sat2' => v(1) * sin(atan2(v(3), v(2))),
        'sin' => v(1) * sin(angle(v(2))),
        'sqrt' => sqrt(max(0, v(1))),
        'tan' => v(1) * tan(angle(v(2))),
        'val' => v(1),
        _ => 0,
      };
      values[guide.getAttribute('name') ?? ''] = result.isFinite ? result : 0;
    }
  }
  final List<_ShapePath> paths = <_ShapePath>[];
  for (final XmlElement e in _childNs(element, _woNsA, 'pathLst')?.childElements ?? const <XmlElement>[]) {
    final double pw = double.tryParse(e.getAttribute('w') ?? '') ?? 0, ph = double.tryParse(e.getAttribute('h') ?? '') ?? 0;
    // (its own units if it has any, else EMU)
    final double sx = pw > 0 ? w / pw : 1 / _emuPerTwip, sy = ph > 0 ? h / ph : 1 / _emuPerTwip;
    final _ShapePath p = _ShapePath(
      fill: switch (e.getAttribute('fill')) {
        'none' => _PathFill.none,
        'lighten' => _PathFill.lightest,
        'lightenLess' => _PathFill.lighter,
        'darken' => _PathFill.darkest,
        'darkenLess' => _PathFill.darker,
        _ => _PathFill.normal,
      },
      stroke: !const <String>{'0', 'false'}.contains(e.getAttribute('stroke')),
    );
    for (final XmlElement c in e.childElements) {
      final List<double> v = <double>[
        for (final XmlElement point in c.childElements)
          if (point.name.local == 'pt') ...<double>[value(point.getAttribute('x')) * sx, value(point.getAttribute('y')) * sy],
      ];
      switch (c.name.local) {
        case 'moveTo' when v.length >= 2:
          p.move(v[0], v[1]);
        case 'lnTo' when v.length >= 2 && p.commands.isNotEmpty:
          p.line(v[0], v[1]);
        case 'cubicBezTo' when v.length >= 6 && p.commands.isNotEmpty:
          p.curve(v[0], v[1], v[2], v[3], v[4], v[5]);
        case 'quadBezTo' when v.length >= 4 && p.commands.isNotEmpty:
          p.quad(v[0], v[1], v[2], v[3]);
        case 'arcTo' when p.commands.isNotEmpty:
          p.arc(value(c.getAttribute('wR')) * sx, value(c.getAttribute('hR')) * sy, value(c.getAttribute('stAng')) / 60000,
              value(c.getAttribute('swAng')) / 60000);
        case 'close' when p.commands.isNotEmpty:
          p.close();
      }
    }
    if (p.commands.isNotEmpty) paths.add(p);
  }
  final XmlElement? rect = _childNs(element, _woNsA, 'rect');
  double side(String name, double whole) =>
      rect?.getAttribute(name) == null ? whole : value(rect!.getAttribute(name)) / _emuPerTwip;
  return _ShapeGeometry(paths, (left: side('l', 0), top: side('t', 0), right: side('r', w), bottom: side('b', h)));
}
