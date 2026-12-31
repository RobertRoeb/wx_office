// SVG drawings in documents: reading them, and the form of them that every
// port of wxDart draws alike.

part of '../../wo_docx.dart';

const String _nsSvg = 'http://www.w3.org/2000/svg';
const String _nsSvgBlip = 'http://schemas.microsoft.com/office/drawing/2016/SVG/main';

/// The contents of an SVG file, ready to be drawn.
///
/// ```dart
/// final WoSvgImage? svg = WoSvgImage.read(bytes);
/// if (svg != null && svg.isPortable) draw(svg.markup(400, 300), 400, 300);
/// ```
///
/// The ports of wxDart draw SVG with different programs (the browser, flutter_svg,
/// LunaSVG). What they have in common is less than SVG: [isPortable] tells
/// whether a drawing keeps to that. Simple style sheets, which Word writes and
/// flutter_svg does not know, are turned into attributes. Scripts and references
/// to other files are left out.
final class WoSvgImage {
  WoSvgImage._(this._root, this.file, this.width, this.height, {required this.isPortable});

  /// Reads an SVG file; null if [bytes] are none, are damaged or do not tell the size
  /// of the drawing.
  static WoSvgImage? read(Uint8List bytes) {
    if (bytes.length > _maxBytes) return null;
    try {
      final String text = _decodeText(bytes);
      final String declared = _SvgReader._declare(text);
      return _SvgReader().read(declared, identical(text, declared) ? bytes : utf8.encode(declared));
    } on XmlException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static const int _maxBytes = 20000000;

  final XmlElement _root;

  /// The file as it can be put into a document: as it was read, except that
  /// namespaces that were not declared are.
  final Uint8List file;

  /// The width of the drawing in CSS pixels (96 per inch).
  final double width;

  /// The height of the drawing in CSS pixels.
  final double height;

  /// Whether all ports draw it alike: no text (each finds fonts in its own way), filters,
  /// markers, masks, patterns, animation or anything unknown.
  final bool isPortable;

  /// The drawing as SVG text that fills [width] x [height] pixels, stretched if it
  /// has other proportions, as Word shows it.
  String markup(int width, int height) {
    final XmlElement root = _root.copy();
    _set(root, 'width', '$width');
    _set(root, 'height', '$height');
    _set(root, 'preserveAspectRatio', 'none');
    return root.toXmlString();
  }

  static void _set(XmlElement e, String name, String value) {
    e.attributes.removeWhere((XmlAttribute a) => a.name.qualified == name);
    e.attributes.add(XmlAttribute(XmlName.qualified(name), value));
  }

  static String _decodeText(Uint8List bytes) {
    if (bytes.length > 2 && (bytes[0] == 0xFF && bytes[1] == 0xFE || bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      final Endian endian = bytes[0] == 0xFF ? Endian.little : Endian.big;
      final ByteData data = ByteData.sublistView(bytes);
      return String.fromCharCodes(<int>[for (int i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian)]);
    }
    final String text = utf8.decode(bytes, allowMalformed: true);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }
}

class _SvgReader {
  bool _portable = true;

  static const Set<String> _shapes = <String>{
    'svg', 'g', 'a', 'defs', 'symbol', 'use', 'clipPath', 'linearGradient', 'radialGradient', 'stop', 'image',
    'path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon', //
  };
  // elements that draw nothing
  static const Set<String> _silent = <String>{'title', 'desc', 'metadata', 'script', 'view'};

  // properties that not all ports know, with the value that changes nothing
  static const Map<String, String> _special = <String, String>{
    'filter': 'none', 'mask': 'none', 'marker': 'none', 'marker-start': 'none', 'marker-mid': 'none', 'marker-end': 'none',
    'mix-blend-mode': 'normal', 'visibility': 'visible', 'paint-order': 'normal', 'vector-effect': 'none', //
  };

  // [text] with the namespaces declared that browsers and Word insist on, and
  // programs like to forget.
  static String _declare(String text) {
    final RegExpMatch? root = RegExp(r'<svg(?=[\s/>])[^>]*').firstMatch(text);
    if (root == null) return text;
    final String missing = <String>[
      if (!RegExp(r'\sxmlns\s*=').hasMatch(root[0]!)) ' xmlns="$_nsSvg"',
      if (text.contains('xlink:') && !text.contains('xmlns:xlink')) ' xmlns:xlink="http://www.w3.org/1999/xlink"',
    ].join();
    // (the declaration at the start may name another encoding than UTF-8)
    return missing.isEmpty
        ? text
        : text.replaceRange(root.start + 4, root.start + 4, missing).replaceFirst(RegExp(r'^\s*<\?xml[^>]*\?>\s*'), '');
  }

  WoSvgImage? read(String text, Uint8List file) {
    final XmlElement root = XmlDocument.parse(_expandEntities(text)).rootElement;
    if (root.name.local != 'svg' || !_isSvg(root)) return null;
    if (root.name.prefix != null) _portable = false;

    final List<double>? box = _numbers(root.getAttribute('viewBox'));
    final bool hasBox = box != null && box.length == 4 && box[2] > 0 && box[3] > 0;
    double? width = _length(root.getAttribute('width'));
    double? height = _length(root.getAttribute('height'));
    if (hasBox) {
      // one of them alone gives the other
      width ??= height == null ? box[2] : height * box[2] / box[3];
      height ??= width * box[3] / box[2];
    }
    if (width == null || height == null) return null;
    if (!hasBox) WoSvgImage._set(root, 'viewBox', '0 0 $width $height');

    final List<_CssRule>? rules = _rules(root);
    if (rules == null) _portable = false;
    _clean(root, rules ?? const <_CssRule>[], isRoot: true);
    return WoSvgImage._(root, file, width, height, isPortable: _portable);
  }

  // Entities declared in the file, as Illustrator does for namespaces.
  static String _expandEntities(String text) {
    if (!text.contains('<!ENTITY')) return text;
    String result = text;
    for (final RegExpMatch m in RegExp(r'''<!ENTITY\s+([\w.-]+)\s+(?:"([^"<&]*)"|'([^'<&]*)')\s*>''').allMatches(text)) {
      result = result.replaceAll('&${m[1]};', m[2] ?? m[3]!);
    }
    return result;
  }

  static bool _isSvg(XmlElement e) => e.name.namespaceUri == null || e.name.namespaceUri == _nsSvg;

  static List<double>? _numbers(String? text) {
    if (text == null) return null;
    final List<double?> values = <double?>[
      for (final String s in text.trim().split(RegExp(r'[\s,]+'))) double.tryParse(s),
    ];
    return values.contains(null) ? null : values.cast<double>();
  }

  // A length in pixels, null if it is relative or none.
  static double? _length(String? text) {
    final RegExpMatch? m = RegExp(r'^\s*([+-]?[\d.]+(?:[eE][+-]?\d+)?)\s*(px|pt|pc|in|cm|mm|)\s*$').firstMatch(text ?? '');
    final double? value = m == null ? null : double.tryParse(m[1]!);
    if (value == null || value <= 0) return null;
    return value *
        switch (m![2]!) {
          'pt' => 96 / 72,
          'pc' => 16,
          'in' => 96,
          'cm' => 96 / 2.54,
          'mm' => 96 / 25.4,
          _ => 1,
        };
  }

  // The rules of the style sheets, null if there are others than for elements,
  // classes and ids alone.
  static List<_CssRule>? _rules(XmlElement root) {
    final List<_CssRule> result = <_CssRule>[];
    for (final XmlElement style in root.descendantElements) {
      if (style.name.local != 'style' || !_isSvg(style)) continue;
      final String css = style.innerText.replaceAll(RegExp(r'/\*[\s\S]*?\*/|<!--|-->'), ' ');
      if (css.contains('@') || css.contains('!')) return null;
      final RegExp rule = RegExp(r'([^{}]+)\{([^{}]*)\}');
      if (css.replaceAll(rule, '').trim().isNotEmpty) return null;
      for (final RegExpMatch m in rule.allMatches(css)) {
        for (final String selector in m[1]!.split(',')) {
          final RegExpMatch? s = RegExp(r'^(\*|[A-Za-z][\w-]*)?((?:[.#][\w-]+)*)$').firstMatch(selector.trim());
          if (s == null || s[0]!.isEmpty) return null;
          result.add(_CssRule(s[1] == '*' ? null : s[1], RegExp(r'[.#][\w-]+').allMatches(s[2]!).map((RegExpMatch p) => p[0]!).toList(),
              _declarations(m[2]!)));
        }
      }
    }
    // (rules of the same weight stay in their order)
    final List<int> order = List<int>.generate(result.length, (int i) => i)
      ..sort((int a, int b) =>
          result[a].weight != result[b].weight ? result[a].weight.compareTo(result[b].weight) : a.compareTo(b));
    return <_CssRule>[for (final int i in order) result[i]];
  }

  static Map<String, String> _declarations(String text) => <String, String>{
        for (final RegExpMatch m in RegExp(r'([\w-]+)\s*:\s*((?:[^;("]|\([^)]*\)|"[^"]*")*)').allMatches(text))
          m[1]!.toLowerCase(): m[2]!.trim(),
      };

  void _clean(XmlElement e, List<_CssRule> rules, {bool isRoot = false}) {
    final Map<String, String> style = <String, String>{
      for (final _CssRule rule in rules)
        if (rule.matches(e)) ...rule.declarations,
      ..._declarations(e.getAttribute('style') ?? ''),
    };
    if (rules.isNotEmpty && style.isNotEmpty) {
      WoSvgImage._set(e, 'style', style.entries.map((MapEntry<String, String> d) => '${d.key}:${d.value}').join(';'));
    }
    e.attributes.removeWhere((XmlAttribute a) =>
        a.name.local.startsWith('on') ||
        a.name.local == 'href' && !RegExp(r'^\s*(#|data:image/)').hasMatch(a.value));
    for (final XmlAttribute a in e.attributes) {
      if (a.name.prefix == null) _check(a.name.local, a.value);
    }
    style.forEach(_check);
    if (style.keys.any((String k) => k.startsWith('transform'))) _portable = false;
    if (e.name.local == 'image' && !e.attributes.any((XmlAttribute a) => a.name.local == 'href')) _portable = false;

    for (final XmlElement child in e.childElements.toList()) {
      final String name = child.name.local;
      final bool isStyle = name == 'style' && _isSvg(child);
      if (!_isSvg(child) || _silent.contains(name) || isStyle && rules.isNotEmpty) {
        e.children.remove(child);
        continue;
      }
      if (isStyle) continue;
      if (!_shapes.contains(name) || name == 'svg' || child.name.prefix != null) _portable = false;
      _clean(child, rules);
    }
  }

  void _check(String property, String value) {
    final String v = value.trim();
    final String? neutral = _special[property];
    if (neutral != null && v != neutral) _portable = false;
    if (RegExp(r'\b(var|calc)\(|context-|url\(\s*["' "'" r']?\s*[^#"' "'" r'\s]').hasMatch(v)) _portable = false;
  }
}

class _CssRule {
  _CssRule(this.element, this.parts, this.declarations);

  final String? element;
  // ".class" and "#id"
  final List<String> parts;
  final Map<String, String> declarations;

  int get weight =>
      (element == null ? 0 : 1) + parts.fold(0, (int sum, String p) => sum + (p.startsWith('#') ? 10000 : 100));

  bool matches(XmlElement e) {
    if (element != null && element != e.name.local) return false;
    final List<String> classes = (e.getAttribute('class') ?? '').split(RegExp(r'\s+'));
    return parts.every((String p) =>
        p.startsWith('#') ? e.getAttribute('id') == p.substring(1) : classes.contains(p.substring(1)));
  }
}
