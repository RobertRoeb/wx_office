// Shapes, text boxes and groups of them: what is drawn of a drawing that is
// not a single picture, from DrawingML (`wps`, `wpg`, `wpc`) and VML.

part of '../../wo_docx.dart';

const String _nsShape = 'http://schemas.microsoft.com/office/word/2010/wordprocessingShape';
const String _nsGroup = 'http://schemas.microsoft.com/office/word/2010/wordprocessingGroup';
const String _nsCanvas = 'http://schemas.microsoft.com/office/word/2010/wordprocessingCanvas';

/// The shapes of an object in the text ([WoObject.shape]): a single shape or
/// text box, or a group of them. It is only read; the file stays as it is.
///
/// What cannot be shown is left out: shadows and other effects, WordArt,
/// charts and SmartArt in a group. A preset that is not known (ribbons,
/// scrolls, gears, action buttons and the like) is shown as a rectangle, a pattern in
/// its background colour.
///
/// ```dart
/// for (final WoShapePart part in object.shape!.parts) {
///   print('${part.width} x ${part.height}: ${part.text?.paragraphs.map((WoParagraph p) => p.text)}');
/// }
/// ```
final class WoShape {
  WoShape._(this._document, this._element, this._width, this._height);

  final WoDocument _document;
  final XmlElement _element;

  // The size in the file, in twips: before it is turned.
  final int _width;
  final int _height;

  // The shape in [drawing] (`wp:inline` or `wp:anchor`); null if it is
  // something else, such as a chart.
  static WoShape? _ofDrawing(WoDocument document, XmlElement drawing, int? width, int? height) {
    final XmlElement? data = _childNs(_childNs(drawing, _woNsA, 'graphic'), _woNsA, 'graphicData');
    final XmlElement? element =
        _childNs(data, _nsShape, 'wsp') ?? _childNs(data, _nsGroup, 'wgp') ?? _childNs(data, _nsCanvas, 'wpc');
    return element == null || width == null || height == null ? null : WoShape._(document, element, width, height);
  }

  // The same for a VML shape; null if it is none that can be drawn.
  static WoShape? _ofVml(WoDocument document, XmlElement element, int width, int height) =>
      element.name.namespaceUri == _nsVml && (element.name.local == 'group' || _vmlPreset(element) != null)
          ? WoShape._(document, element, width, height)
          : null;

  /// How far it is turned as a whole, in degrees clockwise.
  double get rotation => _element.name.namespaceUri == _nsVml
      ? _vmlRotation(_element.getAttribute('style') ?? '')
      : _rotationOf(_xfrmOf(_element));

  /// Whether it lies on its side, see [WoPicture.isSideways].
  bool get isSideways => WoPicture._isSideways(rotation);

  /// What is drawn, the lowest first. Places are in twips from the top left
  /// corner of the box of the object in the text.
  late final List<WoShapePart> parts = _read();

  List<WoShapePart> _read() {
    final List<WoShapePart> result = <WoShapePart>[];
    final double w = _width.toDouble(), h = _height.toDouble();
    final _ShapePlace whole =
        (x: (isSideways ? h : w) / 2, y: (isSideways ? w : h) / 2, rotation: 0, flipH: false, flipV: false);
    if (_element.name.namespaceUri == _nsVml) {
      _VmlReader(_document, result).add(_element, whole, w, h);
    } else {
      _ShapeReader(_document, result).add(_element, whole, w, h);
    }
    return result;
  }
}

/// A part of a [WoShape]: an outline, a picture or a text, in a box that may
/// be turned and mirrored around its middle.
final class WoShapePart {
  WoShapePart._(_ShapePlace place, this.width, this.height, {this.svg, this.picture, this.text})
      : centerX = place.x,
        centerY = place.y,
        rotation = place.rotation % 360,
        flipHorizontal = place.flipH,
        flipVertical = place.flipV;

  /// The middle of the box, in twips.
  final double centerX;

  /// See [centerX].
  final double centerY;

  /// The width of the box before it is turned.
  final double width;

  /// The height of the box before it is turned.
  final double height;

  /// How far it is turned around its middle, clockwise, in degrees.
  final double rotation;

  /// Whether left and right are exchanged (before it is turned).
  final bool flipHorizontal;

  /// Whether top and bottom are exchanged (before it is turned).
  final bool flipVertical;

  /// The outline as an SVG file whose unit is a twip, with the box from the
  /// origin to ([width], [height]). It may reach beyond the box. Null for other
  /// parts.
  final String? svg;

  /// The picture in the box, upright; null for other parts.
  final WoPicture? picture;

  /// The text in the box, whose width is that for the lines; null for other
  /// parts.
  final WoShapeText? text;
}

/// The text in a shape or text box, in the box of its [WoShapePart].
final class WoShapeText extends WoBlockContainer {
  WoShapeText._(super.document, super.container, {required this.anchor, required this.room, this.color}) : super._();

  /// Where the text stands in the box: `t` (at the top), `ctr` or `b`.
  final String anchor;

  /// How far text may reach below the box (the margin of the shape there), in twips.
  /// What is further down is not shown.
  final int room;

  /// The colour of text without one of its own (`RRGGBB`), from the style of the
  /// shape; null for black or white, whatever can be read.
  final String? color;

  /// Whether this is the text [box].
  bool isTextOf(WoTextBox box) => identical(box._container, _container);

  /// The text, for [WoTextBoxes].
  WoTextBox get box => WoTextBox._(document, _container);
}

// Where a part is: its middle, and how it is turned and mirrored.
typedef _ShapePlace = ({double x, double y, double rotation, bool flipH, bool flipV});

