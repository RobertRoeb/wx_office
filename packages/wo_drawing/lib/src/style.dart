part of '../wo_drawing.dart';

/// What the inside or the outline of a shape is painted with.
sealed class WoDrawingPaint {
  const WoDrawingPaint();
}

/// Nothing is painted.
final class WoNoPaint extends WoDrawingPaint {
  const WoNoPaint();
}

/// A single colour.
final class WoColourPaint extends WoDrawingPaint {
  /// Creates the paint.
  const WoColourPaint(this.colour);

  final WoColour colour;

  @override
  bool operator ==(Object other) => other is WoColourPaint && other.colour == colour;

  @override
  int get hashCode => colour.hashCode;
}

/// Something this package keeps but cannot describe: a pattern, or an unknown value.
final class WoOtherPaint extends WoDrawingPaint {
  /// Creates the paint; [value] is that of the attribute.
  const WoOtherPaint(this.value);

  final String value;
}

/// A linear or radial gradient.
final class WoGradientPaint extends WoDrawingPaint {
  const WoGradientPaint._(this.element,
      {required this.isRadial,
      required this.start,
      required this.end,
      required this.radius,
      required this.ofBounds,
      required this.matrix,
      required this.spread,
      required this.stops});

  /// The element of the gradient.
  final WoDrawingElement element;

  final bool isRadial;

  /// Where a linear gradient begins, or the point where a radial one does (the focus).
  final WoDrawingPoint start;

  /// Where a linear gradient ends, or the centre of the circle where a radial one does.
  final WoDrawingPoint end;

  /// The radius of the circle of a radial gradient, otherwise 0.
  final double radius;

  /// Whether the points and the radius are parts of the bounds of the shape, from 0 to 1,
  /// and not in its coordinates.
  final bool ofBounds;

  /// The transformation of the gradient (`gradientTransform`), before that of the bounds.
  final WoDrawingMatrix matrix;

  /// How it goes on beyond the end: `pad`, `reflect` or `repeat`.
  final String spread;

  /// The direction of a linear gradient in whole degrees from 0 to 359, clockwise: 0 is from left to
  /// right. Null for a radial one.
  double? get angle {
    if (isRadial) return null;
    final WoDrawingPoint from = matrix.apply(start.x, start.y), to = matrix.apply(end.x, end.y);
    return (math.atan2(to.y - from.y, to.x - from.x) * 180 / math.pi).roundToDouble() % 360;
  }

  /// The colours, with their opacity, and their positions from 0 to 1 in ascending order.
  final List<(WoColour, double)> stops;
}

/// The ends of a line.
enum WoDrawingCap { butt, round, square }

/// The corners of a line.
enum WoDrawingJoin { miter, round, bevel }

/// How an element is painted: from its attributes, `style`, simple style sheets and
/// what it inherits. Lengths are in the coordinates of the element.
final class WoDrawingStyle {
  const WoDrawingStyle._({
    required this.colour,
    required this.fill,
    required this.fillOpacity,
    required this.evenOdd,
    required this.stroke,
    required this.strokeOpacity,
    required this.strokeWidth,
    required this.cap,
    required this.join,
    required this.miterLimit,
    required this.dashes,
    required this.dashOffset,
    required this.opacity,
    required this.isVisible,
    required this.isDisplayed,
    required this.fontFamily,
    required this.fontSize,
    required this.isBold,
    required this.isItalic,
    required this.textAnchor,
  });

  static const WoDrawingStyle _initial = WoDrawingStyle._(
    colour: WoColour.black,
    fill: WoColourPaint(WoColour.black),
    fillOpacity: 1,
    evenOdd: false,
    stroke: WoNoPaint(),
    strokeOpacity: 1,
    strokeWidth: 1,
    cap: WoDrawingCap.butt,
    join: WoDrawingJoin.miter,
    miterLimit: 4,
    dashes: <double>[],
    dashOffset: 0,
    opacity: 1,
    isVisible: true,
    isDisplayed: true,
    fontFamily: '',
    fontSize: 16,
    isBold: false,
    isItalic: false,
    textAnchor: 'start',
  );

  /// The property `color`, which `currentColor` means.
  final WoColour colour;

