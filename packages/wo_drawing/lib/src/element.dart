part of '../wo_drawing.dart';

/// A part of the tree of a drawing: an element, or characters and comments
/// between them.
sealed class WoDrawingNode {
  WoDrawingNode();

  WoDrawingElement? _parent;

  /// The element it is in; null for the root and for what is in no drawing.
  WoDrawingElement? get parent => _parent;

  /// A copy with all that is in it, in no drawing.
  WoDrawingNode copy();

  void _write(StringBuffer out, String prefix);
}

/// Characters, a comment or anything else that is no element.
final class WoDrawingContent extends WoDrawingNode {
  /// Creates characters.
  WoDrawingContent(String text) : this._(text, _escape(text));

  WoDrawingContent._(this.text, this._xml);

  /// The characters; null for a comment and the like.
  final String? text;

  final String _xml;

  @override
  WoDrawingContent copy() => WoDrawingContent._(text, _xml);

  @override
  void _write(StringBuffer out, String prefix) => out.write(_xml);

  static String _escape(String s, {bool inAttribute = false}) {
    String result = s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    if (inAttribute) {
      result = result
          .replaceAll('"', '&quot;')
          .replaceAll('\n', '&#10;')
          .replaceAll('\t', '&#9;');
    }
    return result.replaceAll('\r', '&#13;');
  }
}

/// What an element is for the user.
enum WoDrawingKind {
  /// Has other elements in it: `g`, `a`, `svg`, `switch`.
  group,

  /// `path`, `rect`, `circle`, `ellipse`, `line`, `polyline`, `polygon`.
  shape,

  /// `text`
  text,

  /// `image`
  image,

  /// Shows another element: `use`.
  use,

  /// Is not shown where it is: definitions, titles, style sheets.
  definition,

  /// Unknown, or not supported; it is kept.
  other,
}

/// An element of a drawing. It stays the same object as long as it is in the drawing, also
/// after undoing.
///
/// Only edits change an element, see [WoDrawingEdit]. New ones are made with
/// [WoDrawingElement.rectangle] and the like and put into the drawing with
/// [WoInsertElements].
final class WoDrawingElement extends WoDrawingNode {
  /// Creates an element of SVG with the [name], for what the other constructors do not make.
  WoDrawingElement(String name, {Map<String, String> attributes = const <String, String>{}, List<WoDrawingNode> children = const <WoDrawingNode>[]})
      : this._(null, _State(name, Map<String, String>.of(attributes), List<WoDrawingNode>.of(children)));

  WoDrawingElement._(this._qualified, this._state) {
    _adopt();
  }

  /// A rectangle, with round corners if [radius] is not 0. [style] has properties like
  /// `fill`, `stroke` and `stroke-width`, here and below.
  factory WoDrawingElement.rectangle(double x, double y, double width, double height,
          {double radius = 0, Map<String, String> style = const <String, String>{}}) =>
      WoDrawingElement('rect', attributes: <String, String>{
        ..._values(<String, double>{
          'x': x, 'y': y, 'width': width, 'height': height,
          if (radius > 0) 'rx': radius, //
        }),
        ...style,
      });

  /// An ellipse around ([cx], [cy]).
  factory WoDrawingElement.ellipse(double cx, double cy, double rx, double ry,
          {Map<String, String> style = const <String, String>{}}) =>
      WoDrawingElement('ellipse',
          attributes: <String, String>{..._values(<String, double>{'cx': cx, 'cy': cy, 'rx': rx, 'ry': ry}), ...style});