// The place of a part whose middle is [dx], [dy] from that of the group at
// [outer], in which it is turned by [rotation] and mirrored.
_ShapePlace _placeIn(_ShapePlace outer, double dx, double dy, {double rotation = 0, bool flipH = false, bool flipV = false}) {
  final double x = outer.flipH ? -dx : dx, y = outer.flipV ? -dy : dy;
  final double a = outer.rotation * pi / 180;
  return (
    x: outer.x + x * cos(a) - y * sin(a),
    y: outer.y + x * sin(a) + y * cos(a),
    rotation: outer.rotation + (outer.flipH != outer.flipV ? -rotation : rotation),
    flipH: outer.flipH != flipH,
    flipV: outer.flipV != flipV,
  );
}

// A colour with its opacity.
typedef _DrawnColour = ({String rgb, double alpha});

// What the inside or the line of a shape is painted with: one colour, or the
// element of a gradient (`a:gradFill`).
typedef _ShapePaint = ({_DrawnColour? colour, XmlElement? gradient, _DrawnColour? base});

// A line: its colour, width in twips, dashes (in widths) and ends.
typedef _ShapeLine = ({
  _DrawnColour colour,
  double width,
  List<double> dashes,
  String cap,
  String join,
  ({String type, double width, double length})? head,
  ({String type, double width, double length})? tail,
});

const List<double> _noDashes = <double>[];

const Map<String, List<double>> _dashes = <String, List<double>>{
  'dot': <double>[1, 3], 'dash': <double>[4, 3], 'lgDash': <double>[8, 3], 'dashDot': <double>[4, 3, 1, 3], //
  'lgDashDot': <double>[8, 3, 1, 3], 'lgDashDotDot': <double>[8, 3, 1, 3, 1, 3], 'sysDash': <double>[3, 1],
  'sysDot': <double>[1, 1], 'sysDashDot': <double>[3, 1, 1, 1], 'sysDashDotDot': <double>[3, 1, 1, 1, 1, 1],
};

// The colour [hex] with its channels changed by [change], from 0 to 1.
String _mapChannels(String hex, double Function(double c) change) {
  final int value = int.tryParse(hex, radix: 16) ?? 0;
  return <String>[
    for (final int shift in const <int>[16, 8, 0])
      (change(((value >> shift) & 0xff) / 255).clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0'),
  ].join().toUpperCase();
}

// Draws outlines as SVG.
String _shapeSvg(_ShapeGeometry geometry, double w, double h, String fill, _ShapeLine? line, {String defs = ''}) {
  final StringBuffer out = StringBuffer('<svg xmlns="http://www.w3.org/2000/svg" width="${_ShapePath._short(max(1, w))}" '
      'height="${_ShapePath._short(max(1, h))}" viewBox="0 0 ${_ShapePath._short(max(1, w))} ${_ShapePath._short(max(1, h))}">$defs');
  for (final _ShapePath path in geometry.paths) {
    final String inside = switch (path.fill) {
      _PathFill.none => 'fill="none"',
      _PathFill.normal => fill,
      final _PathFill other => fill.replaceAllMapped(
          RegExp(r'fill="#([0-9A-Fa-f]{6})"'),
          (Match m) => 'fill="#${_mapChannels(m.group(1)!, switch (other) {
            _PathFill.lighter => (double c) => c + (1 - c) * 0.2,
            _PathFill.lightest => (double c) => c + (1 - c) * 0.4,
            _PathFill.darker => (double c) => c * 0.8,
            _ => (double c) => c * 0.6,
          })}"'),
    };
    final bool stroked = line != null && path.stroke;
    if (!stroked) {
      if (path.fill != _PathFill.none) out.write('<path d="${path.svg}" $inside stroke="none"/>');
      continue;
    }
    final String colour = '#${line.colour.rgb}';
    final String opacity = line.colour.alpha < 1 ? _ShapePath._short(line.colour.alpha) : '1';
    // arrow heads only at the ends of open lines
    final bool open = (line.head != null || line.tail != null) && path.commands.length > 1 && path.commands.last.$1 != 'Z';
    final List<String> heads = <String>[];
    _ShapePath shown = path;
    if (open) {
      shown = _ShapePath()..commands.addAll(path.commands);
      if (path.fill != _PathFill.none) out.write('<path d="${path.svg}" $inside stroke="none"/>');
      for (final (({String type, double width, double length})? end, bool atStart) in
          <(({String type, double width, double length})?, bool)>[(line.head, true), (line.tail, false)]) {
        if (end != null) heads.add(_arrowHead(shown, end, line, colour, opacity, atStart: atStart));
      }
    }
    out.write('<path d="${shown.svg}" ${open ? 'fill="none"' : inside} stroke="$colour" '
        'stroke-width="${_ShapePath._short(line.width)}" stroke-linecap="${line.cap}" stroke-linejoin="${line.join}"'
        '${opacity == '1' ? '' : ' stroke-opacity="$opacity"'}'
        '${line.dashes.isEmpty ? '' : ' stroke-dasharray="${line.dashes.map((double d) => _ShapePath._short(d * line.width)).join(' ')}"'}/>');
    heads.forEach(out.write);
  }
  out.write('</svg>');
  return out.toString();
}