  final WoDrawingPaint fill;
  final double fillOpacity;

  /// Whether what is inside goes by `evenodd`, otherwise by `nonzero`.
  final bool evenOdd;

  final WoDrawingPaint stroke;
  final double strokeOpacity;
  final double strokeWidth;
  final WoDrawingCap cap;
  final WoDrawingJoin join;
  final double miterLimit;

  /// The lengths of dashes and gaps in turn, an even number; empty for a solid line.
  final List<double> dashes;
  final double dashOffset;

  /// The opacity of the whole element, of a group as if it were one picture. It is not
  /// inherited.
  final double opacity;

  /// False if `visibility` hides it; children can be visible again.
  final bool isVisible;

  /// False if `display` is `none`: then its children are not shown either.
  final bool isDisplayed;

  /// The family as it is written, maybe several with commas; empty if there is none.
  final String fontFamily;
  final double fontSize;
  final bool isBold;
  final bool isItalic;

  /// `start`, `middle` or `end`: where the position of a text is.
  final String textAnchor;

  /// Whether the inside or the outline is painted at all.
  bool get isFilled => fill is! WoNoPaint;
  bool get isStroked => stroke is! WoNoPaint && strokeWidth > 0;
}

/// Reads a colour of CSS: `#3d7dca`, `rgb(…)`, `rgba(…)`, `hsl(…)`, a name; null if
/// [text] is none.
WoColour? woParseCssColour(String text) {
  final String s = text.trim().toLowerCase();
  if (s == 'transparent') return const WoColour(0, 0, 0, alpha: 0);
  final int? named = _colourNames[s];
  if (named != null) return WoColour(named >> 16, named >> 8 & 255, named & 255);
  if (RegExp(r'^#[0-9a-f]+$').hasMatch(s)) {
    final String hex = s.length <= 5 ? <String>[for (int i = 1; i < s.length; i++) s[i] * 2].join() : s.substring(1);
    if (hex.length != 6 && hex.length != 8) return null;
    int at(int i) => int.parse(hex.substring(i, i + 2), radix: 16);
    return WoColour(at(0), at(2), at(4), alpha: hex.length == 8 ? at(6) : 255);
  }
  final RegExpMatch? m = RegExp(r'^(rgb|hsl)a?\(([^)]*)\)$').firstMatch(s);
  if (m == null) return null;
  final List<String> parts = m[2]!.split(RegExp(r'[\s,/]+')).where((String p) => p.isNotEmpty).toList();
  if (parts.length != 3 && parts.length != 4) return null;
  double? value(int i, double whole) => _length(parts[i].replaceFirst('deg', ''), whole: whole);
  int byte(double v) => v.round().clamp(0, 255);
  final double? a = value(0, 255), b = value(1, 255), c = value(2, 255);
  final double? alpha = parts.length == 4 ? value(3, 1) : 1;
  if (a == null || b == null || c == null || alpha == null) return null;
  if (m[1] == 'rgb') return WoColour(byte(a), byte(b), byte(c), alpha: byte(alpha * 255));
  double channel(int n) {
    final double k = (n + a / 30) % 12;
    final double s = (b / 255).clamp(0.0, 1.0), l = (c / 255).clamp(0.0, 1.0);
    return l - s * math.min(l, 1 - l) * math.max(-1, math.min(math.min(k - 3, 9 - k), 1));
  }

  return WoColour(byte(channel(0) * 255), byte(channel(8) * 255), byte(channel(4) * 255), alpha: byte(alpha * 255));
}

/// The colour as `#rrggbb`. Its opacity is left out: it belongs into an attribute of its
/// own, since not every program reads it in a colour.
String woCssColour(WoColour colour) =>
    '#${<int>[colour.red, colour.green, colour.blue].map((int v) => v.toRadixString(16).padLeft(2, '0')).join()}';

const Set<String> _inherited = <String>{
  'color', 'fill', 'fill-opacity', 'fill-rule', 'stroke', 'stroke-opacity', 'stroke-width', 'stroke-linecap',
  'stroke-linejoin', 'stroke-miterlimit', 'stroke-dasharray', 'stroke-dashoffset', 'visibility', 'font-family',
  'font-size', 'font-weight', 'font-style', 'text-anchor', 'clip-rule', 'letter-spacing', 'word-spacing', //
};

