part of '../wo_drawing.dart';

/// Measures [text] in the font of [style]: its width in units of the drawing.
typedef WoDrawingTextMeasure = double Function(String text, WoDrawingStyle style);

/// A piece of a text on one base line.
final class WoDrawingTextRun {
  const WoDrawingTextRun._(this.text, this.x, this.y, this.width, this.style);

  final String text;

  /// The left end of the base line.
  final double x;
  final double y;
  final double width;
  final WoDrawingStyle style;
}

/// A shape, text or image as it is painted, see [WoDrawing.items].
final class WoDrawingItem {
  const WoDrawingItem._(this.element, this.source, this.matrix, this.style,
      {this.path, this.image, this.runs = const <WoDrawingTextRun>[], required this.clips, required this.opacity});

  /// The element in the drawing that shows it; a `use` for what it refers to.
  final WoDrawingElement element;

  /// The element with its contents, the same as [element] except below a `use`.
  final WoDrawingElement source;

  /// From the coordinates of [source], in which the rest is, to those of the drawing.
  final WoDrawingMatrix matrix;
  final WoDrawingStyle style;

  /// The outline of a shape, otherwise null.
  final WoDrawingPath? path;

  /// Where an image is, otherwise null.
  final WoDrawingRect? image;

  /// The pieces of a text.
  final List<WoDrawingTextRun> runs;

  /// Its opacity with that of the groups it is in. That is the same as in a browser
  /// where the elements of such a group do not cover each other.
  final double opacity;

  /// What it is clipped by, in the coordinates of the drawing: only what is inside one of the
  /// paths of each list is painted. The flag tells whether the rule is `evenodd`.
  final List<List<(WoDrawingPath, bool)>> clips;

  /// The smallest rectangle around it in the coordinates of the drawing, with the
  /// outline if [withStroke] (without the points of sharp corners); null if it is empty.
  WoDrawingRect? bounds({bool withStroke = false}) => boundsAfter(WoDrawingMatrix.identity, withStroke: withStroke);

  /// As [bounds], after [outer] in the coordinates of the drawing.
  WoDrawingRect? boundsAfter(WoDrawingMatrix outer, {bool withStroke = false}) {
    final WoDrawingMatrix matrix = outer.times(this.matrix);
    final WoDrawingRect? rect = image;
    if (rect != null) return rect.transformed(matrix);
    WoDrawingRect? result = path?.transformed(matrix).bounds;
    for (final WoDrawingTextRun run in runs) {
      final WoDrawingRect r = _boxOf(run).transformed(matrix);
      result = result == null ? r : result.union(r);
    }
    if (result == null || !withStroke || !style.isStroked) return result;
    return result.inflated(style.strokeWidth / 2 * matrix.scale);
  }

  // (as high as most fonts are)
  static WoDrawingRect _boxOf(WoDrawingTextRun run) =>
      WoDrawingRect(run.x, run.y - 0.9 * run.style.fontSize, run.width, 1.15 * run.style.fontSize);

  /// Whether it is painted at the point ([x], [y]) of the drawing, or not further than
  /// [tolerance] from its line. The gaps between dashes count as painted, and all of the
  /// rectangle around a text.
  bool contains(double x, double y, {double tolerance = 0}) {
    if (!style.isVisible) return false;
    for (final List<(WoDrawingPath, bool)> clip in clips) {
      if (!clip.any(((WoDrawingPath, bool) c) => c.$1.contains(x, y, evenOdd: c.$2))) return false;
    }
    final WoDrawingMatrix? back = matrix.inverse;
    if (back == null) return false;
    final WoDrawingPoint p = back.apply(x, y);
    final double reach = tolerance / matrix.scale;
    if (image != null) return image!.inflated(reach).contains(p.x, p.y);
    if (runs.any((WoDrawingTextRun r) => _boxOf(r).inflated(reach).contains(p.x, p.y))) return true;
    final WoDrawingPath? shape = path;
    if (shape == null) return false;
    final double fine = 0.05 / matrix.scale;
    if (style.isFilled && shape.contains(p.x, p.y, evenOdd: style.evenOdd, tolerance: fine)) return true;
    final double half = style.isStroked ? style.strokeWidth / 2 : 0;
    return (style.isStroked || style.isFilled) && shape.distanceTo(p.x, p.y, tolerance: fine) <= half + reach;
  }
}

/// An SVG drawing.
///
/// The coordinates of the drawing are those of the elements in its root: [viewBox] is
/// what is seen of them, [width] and [height] how large it is shown, in CSS pixels (96 per
/// inch).
class WoDrawing {
  /// Creates an empty drawing; its units are pixels.
  WoDrawing(double width, double height)
      : this._(
            WoDrawingElement('svg', attributes: <String, String>{
              'xmlns': _svg,
              'width': _format(width),
              'height': _format(height),
              'viewBox': '0 0 ${_format(width)} ${_format(height)}',
            }),
            '',
            '',
            '');

  WoDrawing._(this.root, this._prefix, this._before, this._after);

  static const String _svg = 'http://www.w3.org/2000/svg';

