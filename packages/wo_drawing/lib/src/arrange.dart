part of '../wo_drawing.dart';

/// Where [WoOrderElements] puts elements.
enum WoDrawingOrder {
  /// Before or behind all others in their group.
  front,
  back,

  /// Before or behind the next one.
  forward,
  backward,
}

/// Moves [elements] to the front or to the back. They stay in their group and keep the order they
/// have among each other.
final class WoOrderElements extends WoDrawingEdit {
  /// Creates the edit.
  const WoOrderElements(this.elements, this.order);

  final List<WoDrawingElement> elements;
  final WoDrawingOrder order;

  @override
  void _apply(_Change change) {
    final Set<WoDrawingElement> moved = HashSet<WoDrawingElement>.identity()..addAll(elements);
    final Set<WoDrawingElement> parents = LinkedHashSet<WoDrawingElement>.identity()
      ..addAll(<WoDrawingElement>[
        for (final WoDrawingElement e in elements)
          if (e.parent != null && change.drawing.contains(e)) e.parent!,
      ]);
    for (final WoDrawingElement parent in parents) {
      final List<WoDrawingNode> children = List<WoDrawingNode>.of(parent._state.children);
      // only these change places; definitions, comments and spaces stay where they are
      final List<int> places = <int>[
        for (int i = 0; i < children.length; i++)
          if (children[i] case final WoDrawingElement e when e.kind != WoDrawingKind.definition) i,
      ];
      final List<WoDrawingNode> before = <WoDrawingNode>[for (final int i in places) children[i]];
      final List<WoDrawingNode> after = _ordered(before, moved.contains);
      bool isSame = true;
      for (int i = 0; i < places.length; i++) {
        isSame = isSame && identical(before[i], after[i]);
        children[places[i]] = after[i];
      }
      if (!isSame) change.set(parent, children: children);
    }
  }

  List<WoDrawingNode> _ordered(List<WoDrawingNode> nodes, bool Function(Object? node) isMoved) {
    final List<WoDrawingNode> result = List<WoDrawingNode>.of(nodes);
    void swap(int i, int j) {
      final WoDrawingNode n = result[i];
      result[i] = result[j];
      result[j] = n;
    }

    switch (order) {
      case WoDrawingOrder.front || WoDrawingOrder.back:
        final List<WoDrawingNode> moved = result.where(isMoved).toList();
        final List<WoDrawingNode> others = <WoDrawingNode>[
          for (final WoDrawingNode n in result)
            if (!isMoved(n)) n,
        ];
        return order == WoDrawingOrder.front
            ? <WoDrawingNode>[...others, ...moved]
            : <WoDrawingNode>[...moved, ...others];
      case WoDrawingOrder.forward:
        for (int i = result.length - 2; i >= 0; i--) {
          if (isMoved(result[i]) && !isMoved(result[i + 1])) swap(i, i + 1);
        }
      case WoDrawingOrder.backward:
        for (int i = 1; i < result.length; i++) {
          if (isMoved(result[i]) && !isMoved(result[i - 1])) swap(i, i - 1);
        }
    }
    return result;
  }
}

/// Puts [elements] into a new [group], where the front one was. They keep their order. Those that
/// are not in the same group as the first one are left out.
///
/// ```dart
/// final WoGroupElements edit = WoGroupElements(selected);
/// history.apply(edit);
/// selected = <WoDrawingElement>[edit.group];
/// ```
final class WoGroupElements extends WoDrawingEdit {
  /// Creates the edit.
  WoGroupElements(this.elements);

  final List<WoDrawingElement> elements;

  /// The new group.
  final WoDrawingElement group = WoDrawingElement('g');

  @override
  void _apply(_Change change) {
    final WoDrawingElement? parent =
        elements.where((WoDrawingElement e) => e.parent != null && change.drawing.contains(e)).firstOrNull?.parent;
    if (parent == null || group.parent != null) return;
    final Set<WoDrawingElement> wanted = HashSet<WoDrawingElement>.identity()..addAll(elements);
    final List<WoDrawingNode> children = <WoDrawingNode>[];
    final List<WoDrawingElement> inside = <WoDrawingElement>[];
    int at = 0;
    for (final WoDrawingNode n in parent._state.children) {
      if (n is WoDrawingElement && wanted.contains(n)) {
        inside.add(n);
        // (the line it was on goes with it)
        if (children.isNotEmpty && _isSpace(children.last)) children.removeLast();
        at = children.length;
      } else {
        children.add(n);
      }
    }
    final String line = '\n${'  ' * (WoInsertElements._depthOf(parent) + 1)}';
    children.insertAll(at, <WoDrawingNode>[
      WoDrawingContent(line),
      group,
      if (at == children.length) WoDrawingContent(line.substring(0, line.length - 2)),
    ]);
    change.set(parent, children: children);
    change.set(group, attributes: const <String, String>{}, children: <WoDrawingNode>[
      for (final WoDrawingElement e in inside) ...<WoDrawingNode>[WoDrawingContent('$line  '), e],
      WoDrawingContent(line),
    ]);
  }
}

/// Puts what is in [groups] in their place. It looks as before: the elements take over the
/// style and the transformation. Groups for which [WoDrawing.canUngroup] is false stay.
final class WoUngroupElements extends WoDrawingEdit {
  /// Creates the edit.
  const WoUngroupElements(this.groups);

  final List<WoDrawingElement> groups;

  @override
  void _apply(_Change change) {
    for (final WoDrawingElement group in groups) {
      if (change.drawing.canUngroup(group)) _ungroup(change, group);
    }
  }