Map<String, String> _declarations(String text) => <String, String>{
      for (final RegExpMatch m
          in RegExp(r'([\w-]+)\s*:\s*((?:[^;("' "'" r']|\([^)]*\)|"[^"]*"|' "'[^']*'" r')*)').allMatches(text))
        m[1]!.toLowerCase(): m[2]!.replaceFirst(RegExp(r'\s*!\s*important\s*$'), '').trim(),
    };

// The rules of a style sheet for elements, classes and ids alone; others are
// left out.
List<_CssRule> _cssRules(String css) {
  final List<_CssRule> result = <_CssRule>[];
  final String text = css.replaceAll(RegExp(r'/\*[\s\S]*?\*/|<!--|-->|@[^{};]*;|@[^{}]*\{(?:[^{}]*\{[^{}]*\})*[^{}]*\}'), ' ');
  for (final RegExpMatch m in RegExp(r'([^{}]+)\{([^{}]*)\}').allMatches(text)) {
    for (final String selector in m[1]!.split(',')) {
      final RegExpMatch? s = RegExp(r'^(\*|[A-Za-z][\w-]*)?((?:[.#][\w-]+)*)$').firstMatch(selector.trim());
      if (s == null || s[0]!.isEmpty) continue;
      result.add(_CssRule(s[1] == '*' ? null : s[1],
          RegExp(r'[.#][\w-]+').allMatches(s[2]!).map((RegExpMatch p) => p[0]!).toList(), _declarations(m[2]!)));
    }
  }
  return result;
}

class _CssRule {
  _CssRule(this.element, this.parts, this.declarations);

  final String? element;
  // ".class" and "#id"
  final List<String> parts;
  final Map<String, String> declarations;

  int get weight =>
      (element == null ? 0 : 1) + parts.fold(0, (int sum, String p) => sum + (p.startsWith('#') ? 10000 : 100));

  bool matches(WoDrawingElement e) {
    if (element != null && element != e.name) return false;
    if (parts.isEmpty) return true;
    final List<String> classes = (e.attributes['class'] ?? '').split(RegExp(r'\s+'));
    return parts
        .every((String p) => p.startsWith('#') ? e.id == p.substring(1) : classes.contains(p.substring(1)));
  }
}