// The end of a line; [path] becomes as much shorter as the end covers.
String _arrowHead(_ShapePath path, ({String type, double width, double length}) end, _ShapeLine line, String colour,
    String opacity, {required bool atStart}) {
  final List<(String, List<double>)> commands = path.commands;
  final List<double> last = commands[atStart ? 0 : commands.length - 1].$2;
  final double x = last[last.length - 2], y = last[last.length - 1];
  // the nearest other point on the way
  double fromX = x, fromY = y;
  final List<double> all = <double>[for (final (String _, List<double> v) in commands) ...v];
  for (int i = 0; i + 1 < all.length; i += 2) {
    final int k = atStart ? i : all.length - 2 - i;
    if ((all[k] - x).abs() + (all[k + 1] - y).abs() < 1) continue;
    fromX = all[k];
    fromY = all[k + 1];
    break;
  }
  final double distance = sqrt((x - fromX) * (x - fromX) + (y - fromY) * (y - fromY));
  if (distance == 0) return '';
  final double ux = (x - fromX) / distance, uy = (y - fromY) / distance;
  // (ends of thin lines are as large as those of a line of 2 points)
  final double unit = max(line.width, 40);
  final double length = end.length * unit, half = end.width * unit / 2;
  String at(double back, double aside) =>
      '${_ShapePath._short(x - ux * back - uy * aside)} ${_ShapePath._short(y - uy * back + ux * aside)}';
  void shorten(double by) {
    final double d = min(by, distance);
    final List<double> changed = List<double>.of(last);
    changed[last.length - 2] = x - ux * d;
    changed[last.length - 1] = y - uy * d;
    final int i = atStart ? 0 : commands.length - 1;
    commands[i] = (commands[i].$1, changed);
  }

  final String filled = 'fill="$colour"${opacity == '1' ? '' : ' fill-opacity="$opacity"'} stroke="none"';
  switch (end.type) {
    case 'triangle':
      shorten(length * 0.9);
      return '<path d="M${at(0, 0)}L${at(length, half)}L${at(length, -half)}Z" $filled/>';
    case 'stealth':
      shorten(length * 0.6);
      return '<path d="M${at(0, 0)}L${at(length, half)}L${at(length * 0.65, 0)}L${at(length, -half)}Z" $filled/>';
    case 'diamond':
      return '<path d="M${at(-length / 2, 0)}L${at(0, half)}L${at(length / 2, 0)}L${at(0, -half)}Z" $filled/>';
    case 'oval':
      final double turned = atan2(uy, ux) * 180 / pi;
      return '<ellipse cx="0" cy="0" rx="${_ShapePath._short(length / 2)}" ry="${_ShapePath._short(half)}" '
          'transform="translate(${_ShapePath._short(x)} ${_ShapePath._short(y)}) rotate(${_ShapePath._short(turned)})" $filled/>';
    case 'arrow':
      shorten(line.width * 0.8);
      return '<path d="M${at(length * 1.2, half * 1.2)}L${at(line.width * 0.8, 0)}L${at(length * 1.2, -half * 1.2)}" '
          'fill="none" stroke="$colour" stroke-width="${_ShapePath._short(line.width)}" stroke-linecap="round"'
          '${opacity == '1' ? '' : ' stroke-opacity="$opacity"'}/>';
    default:
      return '';
  }
}

double _rotationOf(XmlElement? xfrm) => ((_int(xfrm?.getAttribute('rot')) ?? 0) / 60000) % 360;

// The `a:xfrm` of a shape, a group or a picture.
XmlElement? _xfrmOf(XmlElement element) {
  for (final XmlElement e in element.childElements) {
    if (e.name.local == 'spPr' || e.name.local == 'grpSpPr') return _childNs(e, _woNsA, 'xfrm');
  }
  return null;
}

// Adds the text of a shape, [l], [t], [r], [b] being its margins in twips.
void _addText(WoDocument document, List<WoShapePart> parts, XmlElement content, _ShapePlace place, double w, double h,
    _TextBounds bounds, {required double l, required double t, required double r, required double b,
    required String anchor, double turned = 0, String? color}) {
  double left = bounds.left + l, top = bounds.top + t, right = bounds.right - r, bottom = bounds.bottom - b;
  if (right < left) left = right = (left + right) / 2;
  if (bottom < top) top = bottom = (top + bottom) / 2;
  final _ShapePlace middle = _placeIn(place, (left + right) / 2 - w / 2, (top + bottom) / 2 - h / 2);
  final bool across = turned != 0;
  parts.add(WoShapePart._(
    // text is never mirrored; upside down it is turned (measured in Word)
    (x: middle.x, y: middle.y, rotation: place.rotation + turned + (place.flipV ? 180 : 0), flipH: false, flipV: false),
    max(1, across ? bottom - top : right - left),
    across ? right - left : bottom - top,
    text: WoShapeText._(document, content, anchor: anchor, color: color, room: (across ? l : b).round()),
  ));
}

class _ShapeReader {
  _ShapeReader(this.document, this.parts);

  final WoDocument document;
  final List<WoShapePart> parts;

  // Adds [element], a shape, group or picture of the size [w] x [h] (before
  // it is turned) whose middle is at [outer]. [fill] is that of its group.
  void add(XmlElement element, _ShapePlace outer, double w, double h, {XmlElement? fill}) {
    final XmlElement? xfrm = _xfrmOf(element);
    bool flag(String name) => const <String>{'1', 'true'}.contains(xfrm?.getAttribute(name));
    final _ShapePlace place =
        _placeIn(outer, 0, 0, rotation: _rotationOf(xfrm), flipH: flag('flipH'), flipV: flag('flipV'));
    switch (element.name.local) {
      case 'wsp':
        _shape(element, place, w, h, fill);
      case 'wgp' || 'grpSp':
        final XmlElement? own = element.childElements.where((XmlElement e) => e.name.local == 'grpSpPr').firstOrNull;
        _children(element, xfrm, place, w, h, _fillIn(own) == null || _fillIn(own)!.name.local == 'grpFill' ? fill : own);
      case 'wpc':
        _children(element, null, place, w, h, null);
      case 'pic':
        final WoPicture? picture = document._pictureOf(element, element);
        if (picture != null) parts.add(WoShapePart._(place, w, h, picture: picture._upright));
    }
  }