  /// Reads an SVG file; null if [bytes] are none or are damaged.
  static WoDrawing? read(Uint8List bytes) {
    if (bytes.length > 20000000) return null;
    if (bytes.length > 2 && (bytes[0] == 0xFF && bytes[1] == 0xFE || bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      final Endian endian = bytes[0] == 0xFF ? Endian.little : Endian.big;
      final ByteData data = ByteData.sublistView(bytes);
      return parse(String.fromCharCodes(
          <int>[for (int i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian)]));
    }
    return parse(utf8.decode(bytes, allowMalformed: true));
  }

  /// Reads the text of an SVG file; null if it is none or is damaged.
  static WoDrawing? parse(String text) {
    try {
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      final XmlDocument document = XmlDocument.parse(_expandEntities(text));
      final XmlElement root = document.rootElement;
      if (root.name.local != 'svg' || !_isSvg(root)) return null;
      final String prefix = root.name.prefix == null ? '' : '${root.name.prefix}:';
      final WoDrawingElement? tree = _convert(root, prefix, 0);
      if (tree == null) return null;
      // namespaces that programs forget and browsers insist on
      final Map<String, String> attributes = tree._state.attributes;
      if (prefix.isEmpty && !attributes.containsKey('xmlns')) attributes['xmlns'] = _svg;
      if (!attributes.containsKey('xmlns:xlink') && tree._all.any((WoDrawingElement e) => e.attributes.containsKey('xlink:href'))) {
        attributes['xmlns:xlink'] = 'http://www.w3.org/1999/xlink';
      }
      final int at = document.children.indexOf(root);
      String around(Iterable<XmlNode> nodes) => <String>[
            for (final XmlNode n in nodes)
              // (characters are not allowed there)
              if (n is! XmlDeclaration &&
                  (n is! XmlDoctype || n.internalSubset == null) &&
                  (n is! XmlText || n.value.trim().isEmpty))
                n.toXmlString(),
          ].join();
      // the declaration has to be the first; [write] gives UTF-8
      final bool isDeclared = document.children.any((XmlNode n) => n is XmlDeclaration);
      return WoDrawing._(
          tree,
          prefix,
          '${isDeclared ? '<?xml version="1.0" encoding="UTF-8"?>' : ''}${around(document.children.take(at))}',
          around(document.children.skip(at + 1)));
    } on XmlException {
      return null;
    } on FormatException {
      return null;
    }
  }

  // Entities declared in the file, as Illustrator does for namespaces.
  static String _expandEntities(String text) {
    if (!text.contains('<!ENTITY')) return text;
    String result = text;
    for (final RegExpMatch m
        in RegExp(r'''<!ENTITY\s+([\w.-]+)\s+(?:"([^"<&]*)"|'([^'<&]*)')\s*>''').allMatches(text)) {
      result = result.replaceAll('&${m[1]};', m[2] ?? m[3]!);
    }
    return result;
  }

  static bool _isSvg(XmlElement e) => e.name.namespaceUri == null || e.name.namespaceUri == _svg;

  // Null if the elements are in each other so deep that it cannot be meant.
  static WoDrawingElement? _convert(XmlElement e, String prefix, int depth) {
    if (depth > _maxDepth) return null;
    final List<WoDrawingNode> children = <WoDrawingNode>[];
    for (final XmlNode n in e.children) {
      if (n is XmlElement) {
        final WoDrawingElement? child = _convert(n, prefix, depth + 1);
        if (child == null) return null;
        children.add(child);
      } else {
        children.add(WoDrawingContent._(n is XmlText || n is XmlCDATA ? n.value : null, n.toXmlString()));
      }
    }
    final bool isSvg = _isSvg(e);
    final bool isUsual = isSvg && e.name.qualified == '$prefix${e.name.local}';
    return WoDrawingElement._(
        isUsual ? null : e.name.qualified,
        _State(isSvg ? e.name.local : e.name.qualified,
            <String, String>{for (final XmlAttribute a in e.attributes) a.name.qualified: a.value}, children));
  }

  static const int _maxDepth = 256;

  /// The text of the SVG file.
  String write() {
    final StringBuffer out = StringBuffer(_before);
    root._write(out, _prefix);
    out.write(_after);
    return out.toString();
  }

  /// The SVG file.
  Uint8List writeBytes() => utf8.encode(write());

  /// The element `svg`. Coordinates of the drawing are those of its content.
  final WoDrawingElement root;

  final String _prefix;
  // what is in the file before and after the root
  final String _before;
  final String _after;

  /// Measures texts for their bounds and for [elementAt]. Without a better one, which knows the
  /// font (null takes it away), a character is a bit more than half as wide as the font is high.
  WoDrawingTextMeasure get measureText => _measureText;
  WoDrawingTextMeasure _measureText = _roughWidth;
  set measureText(WoDrawingTextMeasure? value) {
    _measureText = value ?? _roughWidth;
    _forget();
  }

  static double _roughWidth(String text, WoDrawingStyle style) => 0.55 * style.fontSize * text.runes.length;

  /// Whether [element] is in the drawing now: after an edit or undo it may not be any more.
  bool contains(WoDrawingElement element) {
    WoDrawingElement e = element;
    while (e.parent != null) {
      e = e.parent!;
    }
    return identical(e, root);
  }

  /// Whether [name] is a property of the style, for [WoSetStyle], and not of the geometry.
  static bool isStyle(String name) =>
      _inherited.contains(name) || const <String>{'opacity', 'display', 'stop-color', 'stop-opacity'}.contains(name);

  /// Whether [WoUngroupElements] can put what is in [element] in its place: it is a group that
  /// nothing refers to and that is neither clipped nor has a mask or filter.
  bool canUngroup(WoDrawingElement element) =>
      element.name == 'g' &&
      element.parent != null &&
      contains(element) &&
      !_usedElements.contains(element) &&
      const <String>['clip-path', 'mask', 'filter']
          .every((String p) => (propertyOf(element, p) ?? 'none').trim() == 'none');

  // ----------------------------- size -----------------------------

  /// What is seen of the drawing, in its coordinates.
  WoDrawingRect get viewBox => _viewBox ??= _boxOf(root) ??
      WoDrawingRect(0, 0, _positive(_length(root.attributes['width'])) ?? 300,
          _positive(_length(root.attributes['height'])) ?? 150);
  WoDrawingRect? _viewBox;

  static WoDrawingRect? _boxOf(WoDrawingElement e) {
    final List<double>? v = _numbers(e.attributes['viewBox'] ?? '');
    return v == null || v.length != 4 || v[2] <= 0 || v[3] <= 0 ? null : WoDrawingRect(v[0], v[1], v[2], v[3]);
  }

  static double? _positive(double? value) => value == null || value <= 0 ? null : value;

  double? _side(String name) {
    final String? value = root.attributes[name];
    return value == null || value.contains('%') ? null : _positive(_length(value));
  }

  /// The width in CSS pixels.
  double get width {
    final double? height = _side('height');
    return _side('width') ?? (height == null ? viewBox.width : height * viewBox.width / viewBox.height);
  }

  /// The height in CSS pixels.
  double get height => _side('height') ?? width * viewBox.height / viewBox.width;

  // ----------------------------- looking up -----------------------------

  // Computed from the tree, until it changes.
  Map<String, WoDrawingElement>? _ids;
  List<_CssRule>? _rules;
  List<WoDrawingItem>? _items;
  final Map<WoDrawingElement, WoDrawingStyle> _styles = HashMap<WoDrawingElement, WoDrawingStyle>.identity();

  void _forget({bool ofTree = true}) {
    if (ofTree) {
      _ids = null;
      _rules = null;
      _used = null;
    }
    _viewBox = null;
    _items = null;
    _styles.clear();
  }

  /// The element with the [id], null if there is none.
  WoDrawingElement? elementById(String id) => _byId[id];

  Map<String, WoDrawingElement> get _byId {
    final Map<String, WoDrawingElement>? known = _ids;
    if (known != null) return known;
    final Map<String, WoDrawingElement> result = <String, WoDrawingElement>{};
    for (final WoDrawingElement e in root._all) {
      final String? id = e.id;
      if (id != null) result.putIfAbsent(id, () => e);
    }
    return _ids = result;
  }

  // what a "use" shows
  Set<WoDrawingElement> get _usedElements => _used ??= HashSet<WoDrawingElement>.identity()
    ..addAll(<WoDrawingElement>[
      for (final WoDrawingElement e in root._all)
        if (e.name == 'use')
          if (_referred(e) case final WoDrawingElement target) target,
    ]);
  Set<WoDrawingElement>? _used;

  WoDrawingElement? _referred(WoDrawingElement e) {
    final String? href = e.attributes['href'] ?? e.attributes['xlink:href'];
    return href == null || !href.trim().startsWith('#') ? null : elementById(href.trim().substring(1));
  }

  static final RegExp _url = RegExp(r'''^url\(\s*["']?\s*#([^"')]*?)\s*["']?\s*\)\s*(.*)$''');

  // the rules of the style sheets, the strongest last
  List<_CssRule> get _sheet {
    final List<_CssRule>? known = _rules;
    if (known != null) return known;
    final List<_CssRule> all = <_CssRule>[
      for (final WoDrawingElement e in root._all)
        if (e.name == 'style')
          ..._cssRules(e.children.whereType<WoDrawingContent>().map((WoDrawingContent c) => c.text ?? '').join()),
    ];
    // (rules of the same weight stay in their order)
    final List<int> order = List<int>.generate(all.length, (int i) => i)
      ..sort((int a, int b) => all[a].weight != all[b].weight ? all[a].weight.compareTo(all[b].weight) : a.compareTo(b));
    return _rules = <_CssRule>[for (final int i in order) all[i]];
  }

  String? _fromSheet(WoDrawingElement e, String property) {
    for (final _CssRule rule in _sheet.reversed) {
      final String? value = rule.declarations[property];
      if (value != null && rule.matches(e)) return value;
    }
    return null;
  }

  /// The value of a property like `fill` that [element] has itself, in the attribute `style`, a
  /// style sheet or an attribute of its own; null if it has none.
  String? propertyOf(WoDrawingElement element, String property) {
    final String? style = element.attributes['style'];
    return (style == null ? null : _declarations(style)[property]) ??
        _fromSheet(element, property) ??
        element.attributes[property];
  }

  // ----------------------------- style -----------------------------

  /// How [element] is painted. It inherits from the element it is in, or from
  /// [inherited] (what a `use` shows inherits from it).
  WoDrawingStyle styleOf(WoDrawingElement element, {WoDrawingStyle? inherited}) {
    if (inherited != null) return _computeStyle(element, inherited);
    final WoDrawingStyle? known = _styles[element];
    if (known != null) return known;
    final WoDrawingElement? parent = element.parent;
    return _styles[element] =
        _computeStyle(element, parent == null ? WoDrawingStyle._initial : styleOf(parent));
  }

  WoDrawingStyle _computeStyle(WoDrawingElement e, WoDrawingStyle from) {
    final String? inline = e.attributes['style'];
    final Map<String, String> own = <String, String>{
      ...e._state.attributes,
      for (final _CssRule rule in _sheet)
        if (rule.matches(e)) ...rule.declarations,
      if (inline != null) ..._declarations(inline),
    };
    String? get(String name) {
      final String? value = own[name]?.trim();
      return value == null || value.isEmpty || value == 'inherit' ? null : value;
    }

    final String? size = get('font-size');
    final double fontSize = switch (size) {
          null => null,
          'smaller' => from.fontSize / 1.2,
          'larger' => from.fontSize * 1.2,
          _ => _length(size, whole: from.fontSize, fontSize: from.fontSize) ?? _fontSizes[size],
        } ??
        from.fontSize;
    final double diagonal = math.sqrt((viewBox.width * viewBox.width + viewBox.height * viewBox.height) / 2);
    double? length(String? text) => _length(text, whole: diagonal, fontSize: fontSize);
    double? opacity(String name) => _length(get(name), whole: 1)?.clamp(0.0, 1.0);
    double? positive(double? value) => value == null || value < 0 ? null : value;

    final WoColour colour = woParseCssColour(get('color') ?? '') ?? from.colour;
    final String? dashes = get('stroke-dasharray');
    final String? weight = get('font-weight');
    final String? slant = get('font-style');
    return WoDrawingStyle._(
      colour: colour,
      fill: _paint(get('fill'), colour) ?? from.fill,
      fillOpacity: opacity('fill-opacity') ?? from.fillOpacity,
      evenOdd: switch (get('fill-rule')) { 'evenodd' => true, 'nonzero' => false, _ => from.evenOdd },
      stroke: _paint(get('stroke'), colour) ?? from.stroke,
      strokeOpacity: opacity('stroke-opacity') ?? from.strokeOpacity,
      strokeWidth: positive(length(get('stroke-width'))) ?? from.strokeWidth,
      cap: WoDrawingCap.values.asNameMap()[get('stroke-linecap')] ?? from.cap,
      join: WoDrawingJoin.values.asNameMap()[get('stroke-linejoin')] ?? from.join,
      miterLimit: length(get('stroke-miterlimit')) ?? from.miterLimit,
      dashes: dashes == null ? from.dashes : _dashes(dashes, length),
      dashOffset: length(get('stroke-dashoffset')) ?? from.dashOffset,
      opacity: opacity('opacity') ?? 1,
      isVisible: switch (get('visibility')) { 'visible' => true, 'hidden' || 'collapse' => false, _ => from.isVisible },
      isDisplayed: get('display') != 'none',
      fontFamily: get('font-family') ?? from.fontFamily,
      fontSize: fontSize,
      isBold: switch (weight) {
        null => from.isBold,
        'bold' || 'bolder' => true,
        _ => (int.tryParse(weight) ?? 400) >= 600,
      },
      isItalic: slant == null ? from.isItalic : slant.startsWith('italic') || slant.startsWith('oblique'),
      textAnchor: switch (get('text-anchor')) { final String a? when a == 'start' || a == 'middle' || a == 'end' => a, _ => from.textAnchor },
    );
  }

  static const Map<String, double> _fontSizes = <String, double>{
    'xx-small': 9, 'x-small': 10, 'small': 13, 'medium': 16, 'large': 18, 'x-large': 24, 'xx-large': 32, //
  };

  static List<double> _dashes(String text, double? Function(String) length) {
    final List<double?> values = <double?>[
      for (final String s in text.split(RegExp(r'[\s,]+')))
        if (s.isNotEmpty) length(s),
    ];
    if (values.any((double? v) => v == null || v < 0) || values.every((double? v) => v == 0)) return const <double>[];
    final List<double> result = values.cast<double>();
    return List<double>.unmodifiable(result.length.isOdd ? <double>[...result, ...result] : result);
  }

  // Null if [value] is none, so that it does not count.
  WoDrawingPaint? _paint(String? value, WoColour current) {
    if (value == null) return null;
    if (value == 'none') return const WoNoPaint();
    if (value.toLowerCase() == 'currentcolor') return WoColourPaint(current);
    final RegExpMatch? url = _url.firstMatch(value);
    if (url == null) {
      final WoColour? colour = woParseCssColour(value);
      if (colour != null) return WoColourPaint(colour);
      return value.startsWith('context-') || value.startsWith('var(') ? WoOtherPaint(value) : null;
    }
    final WoDrawingElement? target = elementById(url[1]!);
    if (target == null) return _paint(url[2]!.isEmpty ? 'none' : url[2], current);
    return _gradient(target) ?? (target.name.endsWith('Gradient') ? const WoNoPaint() : WoOtherPaint(value));
  }

  WoDrawingPaint? _gradient(WoDrawingElement element) {
    final bool isRadial = element.name == 'radialGradient';
    if (!isRadial && element.name != 'linearGradient') return null;
    // a gradient takes what it does not have from the one it refers to
    final List<WoDrawingElement> chain = <WoDrawingElement>[element];
    for (WoDrawingElement? e = _referred(element);
        e != null && chain.length < 20 && e.name.endsWith('Gradient');
        e = _referred(e)) {
      chain.add(e);
    }
    String? get(String name) {
      for (final WoDrawingElement e in chain) {
        final String? value = e.attributes[name];
        if (value != null) return value;
      }
      return null;
    }

    List<WoDrawingElement> stopsOf(WoDrawingElement e) =>
        e.elements.where((WoDrawingElement s) => s.name == 'stop').toList();
    final List<WoDrawingElement> stops =
        chain.map(stopsOf).firstWhere((List<WoDrawingElement> s) => s.isNotEmpty, orElse: () => <WoDrawingElement>[]);
    double at = 0;
    final List<(WoColour, double)> colours = <(WoColour, double)>[];
    for (final WoDrawingElement stop in stops) {
      at = math.max(at, (_length(stop.attributes['offset'], whole: 1) ?? 0).clamp(0.0, 1.0));
      final String value = propertyOf(stop, 'stop-color') ?? 'black';
      final WoColour colour =
          (value.toLowerCase() == 'currentcolor' ? styleOf(stop).colour : woParseCssColour(value)) ?? WoColour.black;
      final double opacity = (_length(propertyOf(stop, 'stop-opacity'), whole: 1) ?? 1).clamp(0.0, 1.0);
      colours.add((
        WoColour(colour.red, colour.green, colour.blue, alpha: (colour.alpha * opacity).round()),
        at,
      ));
    }
    if (colours.isEmpty) return const WoNoPaint();
    if (colours.length == 1) return WoColourPaint(colours.single.$1);

    final bool ofBounds = get('gradientUnits') != 'userSpaceOnUse';
    double value(String name, double whole, String initial) =>
        _length(get(name), whole: ofBounds ? 1 : whole) ?? _length(initial, whole: ofBounds ? 1 : whole)!;
    final double w = viewBox.width, h = viewBox.height;
    final WoDrawingPoint end = isRadial
        ? WoDrawingPoint(value('cx', w, '50%'), value('cy', h, '50%'))
        : WoDrawingPoint(value('x2', w, '100%'), value('y2', h, '0'));
    return WoGradientPaint._(
      element,
      isRadial: isRadial,
      start: isRadial
          ? WoDrawingPoint(get('fx') == null ? end.x : value('fx', w, '50%'), get('fy') == null ? end.y : value('fy', h, '50%'))
          : WoDrawingPoint(value('x1', w, '0'), value('y1', h, '0')),
      end: end,
      radius: isRadial ? value('r', math.sqrt((w * w + h * h) / 2), '50%') : 0,
      ofBounds: ofBounds,
      matrix: WoDrawingMatrix.parse(get('gradientTransform')),
      spread: get('spreadMethod') ?? 'pad',
      stops: List<(WoColour, double)>.unmodifiable(colours),
    );
  }

  // ----------------------------- geometry -----------------------------

  double _of(WoDrawingElement e, String name, double whole, [double initial = 0]) =>
      _length(e.attributes[name], whole: whole, fontSize: styleOf(e).fontSize) ?? initial;

  double _x(WoDrawingElement e, String name, [double initial = 0]) => _of(e, name, viewBox.width, initial);
  double _y(WoDrawingElement e, String name, [double initial = 0]) => _of(e, name, viewBox.height, initial);

  /// The outline of a shape in its own coordinates; null if [element] is none or has no size.
  WoDrawingPath? pathOf(WoDrawingElement element) {
    final WoDrawingElement e = element;
    switch (e.name) {
      case 'path':
        final WoDrawingPath path = WoDrawingPath.parse(e.attributes['d'] ?? '');
        return path.isEmpty ? null : path;
      case 'rect':
        final double width = _x(e, 'width'), height = _y(e, 'height');
        if (width <= 0 || height <= 0) return null;
        final double rx = _x(e, 'rx', -1), ry = _y(e, 'ry', -1);
        return WoDrawingPath.rectangle(WoDrawingRect(_x(e, 'x'), _y(e, 'y'), width, height),
            rx: math.max(0, rx < 0 ? ry : rx), ry: math.max(0, ry < 0 ? rx : ry));
      case 'circle':
        final double r = _of(e, 'r', math.sqrt((viewBox.width * viewBox.width + viewBox.height * viewBox.height) / 2));
        return r <= 0 ? null : WoDrawingPath.ellipse(_x(e, 'cx'), _y(e, 'cy'), r, r);
      case 'ellipse':
        final double rx = _x(e, 'rx', -1), ry = _y(e, 'ry', -1);
        if (rx <= 0 && ry <= 0) return null;
        return rx == 0 || ry == 0
            ? null
            : WoDrawingPath.ellipse(_x(e, 'cx'), _y(e, 'cy'), rx < 0 ? ry : rx, ry < 0 ? rx : ry);
      case 'line':
        return WoDrawingPath.polyline(
            <WoDrawingPoint>[WoDrawingPoint(_x(e, 'x1'), _y(e, 'y1')), WoDrawingPoint(_x(e, 'x2'), _y(e, 'y2'))]);
      case 'polyline' || 'polygon':
        final List<WoDrawingPoint> points = _pointsOf(e);
        return points.isEmpty ? null : WoDrawingPath.polyline(points, closed: e.name == 'polygon');
      default:
        return null;
    }
  }

  static List<WoDrawingPoint> _pointsOf(WoDrawingElement e) {
    final List<double> v = _numbers(e.attributes['points'] ?? '') ?? const <double>[];
    return <WoDrawingPoint>[for (int i = 0; i + 1 < v.length; i += 2) WoDrawingPoint(v[i], v[i + 1])];
  }

  // the transformation of the element alone
  WoDrawingMatrix _ownMatrix(WoDrawingElement e) => WoDrawingMatrix.parse(propertyOf(e, 'transform'));

  // the place of a "svg" in the drawing, for its content
  WoDrawingMatrix _viewport(WoDrawingElement e, WoDrawingRect place) {
    final WoDrawingRect? box = _boxOf(e);
    if (box == null) return WoDrawingMatrix.translation(place.left, place.top);
    double sx = place.width / box.width, sy = place.height / box.height;
    final List<String> fit = (e.attributes['preserveAspectRatio'] ?? '').trim().split(RegExp(r'\s+'));
    double left = 0, top = 0;
    if (fit.first != 'none') {
      sx = sy = fit.last == 'slice' ? math.max(sx, sy) : math.min(sx, sy);
      double part(String name) => fit.first.contains('${name}Min') ? 0 : (fit.first.contains('${name}Max') ? 1 : 0.5);
      left = (place.width - box.width * sx) * part('x');
      top = (place.height - box.height * sy) * part('Y');
    }
    return WoDrawingMatrix(sx, 0, 0, sy, place.left + left - box.left * sx, place.top + top - box.top * sy);
  }

  WoDrawingRect _placeOf(WoDrawingElement svg) => WoDrawingRect(_x(svg, 'x'), _y(svg, 'y'),
      math.max(0, _x(svg, 'width', viewBox.width)), math.max(0, _y(svg, 'height', viewBox.height)));

  /// From the coordinates of the content of [element] (for a shape: of its attributes) to those
  /// of the drawing.
  WoDrawingMatrix matrixOf(WoDrawingElement element) {
    if (identical(element, root) || element.parent == null) return WoDrawingMatrix.identity;
    final WoDrawingMatrix own = matrixOf(element.parent!).times(_ownMatrix(element));
    return element.name == 'svg' ? own.times(_viewport(element, _placeOf(element))) : own;
  }

  // ----------------------------- what is painted -----------------------------

  /// All that is painted, from the back to the front; without what is not displayed.
  List<WoDrawingItem> get items => _items ??= List<WoDrawingItem>.unmodifiable(_itemsOf(root));

  /// What is painted of [element], as in [items].
  List<WoDrawingItem> itemsOf(WoDrawingElement element) {
    if (identical(element, root)) return items;
    // outside of the drawing or in a definition: nothing
    for (WoDrawingElement? e = element; e != null && !identical(e, root); e = e.parent) {
      if (!styleOf(e).isDisplayed || e.kind == WoDrawingKind.definition) return const <WoDrawingItem>[];
    }
    return _itemsOf(element);
  }

  List<WoDrawingItem> _itemsOf(WoDrawingElement element) {
    final List<WoDrawingItem> result = <WoDrawingItem>[];
    final List<List<(WoDrawingPath, bool)>> clips = <List<(WoDrawingPath, bool)>>[];
    WoDrawingMatrix matrix = WoDrawingMatrix.identity;
    double opacity = 1;
    final WoDrawingElement? parent = element.parent;
    if (parent != null) {
      matrix = matrixOf(parent);
      for (WoDrawingElement? e = parent; e != null; e = e.parent) {
        opacity *= styleOf(e).opacity;
        clips.addAll(_clipsOf(e, e.name == 'svg' ? matrixOf(e.parent ?? e).times(_ownMatrix(e)) : matrixOf(e)));
      }
    }
    _visit(element, matrix, null, null, clips, opacity, 0, result);
    return result;
  }

  void _visit(WoDrawingElement e, WoDrawingMatrix outer, WoDrawingStyle? inherited, WoDrawingElement? owner,
      List<List<(WoDrawingPath, bool)>> outerClips, double outerOpacity, int depth, List<WoDrawingItem> out, {WoDrawingRect? place}) {
    if (depth > 2 * _maxDepth || out.length > 1000000) return;
    final WoDrawingKind kind = e.kind;
    if (kind == WoDrawingKind.other || kind == WoDrawingKind.definition && place == null) return;
    final WoDrawingStyle style = styleOf(e, inherited: inherited);
    if (!style.isDisplayed) return;
    final double opacity = outerOpacity * style.opacity;
    // (what a "use" shows is computed anew, all below it inherits from that)
    final WoDrawingStyle? next = inherited == null ? null : style;
    final WoDrawingMatrix matrix = identical(e, root) ? outer : outer.times(_ownMatrix(e));
    final List<List<(WoDrawingPath, bool)>> more = _clipsOf(e, matrix, place: place);
    final List<List<(WoDrawingPath, bool)>> clips =
        more.isEmpty ? outerClips : <List<(WoDrawingPath, bool)>>[...outerClips, ...more];

    switch (kind) {
      case WoDrawingKind.group || WoDrawingKind.definition:
        WoDrawingMatrix inner = matrix;
        if (!identical(e, root) && (e.name == 'svg' || e.name == 'symbol')) {
          inner = matrix.times(_viewport(e, place ?? _placeOf(e)));
        }
        for (final WoDrawingElement child in e.elements) {
          if (e.name == 'switch') {
            if (child.kind == WoDrawingKind.other || child.attributes.containsKey('requiredExtensions')) continue;
            _visit(child, inner, next, owner, clips, opacity, depth + 1, out);
            break;
          }
          _visit(child, inner, next, owner, clips, opacity, depth + 1, out);
        }
      case WoDrawingKind.use:
        final WoDrawingElement? target = _referred(e);
        // an element cannot show itself
        for (WoDrawingElement? up = e; up != null; up = up.parent) {
          if (identical(up, target)) return;
        }
        if (target == null || depth > 40) return;
        final double x = _x(e, 'x'), y = _y(e, 'y');
        final bool hasPlace = target.name == 'symbol' || target.name == 'svg';
        final WoDrawingRect usual = _placeOf(target);
        _visit(target, matrix.times(WoDrawingMatrix.translation(x, y)), style, owner ?? e, clips, opacity, depth + 1, out,
            place: hasPlace
                ? WoDrawingRect(0, 0, _x(e, 'width', usual.width), _y(e, 'height', usual.height))
                : null);
      case WoDrawingKind.shape:
        final WoDrawingPath? path = pathOf(e);
        if (path == null) return;
        out.add(WoDrawingItem._(owner ?? e, e, matrix, style, path: path, clips: clips, opacity: opacity));
      case WoDrawingKind.image:
        final double width = _x(e, 'width'), height = _y(e, 'height');
        if (width <= 0 || height <= 0) return;
        out.add(WoDrawingItem._(owner ?? e, e, matrix, style,
            image: WoDrawingRect(_x(e, 'x'), _y(e, 'y'), width, height), clips: clips, opacity: opacity));
      case WoDrawingKind.text:
        final List<WoDrawingTextRun> runs = _TextReader(this).read(e, style);
        if (runs.isEmpty) return;
        out.add(WoDrawingItem._(owner ?? e, e, matrix, style, runs: runs, clips: clips, opacity: opacity));
      case WoDrawingKind.other:
        break;
    }
  }

  // What clips [e], whose attributes are in the coordinates of [matrix].
  List<List<(WoDrawingPath, bool)>> _clipsOf(WoDrawingElement e, WoDrawingMatrix matrix, {WoDrawingRect? place}) {
    final List<List<(WoDrawingPath, bool)>> result = <List<(WoDrawingPath, bool)>>[];
    if ((e.name == 'svg' || e.name == 'symbol') && !identical(e, root) && propertyOf(e, 'overflow') != 'visible') {
      result.add(<(WoDrawingPath, bool)>[
        (WoDrawingPath.rectangle(place ?? _placeOf(e)).transformed(matrix), false),
      ]);
    }
    final RegExpMatch? url = _url.firstMatch(propertyOf(e, 'clip-path') ?? '');
    final WoDrawingElement? clip = url == null ? null : elementById(url[1]!);
    if (clip == null || clip.name != 'clipPath') return result;
    WoDrawingMatrix inner = matrix.times(_ownMatrix(clip));
    if (clip.attributes['clipPathUnits'] == 'objectBoundingBox') {
      final WoDrawingRect? box = pathOf(e)?.bounds;
      if (box == null) return result;
      inner = inner.times(WoDrawingMatrix(box.width, 0, 0, box.height, box.left, box.top));
    }
    final List<(WoDrawingPath, bool)> shapes = <(WoDrawingPath, bool)>[];
    for (final WoDrawingElement child in clip.elements) {
      final WoDrawingElement? shape = child.kind == WoDrawingKind.use ? _referred(child) : child;
      final WoDrawingPath? path = shape == null ? null : pathOf(shape);
      if (path == null || !styleOf(child).isDisplayed) continue;
      WoDrawingMatrix m = inner.times(_ownMatrix(child));
      if (!identical(shape, child)) {
        m = m.times(WoDrawingMatrix.translation(_x(child, 'x'), _y(child, 'y'))).times(_ownMatrix(shape!));
      }
      shapes.add((path.transformed(m), (propertyOf(child, 'clip-rule') ?? propertyOf(clip, 'clip-rule')) == 'evenodd'));
    }
    result.add(shapes);
    return result;
  }

  /// The smallest rectangle around what is painted of [element], in the coordinates of the
  /// drawing; with the outlines if [withStroke]. Null if nothing is.
  WoDrawingRect? boundsOf(WoDrawingElement element, {bool withStroke = false}) {
    WoDrawingRect? result;
    for (final WoDrawingItem item in itemsOf(element)) {
      final WoDrawingRect? rect = item.bounds(withStroke: withStroke);
      if (rect != null) result = result == null ? rect : result.union(rect);
    }
    return result;
  }

  // ----------------------------- hit testing -----------------------------

  /// The front element painted at the point ([x], [y]) of the drawing, or not further than
  /// [tolerance] from it if there is none at the point itself. Null if there is none.
  ///
  /// With [within] it is the element in this group that has the point: a click
  /// selects a whole group, and one of its elements once the group is opened.
  WoDrawingElement? elementAt(double x, double y, {double tolerance = 0, WoDrawingElement? within}) {
    for (final double reach in <double>[0, if (tolerance > 0) tolerance]) {
      for (final WoDrawingItem item in items.reversed) {
        WoDrawingElement? e = item.element;
        if (within != null) {
          while (e != null && !identical(e.parent, within)) {
            e = e.parent;
          }
        }
        if (e != null && item.contains(x, y, tolerance: reach)) return e;
      }
    }
    return null;
  }

  /// The elements in [within] (without it: in the root) of which everything painted lies in [rect],
  /// from the back to the front.
  List<WoDrawingElement> elementsIn(WoDrawingRect rect, {WoDrawingElement? within}) => <WoDrawingElement>[
        for (final WoDrawingElement e in (within ?? root).elements)
          if (boundsOf(e) case final WoDrawingRect bounds when rect.containsRect(bounds)) e,
      ];
}

// Puts the pieces of a text to their places.
class _TextReader {
  _TextReader(this.drawing);

