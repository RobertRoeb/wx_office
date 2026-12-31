part of '../wo_drawing.dart';

/// A change of a drawing, applied with [WoDrawingHistory.apply].
///
/// | Edit | Does |
/// | --- | --- |
/// | [WoInsertElements] | puts new elements into the drawing |
/// | [WoDeleteElements] | takes elements out |
/// | [WoTransformElements] | moves, resizes, turns |
/// | [WoSetStyle] | fill, stroke and other properties |
/// | [WoSetAttributes] | attributes: the points of a path, the size of a rectangle |
/// | [WoSetGradient] | fills with a gradient |
/// | [WoOrderElements] | to the front, to the back |
/// | [WoGroupElements], [WoUngroupElements] | groups |
/// | [WoAlignElements], [WoDistributeElements] | line up, equal gaps |
/// | [WoSetText] | the content of a text |
/// | [WoResizeDrawing] | the size of the drawing |
/// | [WoDrawingEditGroup] | several edits as one step |
///
/// Elements that are not in the drawing (any more) are left out.
sealed class WoDrawingEdit {
  const WoDrawingEdit();

  void _apply(_Change change);
}

/// Puts [elements], which are in no drawing yet, into [parent], or into the root.
///
/// An `id` that is already in the drawing gets another name, also where the new elements
/// refer to it, so that a copy can be inserted.
final class WoInsertElements extends WoDrawingEdit {
  /// Creates the edit. The elements go before the element [before], in front of all others
  /// without it.
  const WoInsertElements(this.elements, {this.parent, this.before});

  final List<WoDrawingElement> elements;
  final WoDrawingElement? parent;
  final WoDrawingElement? before;

  @override
  void _apply(_Change change) {
    final WoDrawing drawing = change.drawing;
    final WoDrawingElement parent = this.parent ?? drawing.root;
    if (!drawing.contains(parent)) return;
    final List<WoDrawingElement> added = <WoDrawingElement>[
      for (final WoDrawingElement e in elements)
        if (e.parent == null && !drawing.contains(e)) e,
    ];
    if (added.isEmpty) return;
    _renameIds(change, added);

    // on lines of their own, as far in as the others
    final List<WoDrawingNode> children = List<WoDrawingNode>.of(parent._state.children);
    final int depth = _depthOf(parent) + 1;
    int at = before == null ? -1 : children.indexWhere((WoDrawingNode n) => identical(n, before));
    if (at < 0) {
      at = children.length;
      if (at > 0 && _isSpace(children[at - 1])) at--;
    } else if (at > 0 && _isSpace(children[at - 1])) {
      at--;
    }
    final bool hasEnd = children.isNotEmpty;
    children.insertAll(at, <WoDrawingNode>[
      for (final WoDrawingElement e in added) ...<WoDrawingNode>[WoDrawingContent('\n${'  ' * depth}'), e],
      if (!hasEnd) WoDrawingContent('\n${'  ' * (depth - 1)}'),
    ]);
    change.set(parent, children: children);
  }

  static int _depthOf(WoDrawingElement e) => e.parent == null ? 0 : _depthOf(e.parent!) + 1;

  static void _renameIds(_Change change, List<WoDrawingElement> added) {
    final Set<String> taken = change.drawing._byId.keys.toSet();
    final Map<String, String> renamed = <String, String>{};
    final List<WoDrawingElement> all = <WoDrawingElement>[for (final WoDrawingElement e in added) ...e._all];
    for (final WoDrawingElement e in all) {
      final String? id = e.id;
      if (id == null || taken.add(id)) continue;
      int number = 2;
      while (!taken.add('$id-$number')) {
        number++;
      }
      renamed[id] = '$id-$number';
      change.set(e, attributes: <String, String>{...e._state.attributes, 'id': renamed[id]!});
    }
    if (renamed.isEmpty) return;
    for (final WoDrawingElement e in all) {
      final Map<String, String> attributes = e._state.attributes.map((String key, String value) {
        String result = value;
        if (key == 'href' || key == 'xlink:href') {
          final String? id = value.startsWith('#') ? renamed[value.substring(1)] : null;
          if (id != null) result = '#$id';
        } else if (value.contains('url(')) {
          result = value.replaceAllMapped(RegExp(r'''url\(\s*["']?#([^"')]*)["']?\s*\)'''),
              (Match m) => renamed.containsKey(m[1]) ? 'url(#${renamed[m[1]]})' : m[0]!);
        }
        return MapEntry<String, String>(key, result);
      });
      if (attributes.entries.any((MapEntry<String, String> a) => e._state.attributes[a.key] != a.value)) {
        change.set(e, attributes: attributes);
      }
    }
  }
}