  // What is in a group: its places count in the units of `a:chExt`.
  void _children(XmlElement group, XmlElement? xfrm, _ShapePlace place, double w, double h, XmlElement? fill) {
    double number(String child, String name) => double.tryParse(_childNs(xfrm, _woNsA, child)?.getAttribute(name) ?? '') ?? 0;
    final double originX = number('chOff', 'x'), originY = number('chOff', 'y');
    final double wide = number('chExt', 'cx'), high = number('chExt', 'cy');
    final double sx = wide > 0 ? w / wide : 1 / _emuPerTwip, sy = high > 0 ? h / high : 1 / _emuPerTwip;
    for (XmlElement child in group.childElements) {
      if (child.name.local == 'AlternateContent') {
        final XmlElement? chosen = _childNs(child, woNsMc, 'Choice')?.childElements.firstOrNull;
        if (chosen == null) continue;
        child = chosen;
      }
      final XmlElement? own = _xfrmOf(child);
      if (own == null) continue;
      double value(String child, String name) => double.tryParse(_childNs(own, _woNsA, child)?.getAttribute(name) ?? '') ?? 0;
      final double wide = value('ext', 'cx'), high = value('ext', 'cy');
      // what lies on its side is stretched as it is seen
      final bool sideways = WoPicture._isSideways(_rotationOf(own));
      final double cw = wide * (sideways ? sy : sx), ch = high * (sideways ? sx : sy);
      final double x = (value('off', 'x') - originX + wide / 2) * sx, y = (value('off', 'y') - originY + high / 2) * sy;
      add(child, _placeIn(place, x - w / 2, y - h / 2), cw, ch, fill: fill);
    }
  }

  void _shape(XmlElement shape, _ShapePlace place, double w, double h, XmlElement? groupFill) {
    final XmlElement? properties = _childNs(shape, _nsShape, 'spPr');
    final XmlElement? style = _childNs(shape, _nsShape, 'style');
    final XmlElement? preset = _childNs(properties, _woNsA, 'prstGeom');
    final XmlElement? custom = _childNs(properties, _woNsA, 'custGeom');
    final Map<String, double> handles = <String, double>{
      for (final XmlElement gd in _childNs(preset, _woNsA, 'avLst')?.childElements ?? const <XmlElement>[])
        gd.getAttribute('name') ?? '': ?double.tryParse((gd.getAttribute('fmla') ?? '').replaceFirst('val ', '').trim()),
    };
    final _ShapeGeometry geometry = custom != null
        ? _customGeometry(custom, w, h)
        : _presetGeometry(preset?.getAttribute('prst') ?? 'rect', w, h, handles);

    XmlElement? filling = _fillIn(properties);
    if (filling?.name.local == 'grpFill') filling = _fillIn(groupFill);
    if (filling?.name.local == 'blipFill') {
      // (not cut to the outline)
      final WoPicture? picture = document._pictureOf(properties!, shape, fill: filling);
      if (picture != null) parts.add(WoShapePart._(place, w, h, picture: picture._upright));
    }
    final _ShapePaint paint = filling != null ? _paint(filling) : _styled(style, 'fillRef', 'fillStyleLst');
    String fill = 'fill="none"', defs = '';
    if (paint.gradient != null) {
      (defs, fill) = (_gradient(paint.gradient!, paint.base, w, h), 'fill="url(#g)"');
    } else if (paint.colour != null) {
      fill = 'fill="#${paint.colour!.rgb}"${paint.colour!.alpha < 1 ? ' fill-opacity="${_ShapePath._short(paint.colour!.alpha)}"' : ''}';
    }
    final _ShapeLine? line = _line(_childNs(properties, _woNsA, 'ln'), style);
    if (line != null || fill != 'fill="none"') {
      parts.add(WoShapePart._(place, w, h, svg: _shapeSvg(geometry, w, h, fill, line, defs: defs)));
    }

    final XmlElement? box = _childNs(shape, _nsShape, 'txbx');
    final XmlElement? content = box == null ? null : _childW(box, 'txbxContent');
    if (content == null) return;
    final XmlElement? body = _childNs(shape, _nsShape, 'bodyPr');
    double margin(String name, double usual) => (double.tryParse(body?.getAttribute(name) ?? '') ?? usual) / _emuPerTwip;
    final XmlElement? font = _childNs(style, _woNsA, 'fontRef');
    _addText(document, parts, content, place, w, h, geometry.text,
        l: margin('lIns', 91440), t: margin('tIns', 45720), r: margin('rIns', 91440), b: margin('bIns', 45720),
        anchor: body?.getAttribute('anchor') ?? 't',
        turned: switch (body?.getAttribute('vert')) { 'vert' || 'eaVert' => 90, 'vert270' => 270, _ => 0 },
        color: _colourIn(font, null)?.rgb);
  }

  static XmlElement? _fillIn(XmlElement? properties) => properties?.childElements
      .where((XmlElement e) => const <String>{'noFill', 'solidFill', 'gradFill', 'blipFill', 'pattFill', 'grpFill'}.contains(e.name.local))
      .firstOrNull;

  // ---- colours

  static const Map<String, String> _names = <String, String>{
    'bg1': 'background1', 'tx1': 'text1', 'bg2': 'background2', 'tx2': 'text2', //
  };

  // The colour among the children of [parent]; [base] is what `phClr` in a
  // theme stands for.
  _DrawnColour? _colourIn(XmlElement? parent, _DrawnColour? base) {
    for (final XmlElement e in parent?.childElements ?? const <XmlElement>[]) {
      final _DrawnColour? colour = _colour(e, base);
      if (colour != null) return colour;
    }
    return null;
  }