  final WoDrawing drawing;
  final List<WoDrawingTextRun> _result = <WoDrawingTextRun>[];
  // since the last absolute position: they are moved together by "text-anchor"
  final List<WoDrawingTextRun> _chunk = <WoDrawingTextRun>[];
  double _x = 0, _y = 0;
  bool _afterSpace = true;

  List<WoDrawingTextRun> read(WoDrawingElement text, WoDrawingStyle style) {
    _add(text, style, preserve: false);
    _endChunk();
    return _result;
  }

  double? _first(WoDrawingElement e, String name, double whole, double fontSize) {
    final String? value = e.attributes[name]?.trim().split(RegExp(r'[\s,]+')).first;
    return _length(value, whole: whole, fontSize: fontSize);
  }

  void _add(WoDrawingElement e, WoDrawingStyle style, {required bool preserve}) {
    final double? x = _first(e, 'x', drawing.viewBox.width, style.fontSize);
    final double? y = _first(e, 'y', drawing.viewBox.height, style.fontSize);
    if (x != null || y != null) _endChunk();
    _x = (x ?? _x) + (_first(e, 'dx', drawing.viewBox.width, style.fontSize) ?? 0);
    _y = (y ?? _y) + (_first(e, 'dy', drawing.viewBox.height, style.fontSize) ?? 0);
    final String? space = e.attributes['xml:space'];
    final bool keep = space == null ? preserve : space == 'preserve';
    for (final WoDrawingNode child in e._state.children) {
      if (child is WoDrawingElement) {
        if (child.name != 'tspan' && child.name != 'a') continue;
        final WoDrawingStyle inner = drawing.styleOf(child, inherited: style);
        if (inner.isDisplayed) _add(child, inner, preserve: keep);
      } else if (child is WoDrawingContent && child.text != null) {
        String text = child.text!.replaceAll(RegExp(r'[\n\r\t]'), ' ');
        if (!keep) {
          text = text.replaceAll(RegExp(' +'), ' ');
          if (_afterSpace && text.startsWith(' ')) text = text.substring(1);
        }
        if (text.isEmpty) continue;
        _afterSpace = !keep && text.endsWith(' ');
        final double width = drawing.measureText(text, style);
        _chunk.add(WoDrawingTextRun._(text, _x, _y, width, style));
        _x += width;
      }
    }
  }

  void _endChunk() {
    _afterSpace = true;
    if (_chunk.isEmpty) return;
    final double width = _chunk.last.x + _chunk.last.width - _chunk.first.x;
    final double shift = switch (_chunk.first.style.textAnchor) { 'middle' => width / 2, 'end' => width, _ => 0 };
    for (final WoDrawingTextRun r in _chunk) {
      _result.add(WoDrawingTextRun._(r.text, r.x - shift, r.y, r.width, r.style));
    }
    _chunk.clear();
  }
}