bool _isSpace(WoDrawingNode node) => node is WoDrawingContent && node.text != null && node.text!.trim().isEmpty;

/// Takes [elements] out of the drawing. What they refer to stays, for others may too.
final class WoDeleteElements extends WoDrawingEdit {
  /// Creates the edit.
  const WoDeleteElements(this.elements);

  final List<WoDrawingElement> elements;

  @override
  void _apply(_Change change) {
    for (final WoDrawingElement e in elements) {
      final WoDrawingElement? parent = e.parent;
      if (parent == null || !change.drawing.contains(e)) continue;
      final List<WoDrawingNode> children = List<WoDrawingNode>.of(parent._state.children);
      final int at = children.indexWhere((WoDrawingNode n) => identical(n, e));
      children.removeAt(at);
      if (at > 0 && _isSpace(children[at - 1])) children.removeAt(at - 1);
      change.set(parent, children: children);
    }
  }
}

/// Applies [matrix] to [elements], in the coordinates of the drawing: moves, resizes or turns
/// them.
///
/// The numbers of the shapes change where that is possible, so that lines keep their width
/// and round corners their radius. Otherwise (turned, a text or picture that is resized,
/// a gradient or clip path in the coordinates of the element) it goes into the attribute
/// `transform`.
///
/// ```dart
/// history.apply(WoTransformElements(selected, WoDrawingMatrix.translation(10, 0)));
/// history.apply(WoTransformElements(selected, WoDrawingMatrix.rotation(45, cx: 100, cy: 80)));
/// ```
final class WoTransformElements extends WoDrawingEdit {
  /// Creates the edit; nothing happens if [matrix] has no inverse.
  const WoTransformElements(this.elements, this.matrix);

  final List<WoDrawingElement> elements;
  final WoDrawingMatrix matrix;

  @override
  void _apply(_Change change) {
    if (matrix.inverse == null || matrix.isIdentity) return;
    final WoDrawing drawing = change.drawing;
    final Set<WoDrawingElement> all = HashSet<WoDrawingElement>.identity()..addAll(elements);
    for (final WoDrawingElement e in all) {
      if (e.parent == null || !drawing.contains(e)) continue;
      // moved with its group already
      bool isInside = false;
      for (WoDrawingElement? up = e.parent; up != null; up = up.parent) {
        isInside = isInside || all.contains(up);
      }
      if (!isInside) _transform(change, e, drawing.matrixOf(e.parent!), matrix);
    }
  }

  // [outer]: from the coordinates [e] is in to those of [matrix]
  static void _transform(_Change change, WoDrawingElement e, WoDrawingMatrix outer, WoDrawingMatrix matrix) {
    final WoDrawing drawing = change.drawing;
    final WoDrawingMatrix own = drawing._ownMatrix(e);
    final WoDrawingMatrix? outerBack = outer.inverse, ownBack = own.inverse;
    if (outerBack == null || ownBack == null) return;
    final WoDrawingMatrix here = outerBack.times(matrix).times(outer);
    final WoDrawingMatrix inside = ownBack.times(here).times(own);

    if (inside._isUpright && !_hasOwnCoordinates(drawing, e)) {
      if (e.kind == WoDrawingKind.group && e.name != 'svg') {
        final List<WoDrawingElement> children = e.elements.toList();
        // (what a "use" shows from inside the group would move with it and by itself)
        if (children.every((WoDrawingElement c) => c.kind != WoDrawingKind.other) &&
            !e._all.skip(1).any(drawing._usedElements.contains)) {
          final WoDrawingMatrix next = outer.times(own);
          for (final WoDrawingElement child in children) {
            if (child.kind != WoDrawingKind.definition) _transform(change, child, next, matrix);
          }
          return;
        }
      } else {
        final Map<String, String>? changed = _changed(change, e, inside);
        if (changed != null) {
          change.set(e, attributes: <String, String>{...e._state.attributes, ...changed});
          return;
        }
      }
    }
    final WoDrawingMatrix result = here.times(own);
    change.setProperty(e, 'transform', result.isIdentity ? null : result.toSvg());
  }