  static void _ungroup(_Change change, WoDrawingElement group) {
    final WoDrawing drawing = change.drawing;
    final WoDrawingElement parent = group.parent!;
    final WoDrawingMatrix own = drawing._ownMatrix(group), outer = drawing.matrixOf(parent);
    final Map<String, String> style = <String, String>{
      for (final String name in _inherited) name: ?drawing.propertyOf(group, name),
    };
    final double opacity = drawing.styleOf(group).opacity;
    final List<WoDrawingElement> inside = group.elements
        .where((WoDrawingElement e) => !const <String>['title', 'desc', 'metadata'].contains(e.name))
        .toList();
    for (final WoDrawingElement e in inside) {
      if (e.kind == WoDrawingKind.definition) continue;
      style.forEach((String name, String value) {
        if (drawing.propertyOf(e, name) == null) change.setProperty(e, name, value);
      });
      if (opacity != 1) change.setProperty(e, 'opacity', _format(drawing.styleOf(e).opacity * opacity));
    }

    final List<WoDrawingNode> children = List<WoDrawingNode>.of(parent._state.children);
    int at = children.indexWhere((WoDrawingNode n) => identical(n, group));
    children.removeAt(at);
    final WoDrawingNode? line = at > 0 && _isSpace(children[at - 1]) ? children.removeAt(--at) : null;
    children.insertAll(at, <WoDrawingNode>[
      for (final WoDrawingElement e in inside) ...<WoDrawingNode>[if (line != null) line.copy(), e],
    ]);
    change.set(group, children: const <WoDrawingNode>[]);
    change.set(parent, children: children);

    if (own.isIdentity) return;
    // (numbers that grow would leave the lines as thin as they were)
    final WoDrawingMatrix? back = own._isUpright && WoDrawingMatrix._near(own.a, 1) && WoDrawingMatrix._near(own.d, 1)
        ? outer.inverse
        : null;
    for (final WoDrawingElement e in inside) {
      if (e.kind == WoDrawingKind.definition) continue;
      if (back != null) {
        WoTransformElements._transform(change, e, outer, outer.times(own).times(back));
      } else {
        change.setProperty(e, 'transform', own.times(drawing._ownMatrix(e)).toSvg());
      }
    }
  }
}

/// How [WoAlignElements] lines elements up.
enum WoDrawingAlignment { left, centre, right, top, middle, bottom }

/// Lines [elements] up at a side or in the middle of [within], or of the rectangle around all of
/// them. Lines count without their width.
final class WoAlignElements extends WoDrawingEdit {
  /// Creates the edit.
  const WoAlignElements(this.elements, this.alignment, {this.within});

  final List<WoDrawingElement> elements;
  final WoDrawingAlignment alignment;
  final WoDrawingRect? within;

  @override
  void _apply(_Change change) {
    final List<(WoDrawingElement, WoDrawingRect)> all = _boundsOf(change.drawing, elements);
    if (all.isEmpty) return;
    final WoDrawingRect to = within ??
        all.map(((WoDrawingElement, WoDrawingRect) e) => e.$2).reduce((WoDrawingRect a, WoDrawingRect b) => a.union(b));
    for (final (WoDrawingElement e, WoDrawingRect r) in all) {
      final (double x, double y) = switch (alignment) {
        WoDrawingAlignment.left => (to.left - r.left, 0),
        WoDrawingAlignment.centre => (to.centre.x - r.centre.x, 0),
        WoDrawingAlignment.right => (to.right - r.right, 0),
        WoDrawingAlignment.top => (0, to.top - r.top),
        WoDrawingAlignment.middle => (0, to.centre.y - r.centre.y),
        WoDrawingAlignment.bottom => (0, to.bottom - r.bottom),
      };
      WoTransformElements(<WoDrawingElement>[e], WoDrawingMatrix.translation(x, y))._apply(change);
    }
  }
}

/// Moves [elements] so that the gaps between them are equal, from left to right or
/// from top to bottom if [vertical]. The first and the last one stay where they are; with
/// less than three nothing happens.
final class WoDistributeElements extends WoDrawingEdit {
  /// Creates the edit.
  const WoDistributeElements(this.elements, {this.vertical = false});

  final List<WoDrawingElement> elements;
  final bool vertical;

  @override
  void _apply(_Change change) {
    double start(WoDrawingRect r) => vertical ? r.top : r.left;
    double size(WoDrawingRect r) => vertical ? r.height : r.width;
    final List<(WoDrawingElement, WoDrawingRect)> all = _boundsOf(change.drawing, elements)
      ..sort(((WoDrawingElement, WoDrawingRect) a, (WoDrawingElement, WoDrawingRect) b) =>
          (start(a.$2) + size(a.$2) / 2).compareTo(start(b.$2) + size(b.$2) / 2));
    if (all.length < 3) return;
    final double from = start(all.first.$2), to = start(all.last.$2) + size(all.last.$2);
    final double sizes = all.fold(0, (double sum, (WoDrawingElement, WoDrawingRect) e) => sum + size(e.$2));
    // (less than 0 if they cover each other)
    final double gap = (to - from - sizes) / (all.length - 1);
    double at = from;
    for (final (WoDrawingElement e, WoDrawingRect r) in all) {
      final double by = at - start(r);
      WoTransformElements(<WoDrawingElement>[e],
              vertical ? WoDrawingMatrix.translation(0, by) : WoDrawingMatrix.translation(by, 0))
          ._apply(change);
      at += size(r) + gap;
    }
  }
}

// Those of [elements] that are seen, each once.
List<(WoDrawingElement, WoDrawingRect)> _boundsOf(WoDrawing drawing, List<WoDrawingElement> elements) =>
    <(WoDrawingElement, WoDrawingRect)>[
      for (final WoDrawingElement e in LinkedHashSet<WoDrawingElement>.identity()..addAll(elements))
        if (drawing.contains(e))
          if (drawing.boundsOf(e) case final WoDrawingRect r) (e, r),
    ];