  /// A straight line.
  factory WoDrawingElement.line(double x1, double y1, double x2, double y2,
          {Map<String, String> style = const <String, String>{'stroke': '#000000'}}) =>
      WoDrawingElement('line',
          attributes: <String, String>{..._values(<String, double>{'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2}), ...style});

  /// A shape with straight sides, or a line with corners if it is not [closed].
  factory WoDrawingElement.polygon(List<WoDrawingPoint> points,
          {bool closed = true, Map<String, String> style = const <String, String>{}}) =>
      WoDrawingElement(closed ? 'polygon' : 'polyline',
          attributes: <String, String>{'points': points.map(_pair).join(' '), ...style});

  /// Any shape.
  factory WoDrawingElement.path(WoDrawingPath path, {Map<String, String> style = const <String, String>{}}) =>
      WoDrawingElement('path', attributes: <String, String>{'d': path.toSvg(), ...style});

  /// A text whose first base line begins at ([x], [y]); `\n` begins a new line.
  /// [fontSize] is in units of the drawing.
  factory WoDrawingElement.text(double x, double y, String text,
      {double fontSize = 16, Map<String, String> style = const <String, String>{}}) {
    final Map<String, String> attributes = <String, String>{
      ..._values(<String, double>{'x': x, 'y': y, 'font-size': fontSize}),
      ...style,
    };
    final _State state = _textState(_State('text', attributes, const <WoDrawingNode>[]), text, x, y, fontSize);
    return WoDrawingElement._(null, state);
  }

  /// Elements that belong together.
  factory WoDrawingElement.group(List<WoDrawingElement> elements,
          {Map<String, String> style = const <String, String>{}}) =>
      WoDrawingElement('g', attributes: style, children: elements);

  static Map<String, String> _values(Map<String, double> values) =>
      values.map((String key, double value) => MapEntry<String, String>(key, _format(value)));

  // [state] with [text] as its content, a line each at x and below y
  static _State _textState(_State state, String text, double x, double y, double fontSize) {
    final List<String> lines = text.replaceAll('\r\n', '\n').split('\n');
    final Map<String, String> attributes = Map<String, String>.of(state.attributes);
    // (otherwise spaces in a row become one)
    if (RegExp(r'^ |  | $', multiLine: true).hasMatch(text)) {
      attributes['xml:space'] = 'preserve';
    } else {
      attributes.remove('xml:space');
    }
    return _State(state.name, attributes, <WoDrawingNode>[
      if (lines.length == 1)
        WoDrawingContent(text)
      else
        for (int i = 0; i < lines.length; i++)
          WoDrawingElement('tspan',
              attributes: _values(<String, double>{'x': x, 'y': y + i * _lineHeight * fontSize}),
              children: <WoDrawingNode>[if (lines[i].isNotEmpty) WoDrawingContent(lines[i])]),
    ]);
  }

  static const double _lineHeight = 1.2;

  // the name as it was read, if it is no element of SVG or has a prefix
  final String? _qualified;
  _State _state;

  void _adopt() {
    for (final WoDrawingNode child in _state.children) {
      child._parent = this;
    }
  }

  void _release() {
    for (final WoDrawingNode child in _state.children) {
      if (identical(child._parent, this)) child._parent = null;
    }
  }

  /// The name without prefix, e.g. `rect`; with it if the element is not one of SVG.
  String get name => _state.name;

  /// The attributes as they are in the file, in their order. How the element looks is
  /// [WoDrawing.styleOf].
  Map<String, String> get attributes => UnmodifiableMapView<String, String>(_state.attributes);

  /// All that is in it.
  List<WoDrawingNode> get children => UnmodifiableListView<WoDrawingNode>(_state.children);

  /// The elements in it.
  Iterable<WoDrawingElement> get elements => _state.children.whereType<WoDrawingElement>();

  /// The attribute `id`.
  String? get id => _state.attributes['id'];

  /// What it is.
  WoDrawingKind get kind => _kinds[name] ?? WoDrawingKind.other;

  /// The text of a `text` element, with `\n` between its lines. Spaces are as in the file.
  String get text {
    final StringBuffer out = StringBuffer();
    void add(WoDrawingElement e, {required bool isFirst}) {
      if (!isFirst && e.name == 'tspan' && e.attributes.containsKey('x') && out.isNotEmpty) out.write('\n');
      for (final WoDrawingNode child in e._state.children) {
        if (child is WoDrawingContent) {
          out.write(child.text ?? '');
        } else if (child is WoDrawingElement && (child.name == 'tspan' || child.name == 'a')) {
          add(child, isFirst: false);
        }
      }
    }

    add(this, isFirst: true);
    return out.toString();
  }

  @override
  WoDrawingElement copy() => WoDrawingElement._(
      _qualified,
      _State(name, Map<String, String>.of(_state.attributes),
          <WoDrawingNode>[for (final WoDrawingNode child in _state.children) child.copy()]));

  // all below it, itself first
  Iterable<WoDrawingElement> get _all sync* {
    yield this;
    for (final WoDrawingElement e in elements) {
      yield* e._all;
    }
  }

  @override
  void _write(StringBuffer out, String prefix) {
    final String tag = _qualified ?? '$prefix$name';
    out.write('<$tag');
    _state.attributes.forEach((String key, String value) {
      out.write(' $key="${WoDrawingContent._escape(value, inAttribute: true)}"');
    });
    if (_state.children.isEmpty) {
      out.write('/>');
      return;
    }
    out.write('>');
    for (final WoDrawingNode child in _state.children) {
      child._write(out, prefix);
    }
    out.write('</$tag>');
  }

  @override
  String toString() {
    final StringBuffer out = StringBuffer();
    _write(out, '');
    return out.toString();
  }
}

const Map<String, WoDrawingKind> _kinds = <String, WoDrawingKind>{
  'svg': WoDrawingKind.group, 'g': WoDrawingKind.group, 'a': WoDrawingKind.group, 'switch': WoDrawingKind.group,
  'path': WoDrawingKind.shape, 'rect': WoDrawingKind.shape, 'circle': WoDrawingKind.shape,
  'ellipse': WoDrawingKind.shape, 'line': WoDrawingKind.shape, 'polyline': WoDrawingKind.shape,
  'polygon': WoDrawingKind.shape, 'text': WoDrawingKind.text, 'image': WoDrawingKind.image, 'use': WoDrawingKind.use,
  'defs': WoDrawingKind.definition, 'symbol': WoDrawingKind.definition, 'linearGradient': WoDrawingKind.definition,
  'radialGradient': WoDrawingKind.definition, 'pattern': WoDrawingKind.definition,
  'clipPath': WoDrawingKind.definition, 'mask': WoDrawingKind.definition, 'marker': WoDrawingKind.definition,
  'filter': WoDrawingKind.definition, 'style': WoDrawingKind.definition, 'title': WoDrawingKind.definition,
  'desc': WoDrawingKind.definition, 'metadata': WoDrawingKind.definition, 'script': WoDrawingKind.definition, //
};

// What an edit can change of an element. The maps and lists are never changed
// themselves, so that a state can be kept for undo.
final class _State {
  _State(this.name, this.attributes, this.children);

  final String name;
  final Map<String, String> attributes;
  final List<WoDrawingNode> children;
}