  // Whether something belongs to the element that is in its coordinates and would stay
  // behind if only its numbers changed.
  static bool _hasOwnCoordinates(WoDrawing drawing, WoDrawingElement e) {
    for (final String property in const <String>['clip-path', 'mask', 'filter']) {
      if (drawing.propertyOf(e, property)?.contains('url(') ?? false) return true;
    }
    if (e.kind == WoDrawingKind.group) return false;
    final WoDrawingStyle style = drawing.styleOf(e);
    return <WoDrawingPaint>[style.fill, style.stroke]
        .any((WoDrawingPaint p) => p is WoOtherPaint || p is WoGradientPaint && !p.ofBounds);
  }

  // The attributes after [m], which only scales and moves; null if they cannot tell it.
  static Map<String, String>? _changed(_Change change, WoDrawingElement e, WoDrawingMatrix m) {
    double? value(String name, [String initial = '0']) {
      final String text = e.attributes[name] ?? initial;
      return RegExp(r'%|e[mx]', caseSensitive: false).hasMatch(text) ? null : _length(text);
    }

    // the new ones of two that belong together, null if one is relative
    Map<String, String>? position(String x, String y) {
      final double? px = value(x), py = value(y);
      if (px == null || py == null) return null;
      final WoDrawingPoint p = m.apply(px, py);
      return <String, String>{x: _format(p.x), y: _format(p.y)};
    }

    final bool isMove = (m.a - 1).abs() < 1e-9 && (m.d - 1).abs() < 1e-9;
    switch (e.name) {
      case 'rect' || 'image' || 'svg' || 'use':
        final double? x = value('x'), y = value('y');
        if (x == null || y == null) return null;
        if (isMove) return position('x', 'y');
        final double? width = value('width', ''), height = value('height', '');
        if (e.name == 'use' || width == null || height == null) return null;
        // a picture that is turned over or that keeps its proportions
        if (e.name != 'rect' && (m.a < 0 || m.d < 0 || (m.a - m.d).abs() > 1e-6 * m.a && !_isStretched(e))) return null;
        final WoDrawingPoint p = m.apply(x, y), q = m.apply(x + width, y + height);
        final WoDrawingRect r = WoDrawingRect.fromCorners(p.x, p.y, q.x, q.y);
        return <String, String>{
          'x': _format(r.left), 'y': _format(r.top), 'width': _format(r.width), 'height': _format(r.height), //
        };
      case 'circle':
        final double? r = value('r');
        if (r == null || (m.a.abs() - m.d.abs()).abs() > 1e-6 * m.a.abs()) return null;
        return position('cx', 'cy')?..addAll(<String, String>{'r': _format(r * m.a.abs())});
      case 'ellipse':
        final double? rx = value('rx', ''), ry = value('ry', '');
        if (isMove) return position('cx', 'cy');
        if (rx == null || ry == null) return null;
        return position('cx', 'cy')
          ?..addAll(<String, String>{'rx': _format(rx * m.a.abs()), 'ry': _format(ry * m.d.abs())});
      case 'line':
        final Map<String, String>? from = position('x1', 'y1'), to = position('x2', 'y2');
        return from == null || to == null ? null : <String, String>{...from, ...to};
      case 'polyline' || 'polygon':
        return <String, String>{
          'points':
              WoDrawing._pointsOf(e).map((WoDrawingPoint p) => _pair(m.apply(p.x, p.y))).join(' '),
        };
      case 'path':
        return <String, String>{'d': WoDrawingPath.parse(e.attributes['d'] ?? '').transformed(m).toSvg()};
      case 'text':
        return isMove ? _movedText(change, e, m) : null;
      default:
        return null;
    }
  }

  static bool _isStretched(WoDrawingElement e) =>
      e.name == 'image' && (e.attributes['preserveAspectRatio'] ?? '').trim() == 'none';

  // Moves the lines in the text too, which have positions of their own.
  static Map<String, String>? _movedText(_Change change, WoDrawingElement text, WoDrawingMatrix m) {
    final Map<WoDrawingElement, Map<String, String>> moved = HashMap<WoDrawingElement, Map<String, String>>.identity();
    for (final WoDrawingElement e in text._all) {
      final Map<String, String> changed = <String, String>{};
      for (final (String name, double by) in <(String, double)>[('x', m.e), ('y', m.f)]) {
        final String? value = e.attributes[name] ?? (identical(e, text) ? '0' : null);
        if (value == null) continue;
        final List<double>? numbers = _numbers(value);
        if (numbers == null || numbers.isEmpty) return null;
        changed[name] = numbers.map((double v) => _format(v + by)).join(' ');
      }
      moved[e] = changed;
    }
    moved.forEach((WoDrawingElement e, Map<String, String> changed) {
      if (!identical(e, text) && changed.isNotEmpty) {
        change.set(e, attributes: <String, String>{...e._state.attributes, ...changed});
      }
    });
    return moved[text];
  }
}