  _DrawnColour? _colour(XmlElement e, _DrawnColour? base) {
    final String value = e.getAttribute('val') ?? '';
    final WoFormats formats = document.formats;
    String? rgb;
    double alpha = 1;
    switch (e.name.local) {
      case 'srgbClr':
        rgb = value;
      case 'sysClr':
        rgb = e.getAttribute('lastClr') ?? (value == 'window' ? 'FFFFFF' : '000000');
      case 'prstClr':
        rgb = _namedColour(value);
      case 'scrgbClr':
        double part(String name) => (double.tryParse(e.getAttribute(name) ?? '') ?? 0) / 100000;
        rgb = <String>[
          for (final String c in const <String>['r', 'g', 'b'])
            (_gamma(part(c)).clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0'),
        ].join();
      case 'schemeClr' when value == 'phClr':
        rgb = base?.rgb;
        alpha = base?.alpha ?? 1;
      case 'schemeClr':
        final String name = _names[value] == null ? value : formats._themeNames[_names[value]] ?? value;
        rgb = formats._themeColours[name] ??
            const <String, String>{'dk1': '000000', 'lt1': 'FFFFFF', 'dk2': '44546A', 'lt2': 'E7E6E6'}[name];
    }
    if (rgb == null || int.tryParse(rgb, radix: 16) == null || rgb.length != 6) return null;
    for (final XmlElement change in e.childElements) {
      final double v = (double.tryParse(change.getAttribute('val') ?? '') ?? 100000) / 100000;
      switch (change.name.local) {
        case 'alpha':
          alpha = v.clamp(0.0, 1.0);
        case 'alphaMod':
          alpha = (alpha * v).clamp(0.0, 1.0);
        case 'tint':
          rgb = _mapChannels(rgb!, (double c) => _gamma(_linear(c) * v + 1 - v));
        case 'shade':
          rgb = _mapChannels(rgb!, (double c) => _gamma(_linear(c) * v));
        case 'lumMod' || 'lumOff' || 'satMod':
          rgb = _changed(rgb!, change.name.local, v);
      }
    }
    return (rgb: rgb!.toUpperCase(), alpha: alpha);
  }

  static double _linear(double c) => c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();
  static double _gamma(double c) => c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055;

  // [rgb] with another lightness or saturation (HSL).
  static String _changed(String rgb, String what, double v) {
    final int value = int.parse(rgb, radix: 16);
    final List<double> c = <double>[for (final int s in const <int>[16, 8, 0]) ((value >> s) & 0xff) / 255];
    final double high = c.reduce(max), low = c.reduce(min);
    final double lightness = (high + low) / 2;
    final double saturation = high == low ? 0 : (high - low) / (1 - (2 * lightness - 1).abs());
    final double l = (what == 'lumMod' ? lightness * v : (what == 'lumOff' ? lightness + v : lightness)).clamp(0.0, 1.0);
    final double s = (what == 'satMod' ? saturation * v : saturation).clamp(0.0, 1.0);
    final double chroma = (1 - (2 * l - 1).abs()) * s;
    // (the hue stays: every channel keeps its place between the others)
    return _mapChannels(rgb, (double x) => high == low ? l : l - chroma / 2 + (x - low) / (high - low) * chroma);
  }

  // ---- fills and lines

  static const _ShapePaint _nothing = (colour: null, gradient: null, base: null);

  _ShapePaint _paint(XmlElement fill, [_DrawnColour? base]) => switch (fill.name.local) {
        'solidFill' => (colour: _colourIn(fill, base), gradient: null, base: null),
        'gradFill' when _stops(fill, base).length > 1 => (colour: null, gradient: fill, base: base),
        'gradFill' => (colour: _stops(fill, base).firstOrNull?.$1, gradient: null, base: null),
        'pattFill' => (colour: _colourIn(_childNs(fill, _woNsA, 'bgClr'), base), gradient: null, base: null),
        _ => _nothing,
      };

  // What the style of a shape names in the theme (`a:fillRef`, `a:lnRef`).
  (XmlElement?, _DrawnColour?) _ofTheme(XmlElement? style, String reference, String list) {
    final XmlElement? ref = _childNs(style, _woNsA, reference);
    final int index = _int(ref?.getAttribute('idx')) ?? 0;
    if (ref == null || index < 1) return (null, null);
    final String? part = document.package.partOfType(document.mainPart, woRelTheme);
    XmlElement? found;
    if (part != null && index < 1000) {
      for (final XmlElement e in document.package.xmlOf(part).rootElement.descendantElements) {
        if (e.name.local == list) found = e.childElements.elementAtOrNull(index - 1);
      }
    }
    return (found, _colourIn(ref, null));
  }

  _ShapePaint _styled(XmlElement? style, String reference, String list) {
    final (XmlElement? element, _DrawnColour? base) = _ofTheme(style, reference, list);
    return element == null ? (colour: base, gradient: null, base: null) : _paint(element, base);
  }

  _ShapeLine? _line(XmlElement? ln, XmlElement? style) {
    final (XmlElement? theme, _DrawnColour? base) = _ofTheme(style, 'lnRef', 'lnStyleLst');
    final XmlElement? own = _fillIn(ln);
    final XmlElement? filling = own ?? _fillIn(theme);
    final _ShapePaint paint = filling == null ? (colour: base, gradient: null, base: null) : _paint(filling, base);
    final _DrawnColour? colour = paint.colour ?? (paint.gradient == null ? null : _stops(paint.gradient!, paint.base).first.$1);
    if (colour == null) return null;
    final double width = (double.tryParse(ln?.getAttribute('w') ?? theme?.getAttribute('w') ?? '') ?? 9525) / _emuPerTwip;
    XmlElement? child(String name) => _childNs(ln, _woNsA, name) ?? _childNs(theme, _woNsA, name);
    ({String type, double width, double length})? end(String name) {
      final XmlElement? e = _childNs(ln, _woNsA, name);
      final String type = e?.getAttribute('type') ?? 'none';
      double size(String attribute) => switch (e?.getAttribute(attribute)) { 'sm' => 2, 'lg' => 5, _ => 3 };
      return type == 'none' ? null : (type: type, width: size('w'), length: size('len'));
    }

    final XmlElement? dashed = _childNs(ln, _woNsA, 'custDash');
    return (
      colour: colour,
      width: max(1, width),
      dashes: dashed == null
          ? _dashes[child('prstDash')?.getAttribute('val')] ?? _noDashes
          : <double>[
              for (final XmlElement ds in dashed.childElements) ...<double>[
                for (final String a in const <String>['d', 'sp'])
                  (double.tryParse((ds.getAttribute(a) ?? '').replaceAll('%', '')) ?? 100000) /
                      ((ds.getAttribute(a) ?? '').endsWith('%') ? 100 : 100000),
              ],
            ],
      cap: switch (ln?.getAttribute('cap') ?? theme?.getAttribute('cap')) { 'rnd' => 'round', 'sq' => 'square', _ => 'butt' },
      join: child('round') != null && _childNs(ln, _woNsA, 'miter') == null
          ? 'round'
          : (_childNs(ln, _woNsA, 'bevel') != null ? 'bevel' : 'miter'),
      head: end('headEnd'),
      tail: end('tailEnd'),
    );
  }

  List<(_DrawnColour, double)> _stops(XmlElement fill, _DrawnColour? base) => <(_DrawnColour, double)>[
        for (final XmlElement gs in _childNs(fill, _woNsA, 'gsLst')?.childElements ?? const <XmlElement>[])
          if (_colourIn(gs, base) case final _DrawnColour colour)
            (colour, (double.tryParse(gs.getAttribute('pos') ?? '') ?? 0) / 100000),
      ]..sort(((_DrawnColour, double) a, (_DrawnColour, double) b) => a.$2.compareTo(b.$2));

  String _gradient(XmlElement fill, _DrawnColour? base, double w, double h) {
    final XmlElement? path = _childNs(fill, _woNsA, 'path');
    if (path == null) {
      final XmlElement? lin = _childNs(fill, _woNsA, 'lin');
      return _linearGradient(_mixed(_stops(fill, base)), (double.tryParse(lin?.getAttribute('ang') ?? '') ?? 0) / 60000, w, h);
    }
    final XmlElement? to = _childNs(path, _woNsA, 'fillToRect');
    double side(String name) => (double.tryParse(to?.getAttribute(name) ?? '') ?? 0) / 100000;
    final double cx = (side('l') + 1 - side('r')) / 2, cy = (side('t') + 1 - side('b')) / 2;
    // a circle through the corners; one of rectangles ends at the sides
    final double reach = max(max(cx, 1 - cx), max(cy, 1 - cy));
    final double r = path.getAttribute('path') == 'circle' ? reach * sqrt2 : reach;
    return '<defs><radialGradient id="g" cx="${_part(cx)}" cy="${_part(cy)}" r="${_part(r)}">'
        '${_stopsSvg(_mixed(_stops(fill, base)))}</radialGradient></defs>';
  }

  static String _part(double v) => '${(v * 100000).round() / 100000}';
}

// [stops] with more of them in between: Word mixes the colours by their
// light (linear RGB), SVG by their values.
List<(_DrawnColour, double)> _mixed(List<(_DrawnColour, double)> stops) {
  const int steps = 8;
  List<double> light(String rgb) => <double>[
        for (int i = 0; i < 6; i += 2) _ShapeReader._linear(int.parse(rgb.substring(i, i + 2), radix: 16) / 255),
      ];
  final List<(_DrawnColour, double)> result = <(_DrawnColour, double)>[];
  for (int i = 0; i + 1 < stops.length; i++) {
    final (_DrawnColour a, double from) = stops[i];
    final (_DrawnColour b, double to) = stops[i + 1];
    result.add(stops[i]);
    if (a.rgb == b.rgb || from == to) continue;
    final List<double> la = light(a.rgb), lb = light(b.rgb);
    for (int k = 1; k < steps; k++) {
      final double t = k / steps;
      final String rgb = <String>[
        for (int c = 0; c < 3; c++)
          (_ShapeReader._gamma(la[c] + (lb[c] - la[c]) * t).clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0'),
      ].join().toUpperCase();
      result.add(((rgb: rgb, alpha: a.alpha + (b.alpha - a.alpha) * t), from + (to - from) * t));
    }
  }
  return result..add(stops.last);
}

String _stopsSvg(List<(_DrawnColour, double)> stops) => <String>[
      for (final (_DrawnColour colour, double at) in stops)
        '<stop offset="${_ShapeReader._part(at)}" stop-color="#${colour.rgb}"'
            '${colour.alpha < 1 ? ' stop-opacity="${_ShapePath._short(colour.alpha)}"' : ''}/>',
    ].join();

// From corner to corner in the direction of [angle].
String _linearGradient(List<(_DrawnColour, double)> stops, double angle, double w, double h) {
  final double x = cos(angle * pi / 180), y = sin(angle * pi / 180);
  final double half = (w * x.abs() + h * y.abs()) / 2;
  String at(double v) => _ShapePath._short(v);
  return '<defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="${at(w / 2 - x * half)}" y1="${at(h / 2 - y * half)}" '
      'x2="${at(w / 2 + x * half)}" y2="${at(h / 2 + y * half)}">${_stopsSvg(stops)}</linearGradient></defs>';
}

// The colour that DrawingML and VML call [name] (`red`, `dkBlue`) as
// `RRGGBB`, null for an unknown one.
String? _namedColour(String name) {
  final String plain = name.toLowerCase().replaceFirst(RegExp('^dk(?!.*khaki)'), 'dark').replaceFirst(RegExp('^lt'), 'light').replaceFirst(RegExp('^med(?!ium)'), 'medium');
  return const <String, String>{
    'black': '000000', 'white': 'FFFFFF', 'red': 'FF0000', 'green': '008000', 'blue': '0000FF', 'yellow': 'FFFF00', //
    'cyan': '00FFFF', 'aqua': '00FFFF', 'magenta': 'FF00FF', 'fuchsia': 'FF00FF', 'gray': '808080', 'grey': '808080',
    'silver': 'C0C0C0', 'maroon': '800000', 'olive': '808000', 'navy': '000080', 'purple': '800080', 'teal': '008080',
    'lime': '00FF00', 'orange': 'FFA500', 'pink': 'FFC0CB', 'brown': 'A52A2A', 'gold': 'FFD700', 'beige': 'F5F5DC',
    'darkblue': '00008B', 'darkgreen': '006400', 'darkred': '8B0000', 'darkgray': 'A9A9A9', 'darkorange': 'FF8C00',
    'lightblue': 'ADD8E6', 'lightgreen': '90EE90', 'lightgray': 'D3D3D3', 'lightyellow': 'FFFFE0', 'skyblue': '87CEEB',
    'steelblue': '4682B4', 'royalblue': '4169E1', 'forestgreen': '228B22', 'tomato': 'FF6347', 'salmon': 'FA8072',
    'violet': 'EE82EE', 'indigo': '4B0082', 'khaki': 'F0E68C', 'ivory': 'FFFFF0', 'tan': 'D2B48C', 'crimson': 'DC143C',
  }[plain];
}

// ---------------------------------------------------------------------- VML

// The presets of DrawingML by the numbers of VML (`o:spt`).
const Map<int, String> _vmlTypes = <int, String>{
  1: 'rect', 2: 'roundRect', 3: 'ellipse', 4: 'diamond', 5: 'triangle', 6: 'rtTriangle', 7: 'parallelogram', //
  9: 'hexagon', 10: 'octagon', 11: 'plus', 12: 'star5', 13: 'rightArrow', 15: 'homePlate', 16: 'cube', 20: 'line',
  21: 'plaque', 22: 'can', 23: 'donut', 32: 'straightConnector1', 33: 'bentConnector2', 34: 'bentConnector3',
  37: 'curvedConnector2', 38: 'curvedConnector3', 55: 'chevron', 56: 'pentagon', 57: 'noSmoking', 58: 'star8',
  59: 'star16', 60: 'star32', 61: 'wedgeRectCallout', 62: 'wedgeRoundRectCallout', 63: 'wedgeEllipseCallout',
  64: 'wave', 65: 'foldedCorner', 66: 'leftArrow', 67: 'downArrow', 68: 'upArrow', 69: 'leftRightArrow',
  70: 'upDownArrow', 71: 'irregularSeal1', 72: 'irregularSeal2', 73: 'lightningBolt', 74: 'heart', 76: 'quadArrow',
  84: 'bevel', 85: 'leftBracket', 86: 'rightBracket', 87: 'leftBrace', 88: 'rightBrace', 92: 'star24',
  96: 'smileyFace', 106: 'cloudCallout', 109: 'rect', 110: 'flowChartDecision', 111: 'flowChartInputOutput',
  112: 'flowChartPredefinedProcess', 113: 'flowChartInternalStorage', 114: 'flowChartDocument',
  115: 'flowChartMultidocument', 116: 'flowChartTerminator', 117: 'flowChartPreparation', 118: 'flowChartManualInput',
  119: 'flowChartManualOperation', 120: 'flowChartConnector', 121: 'flowChartPunchedCard',
  122: 'flowChartPunchedTape', 123: 'flowChartSummingJunction', 124: 'flowChartOr', 125: 'flowChartCollate',
  126: 'flowChartSort', 127: 'flowChartExtract', 128: 'flowChartMerge', 130: 'flowChartOnlineStorage',
  131: 'flowChartMagneticTape', 132: 'flowChartMagneticDisk', 133: 'flowChartMagneticDrum', 134: 'flowChartDisplay',
  135: 'flowChartDelay', 176: 'flowChartAlternateProcess', 177: 'flowChartOffpageConnector', 183: 'sun', 184: 'moon',
  185: 'bracketPair', 186: 'bracePair', 187: 'star4', 188: 'doubleWave', 202: 'rect',
};

// The preset of a VML shape; null if it has an outline of its own, which
// cannot be read.
String? _vmlPreset(XmlElement e) => switch (e.name.local) {
      'rect' => 'rect',
      'roundrect' => 'roundRect',
      'oval' => 'ellipse',
      'shape' => _vmlTypes[_int(RegExp(r'_t(\d+)$').firstMatch(e.getAttribute('type') ?? '')?.group(1))],
      _ => null,
    };

double _vmlRotation(String style) {
  final RegExpMatch? m = RegExp(r'(?:^|;)\s*rotation\s*:\s*(-?[0-9.]+)(fd)?').firstMatch(style);
  final double value = double.tryParse(m?.group(1) ?? '') ?? 0;
  // (`fd`: in 1/65536 degrees)
  return (m?.group(2) == null ? value : value / 65536) % 360;
}

class _VmlReader {
  _VmlReader(this.document, this.parts);

  final WoDocument document;
  final List<WoShapePart> parts;

  void add(XmlElement element, _ShapePlace outer, double w, double h) {
    final String style = element.getAttribute('style') ?? '';
    final String flip = RegExp(r'(?:^|;)\s*flip\s*:\s*([xy ]+)').firstMatch(style)?.group(1) ?? '';
    final _ShapePlace place = _placeIn(outer, 0, 0,
        rotation: _vmlRotation(style), flipH: flip.contains('x'), flipV: flip.contains('y'));
    if (element.name.local == 'group') {
      _group(element, place, w, h);
      return;
    }
    final XmlElement? image = _childNs(element, _nsVml, 'imagedata');
    if (image != null) {
      final String? part = document._imagePart(element, _attribute(image, 'id', woNsR)?.value);
      if (part != null) parts.add(WoShapePart._(place, w, h, picture: WoPicture._(part)));
      return;
    }
    final String? preset = _vmlPreset(element);
    if (preset == null) return;
    final Map<String, double> handles = <String, double>{};
    if (preset == 'roundRect') {
      final String size = element.getAttribute('arcsize') ?? '';
      final double? value = double.tryParse(size.replaceAll(RegExp('[f%]'), ''));
      if (value != null) handles['adj'] = value * (size.endsWith('f') ? 100000 / 65536 : (size.endsWith('%') ? 1000 : 100000));
    }
    final _ShapeGeometry geometry = _presetGeometry(preset, w, h, handles);

    bool on(String name) => !const <String>{'f', 'false', '0'}.contains(element.getAttribute(name));
    double opacity(XmlElement? e) {
      final String value = e?.getAttribute('opacity') ?? '1';
      return ((double.tryParse(value.replaceAll(RegExp('[f%]'), '')) ?? 1) / (value.endsWith('f') ? 65536 : (value.endsWith('%') ? 100 : 1)))
          .clamp(0.0, 1.0);
    }

    final XmlElement? filling = _childNs(element, _nsVml, 'fill');
    String fill = 'fill="none"', defs = '';
    if (on('filled') && !const <String>{'f', 'false'}.contains(filling?.getAttribute('on'))) {
      final _DrawnColour colour = (rgb: _colour(element.getAttribute('fillcolor')) ?? 'FFFFFF', alpha: opacity(filling));
      final String? second = (filling?.getAttribute('type') ?? '').startsWith('gradient') ? _colour(filling!.getAttribute('color2')) : null;
      if (second != null) {
        final double angle = double.tryParse(filling!.getAttribute('angle') ?? '') ?? 0;
        defs = _linearGradient(_mixed(<(_DrawnColour, double)>[((rgb: second, alpha: 1), 0), (colour, 1)]), 90 - angle, w, h);
        fill = 'fill="url(#g)"';
      } else {
        fill = 'fill="#${colour.rgb}"${colour.alpha < 1 ? ' fill-opacity="${_ShapePath._short(colour.alpha)}"' : ''}';
      }
    }
    final XmlElement? stroke = _childNs(element, _nsVml, 'stroke');
    _ShapeLine? line;
    if (on('stroked')) {
      ({String type, double width, double length})? end(String name) => switch (stroke?.getAttribute(name)) {
            null || 'none' => null,
            'block' => (type: 'triangle', width: 3, length: 3),
            'classic' => (type: 'stealth', width: 3, length: 3),
            'open' => (type: 'arrow', width: 3, length: 3),
            final String other => (type: other, width: 3, length: 3),
          };
      line = (
        colour: (rgb: _colour(element.getAttribute('strokecolor')) ?? '000000', alpha: opacity(stroke)),
        width: max(1, _length(element.getAttribute('strokeweight')) ?? 15),
        dashes: switch (stroke?.getAttribute('dashstyle')) {
          '1 1' => _dashes['sysDot']!,
          '3 1' => _dashes['sysDash']!,
          'longDash' => _dashes['lgDash']!,
          'longDashDot' => _dashes['lgDashDot']!,
          'longDashDotDot' => _dashes['lgDashDotDot']!,
          final String? other => _dashes[other] ?? _noDashes,
        },
        cap: switch (stroke?.getAttribute('endcap')) { 'round' => 'round', 'square' => 'square', _ => 'butt' },
        join: switch (stroke?.getAttribute('joinstyle')) { 'round' => 'round', 'bevel' => 'bevel', _ => 'miter' },
        head: end('startarrow'),
        tail: end('endarrow'),
      );
    }
    if (line != null || fill != 'fill="none"') {
      parts.add(WoShapePart._(place, w, h, svg: _shapeSvg(geometry, w, h, fill, line, defs: defs)));
    }

    final XmlElement? box = _childNs(element, _nsVml, 'textbox');
    final XmlElement? content = box == null ? null : _childW(box, 'txbxContent');
    if (content == null) return;
    final List<String> inset = (box!.getAttribute('inset') ?? '').split(',');
    double margin(int i, double usual) => (i < inset.length ? _length(inset[i]) : null) ?? usual;
    final String flow = box.getAttribute('style') ?? '';
    final String anchor = RegExp(r'v-text-anchor\s*:\s*(\w+)').firstMatch(style)?.group(1) ?? '';
    // (the text is not turned with the shape)
    _addText(document, parts, content, outer, w, h, geometry.text,
        l: margin(0, 144), t: margin(1, 72), r: margin(2, 144), b: margin(3, 72),
        anchor: anchor.startsWith('middle') ? 'ctr' : (anchor.startsWith('bottom') ? 'b' : 't'),
        turned: !flow.contains('layout-flow:vertical') ? 0 : (flow.contains('bottom-to-top') ? 270 : 90));
  }

  void _group(XmlElement group, _ShapePlace place, double w, double h) {
    (double, double) pair(String name, double usual) {
      final List<String> v = (group.getAttribute(name) ?? '').split(',');
      return (double.tryParse(v.first) ?? usual, double.tryParse(v.length > 1 ? v[1] : '') ?? usual);
    }

    final (double originX, double originY) = pair('coordorigin', 0);
    final (double wide, double high) = pair('coordsize', 1000);
    if (wide <= 0 || high <= 0) return;
    for (final XmlElement child in group.childElements) {
      final String style = child.getAttribute('style') ?? '';
      double? number(String name) =>
          double.tryParse(RegExp('(?:^|;)\\s*$name\\s*:\\s*(-?[0-9.]+)').firstMatch(style)?.group(1) ?? '');
      final double? cw = number('width'), ch = number('height');
      if (cw == null || ch == null) continue;
      final double x = ((number('left') ?? 0) - originX + cw / 2) * w / wide;
      final double y = ((number('top') ?? 0) - originY + ch / 2) * h / high;
      add(child, _placeIn(place, x - w / 2, y - h / 2), cw * w / wide, ch * h / high);
    }
  }

  // `#4472c4 [3204]`, `#f00`, `red`
  static String? _colour(String? text) {
    final String first = (text ?? '').trim().split(' ').first;
    if (!first.startsWith('#')) return _namedColour(first);
    final String hex = first.substring(1).toUpperCase();
    if (int.tryParse(hex, radix: 16) == null) return null;
    if (hex.length == 3) return hex.split('').map((String c) => '$c$c').join();
    return hex.length == 6 ? hex : null;
  }

  // A length like `7.2pt`; without a unit it is in EMU.
  static double? _length(String? text) {
    final RegExpMatch? m = RegExp(r'^\s*(-?[0-9.]+)\s*(pt|in|cm|mm|px)?\s*$').firstMatch(text ?? '');
    final double? value = double.tryParse(m?.group(1) ?? '');
    if (value == null) return null;
    return switch (m!.group(2)) {
      'pt' => value * 20,
      'in' => value * 1440,
      'cm' => value * 1440 / 2.54,
      'mm' => value * 144 / 2.54,
      'px' => value * 15,
      _ => value / _emuPerTwip,
    };
  }
}