const Map<String, int> _colourNames = <String, int>{
  'aliceblue': 0xf0f8ff, 'antiquewhite': 0xfaebd7, 'aqua': 0x00ffff, 'aquamarine': 0x7fffd4, 'azure': 0xf0ffff,
  'beige': 0xf5f5dc, 'bisque': 0xffe4c4, 'black': 0x000000, 'blanchedalmond': 0xffebcd, 'blue': 0x0000ff,
  'blueviolet': 0x8a2be2, 'brown': 0xa52a2a, 'burlywood': 0xdeb887, 'cadetblue': 0x5f9ea0, 'chartreuse': 0x7fff00,
  'chocolate': 0xd2691e, 'coral': 0xff7f50, 'cornflowerblue': 0x6495ed, 'cornsilk': 0xfff8dc, 'crimson': 0xdc143c,
  'cyan': 0x00ffff, 'darkblue': 0x00008b, 'darkcyan': 0x008b8b, 'darkgoldenrod': 0xb8860b, 'darkgray': 0xa9a9a9,
  'darkgreen': 0x006400, 'darkgrey': 0xa9a9a9, 'darkkhaki': 0xbdb76b, 'darkmagenta': 0x8b008b, 'darkolivegreen': 0x556b2f,
  'darkorange': 0xff8c00, 'darkorchid': 0x9932cc, 'darkred': 0x8b0000, 'darksalmon': 0xe9967a, 'darkseagreen': 0x8fbc8f,
  'darkslateblue': 0x483d8b, 'darkslategray': 0x2f4f4f, 'darkslategrey': 0x2f4f4f, 'darkturquoise': 0x00ced1, 'darkviolet': 0x9400d3,
  'deeppink': 0xff1493, 'deepskyblue': 0x00bfff, 'dimgray': 0x696969, 'dimgrey': 0x696969, 'dodgerblue': 0x1e90ff,
  'firebrick': 0xb22222, 'floralwhite': 0xfffaf0, 'forestgreen': 0x228b22, 'fuchsia': 0xff00ff, 'gainsboro': 0xdcdcdc,
  'ghostwhite': 0xf8f8ff, 'gold': 0xffd700, 'goldenrod': 0xdaa520, 'gray': 0x808080, 'green': 0x008000,
  'greenyellow': 0xadff2f, 'grey': 0x808080, 'honeydew': 0xf0fff0, 'hotpink': 0xff69b4, 'indianred': 0xcd5c5c,
  'indigo': 0x4b0082, 'ivory': 0xfffff0, 'khaki': 0xf0e68c, 'lavender': 0xe6e6fa, 'lavenderblush': 0xfff0f5,
  'lawngreen': 0x7cfc00, 'lemonchiffon': 0xfffacd, 'lightblue': 0xadd8e6, 'lightcoral': 0xf08080, 'lightcyan': 0xe0ffff,
  'lightgoldenrodyellow': 0xfafad2, 'lightgray': 0xd3d3d3, 'lightgreen': 0x90ee90, 'lightgrey': 0xd3d3d3, 'lightpink': 0xffb6c1,
  'lightsalmon': 0xffa07a, 'lightseagreen': 0x20b2aa, 'lightskyblue': 0x87cefa, 'lightslategray': 0x778899, 'lightslategrey': 0x778899,
  'lightsteelblue': 0xb0c4de, 'lightyellow': 0xffffe0, 'lime': 0x00ff00, 'limegreen': 0x32cd32, 'linen': 0xfaf0e6,
  'magenta': 0xff00ff, 'maroon': 0x800000, 'mediumaquamarine': 0x66cdaa, 'mediumblue': 0x0000cd, 'mediumorchid': 0xba55d3,
  'mediumpurple': 0x9370db, 'mediumseagreen': 0x3cb371, 'mediumslateblue': 0x7b68ee, 'mediumspringgreen': 0x00fa9a, 'mediumturquoise': 0x48d1cc,
  'mediumvioletred': 0xc71585, 'midnightblue': 0x191970, 'mintcream': 0xf5fffa, 'mistyrose': 0xffe4e1, 'moccasin': 0xffe4b5,
  'navajowhite': 0xffdead, 'navy': 0x000080, 'oldlace': 0xfdf5e6, 'olive': 0x808000, 'olivedrab': 0x6b8e23,
  'orange': 0xffa500, 'orangered': 0xff4500, 'orchid': 0xda70d6, 'palegoldenrod': 0xeee8aa, 'palegreen': 0x98fb98,
  'paleturquoise': 0xafeeee, 'palevioletred': 0xdb7093, 'papayawhip': 0xffefd5, 'peachpuff': 0xffdab9, 'peru': 0xcd853f,
  'pink': 0xffc0cb, 'plum': 0xdda0dd, 'powderblue': 0xb0e0e6, 'purple': 0x800080, 'rebeccapurple': 0x663399,
  'red': 0xff0000, 'rosybrown': 0xbc8f8f, 'royalblue': 0x4169e1, 'saddlebrown': 0x8b4513, 'salmon': 0xfa8072,
  'sandybrown': 0xf4a460, 'seagreen': 0x2e8b57, 'seashell': 0xfff5ee, 'sienna': 0xa0522d, 'silver': 0xc0c0c0,
  'skyblue': 0x87ceeb, 'slateblue': 0x6a5acd, 'slategray': 0x708090, 'slategrey': 0x708090, 'snow': 0xfffafa,
  'springgreen': 0x00ff7f, 'steelblue': 0x4682b4, 'tan': 0xd2b48c, 'teal': 0x008080, 'thistle': 0xd8bfd8,
  'tomato': 0xff6347, 'turquoise': 0x40e0d0, 'violet': 0xee82ee, 'wheat': 0xf5deb3, 'white': 0xffffff,
  'whitesmoke': 0xf5f5f5, 'yellow': 0xffff00, 'yellowgreen': 0x9acd32, //
};