/// Sets properties like `fill`, `stroke-width` or `font-size` of [elements]; the value null
/// takes one away.
///
/// In a group every shape gets those that are inherited, whatever it had before;
/// others like `opacity` are for the group itself.
///
/// ```dart
/// history.apply(WoSetStyle.fill(selected, const WoColour(61, 125, 202)));
/// history.apply(WoSetStyle(selected, <String, String?>{'stroke-width': '3', 'stroke-dasharray': '6 3'}));
/// ```
final class WoSetStyle extends WoDrawingEdit {
  /// Creates the edit.
  const WoSetStyle(this.elements, this.properties);

  /// The inside in one [colour], with its opacity; null for none.
  WoSetStyle.fill(List<WoDrawingElement> elements, WoColour? colour) : this(elements, _colour('fill', colour));

  /// The outline in one [colour], with its opacity; null for none.
  WoSetStyle.stroke(List<WoDrawingElement> elements, WoColour? colour) : this(elements, _colour('stroke', colour));

  final List<WoDrawingElement> elements;
  final Map<String, String?> properties;

  static Map<String, String?> _colour(String property, WoColour? colour) => <String, String?>{
        property: colour == null ? 'none' : woCssColour(colour),
        if (colour != null)
          '$property-opacity': colour.alpha == 255 ? null : _format((colour.alpha / 255 * 1000).round() / 1000),
      };

  @override
  void _apply(_Change change) {
    for (final WoDrawingElement e in elements) {
      if (change.drawing.contains(e)) properties.forEach((String name, String? value) => _set(change, e, name, value));
    }
    if (properties.containsKey('fill')) WoSetGradient._removeUnused(change);
  }

  static void _set(_Change change, WoDrawingElement e, String name, String? value) {
    final bool isGroup = e.kind == WoDrawingKind.group;
    if (isGroup && _inherited.contains(name)) {
      for (final WoDrawingElement child in e.elements.toList()) {
        if (child.kind != WoDrawingKind.definition) _set(change, child, name, value);
      }
      return;
    }
    if (e.kind == WoDrawingKind.text) {
      // its pieces follow the whole
      for (final WoDrawingElement piece in e._all.skip(1).toList()) {
        if (_inherited.contains(name)) change.setProperty(piece, name, null);
      }
    }
    // with an opacity inherited from a group, taking it away does not make it opaque
    final bool isOpacity = name.endsWith('-opacity') && value == null;
    change.setProperty(e, name, value);
    if (isOpacity) {
      final WoDrawingStyle style = change.drawing.styleOf(e);
      if ((name == 'fill-opacity' ? style.fillOpacity : style.strokeOpacity) != 1) {
        change.setProperty(e, name, '1');
      }
    }
  }
}

/// Sets attributes of [element] as they are written in the file, or takes them away (null).
final class WoSetAttributes extends WoDrawingEdit {
  /// Creates the edit.
  const WoSetAttributes(this.element, this.attributes);

  /// Gives a `path` another outline, in its own coordinates.
  WoSetAttributes.path(WoDrawingElement element, WoDrawingPath path)
      : this(element, <String, String?>{'d': path.toSvg()});

  final WoDrawingElement element;
  final Map<String, String?> attributes;

  @override
  void _apply(_Change change) {
    if (!change.drawing.contains(element)) return;
    final Map<String, String> result = Map<String, String>.of(element._state.attributes);
    attributes.forEach((String name, String? value) {
      if (value == null) {
        result.remove(name);
      } else {
        result[name] = value;
      }
    });
    change.set(element, attributes: result);
  }
}

/// Gives a `text` other characters; `\n` begins a new line. Its pieces with formatting of their
/// own are lost.
final class WoSetText extends WoDrawingEdit {
  /// Creates the edit.
  const WoSetText(this.element, this.text);

  final WoDrawingElement element;
  final String text;

  @override
  void _apply(_Change change) {
    final WoDrawing drawing = change.drawing;
    if (element.kind != WoDrawingKind.text || !drawing.contains(element)) return;
    final double fontSize = drawing.styleOf(element).fontSize;
    double first(String name, double whole) =>
        _length(element.attributes[name]?.trim().split(RegExp(r'[\s,]+')).first, whole: whole, fontSize: fontSize) ?? 0;
    final _State state = WoDrawingElement._textState(element._state, text, first('x', drawing.viewBox.width),
        first('y', drawing.viewBox.height), fontSize);
    change.set(element, attributes: state.attributes, children: state.children);
  }
}

/// Changes the size of the drawing to [width] x [height] CSS pixels. Without [scale] the elements
/// keep their size, and there is more or less room to the right and below; with it they grow with
/// the drawing.
final class WoResizeDrawing extends WoDrawingEdit {
  /// Creates the edit; both are more than 0.
  const WoResizeDrawing(this.width, this.height, {this.scale = false});

  final double width;
  final double height;
  final bool scale;

  @override
  void _apply(_Change change) {
    if (!(width > 0 && height > 0)) return;
    final WoDrawing drawing = change.drawing;
    final WoDrawingRect box = drawing.viewBox;
    final double w = scale ? box.width : box.width * width / drawing.width;
    final double h = scale ? box.height : box.height * height / drawing.height;
    change.set(drawing.root, attributes: <String, String>{
      ...drawing.root._state.attributes,
      'width': _format(width),
      'height': _format(height),
      'viewBox': <double>[box.left, box.top, w, h].map(_format).join(' '),
    });
  }
}

/// Several edits as one step, applied in their order.
final class WoDrawingEditGroup extends WoDrawingEdit {
  /// Creates the edit.
  const WoDrawingEditGroup(this.edits);

  final List<WoDrawingEdit> edits;

  @override
  void _apply(_Change change) {
    for (final WoDrawingEdit edit in edits) {
      edit._apply(change);
    }
  }
}

// What an edit has changed: the states of the elements before it.
class _Change {
  _Change(this.drawing);

  final WoDrawing drawing;
  Map<WoDrawingElement, _State> _states = LinkedHashMap<WoDrawingElement, _State>.identity();

  bool get isEmpty => _states.isEmpty;

  void set(WoDrawingElement e, {Map<String, String>? attributes, List<WoDrawingNode>? children}) {
    final _State state = e._state;
    if (children == null && attributes != null && _isSame(attributes, state.attributes)) return;
    _states.putIfAbsent(e, () => state);
    if (children != null) e._release();
    e._state = _State(state.name, attributes ?? state.attributes, children ?? state.children);
    if (children != null) e._adopt();
    // the numbers of a shape leave what is known of the tree as it is
    drawing._forget(
        ofTree: children != null ||
            const <String>['id', 'href', 'xlink:href']
                .any((String name) => state.attributes[name] != e._state.attributes[name]));
  }

  static bool _isSame(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length && a.entries.every((MapEntry<String, String> e) => b[e.key] == e.value);

  /// Sets a property where the element has it, so that it counts: "style" and style
  /// sheets are stronger than an attribute.
  void setProperty(WoDrawingElement e, String name, String? value) {
    final Map<String, String> attributes = Map<String, String>.of(e._state.attributes);
    final Map<String, String> style = _declarations(attributes['style'] ?? '');
    final bool inSheet = drawing._fromSheet(e, name) != null;
    if (value != null && (inSheet || style.containsKey(name))) {
      style[name] = value;
      attributes['style'] = _written(style);
      set(e, attributes: attributes);
      return;
    }
    if (style.remove(name) != null) {
      if (style.isEmpty) {
        attributes.remove('style');
      } else {
        attributes['style'] = _written(style);
      }
    }
    if (value == null) {
      attributes.remove(name);
    } else {
      attributes[name] = value;
    }
    set(e, attributes: attributes);
  }

  static String _written(Map<String, String> style) =>
      style.entries.map((MapEntry<String, String> d) => '${d.key}:${d.value}').join(';');

  /// Puts the states back; afterwards this has those from before, for the way back.
  void swap() {
    final Map<WoDrawingElement, _State> others = LinkedHashMap<WoDrawingElement, _State>.identity();
    for (final WoDrawingElement e in _states.keys) {
      others[e] = e._state;
      e._release();
    }
    _states.forEach((WoDrawingElement e, _State state) => e._state = state);
    for (final WoDrawingElement e in _states.keys) {
      e._adopt();
    }
    _states = others;
    drawing._forget();
  }
}
