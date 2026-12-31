part of '../wo_drawing.dart';

/// The text of an SVG file with copies of [elements] of [drawing] and the definitions they
/// refer to, for the clipboard. They are where they were in the drawing; its size is that of the
/// rectangle around them.
///
/// Rules of style sheets go with them as attributes.
String woCopyElements(WoDrawing drawing, List<WoDrawingElement> elements) {
  final Set<String> wanted = <String>{};
  final List<WoDrawingElement> copies = <WoDrawingElement>[];
  WoDrawingRect? bounds;
  for (final WoDrawingElement e in elements) {
    if (!drawing.contains(e) || e.parent == null) continue;
    final WoDrawingElement copy = _styledCopy(drawing, e, wanted);
    final WoDrawingMatrix outer = drawing.matrixOf(e.parent!);
    copies.add(outer.isIdentity
        ? copy
        : WoDrawingElement('g',
            attributes: <String, String>{'transform': outer.toSvg()}, children: <WoDrawingNode>[copy]));
    final WoDrawingRect? rect = drawing.boundsOf(e, withStroke: true);
    if (rect != null) bounds = bounds == null ? rect : bounds.union(rect);
  }
  // what is referred to, and what that refers to
  final Set<String> known = <String>{
    for (final WoDrawingElement copy in copies)
      for (final WoDrawingElement e in copy._all) ?e.id,
  };
  final List<WoDrawingElement> definitions = <WoDrawingElement>[];
  while (wanted.isNotEmpty) {
    final String id = wanted.first;
    wanted.remove(id);
    final WoDrawingElement? target = known.contains(id) ? null : drawing.elementById(id);
    if (target == null) continue;
    final WoDrawingElement copy = _styledCopy(drawing, target, wanted);
    known.addAll(<String>[for (final WoDrawingElement e in copy._all) ?e.id]);
    definitions.add(copy);
  }
  final WoDrawingRect box = bounds ?? const WoDrawingRect(0, 0, 1, 1);
  final WoDrawing result = WoDrawing(math.max(box.width, 1), math.max(box.height, 1));
  result.root._state = _State('svg', <String, String>{
    ...result.root._state.attributes,
    'viewBox': <double>[box.left, box.top, math.max(box.width, 1), math.max(box.height, 1)].map(_format).join(' '),
    if (<WoDrawingElement>[...copies, ...definitions]
        .any((WoDrawingElement c) => c._all.any((WoDrawingElement e) => e.attributes.containsKey('xlink:href'))))
      'xmlns:xlink': 'http://www.w3.org/1999/xlink',
  }, <WoDrawingNode>[
    if (definitions.isNotEmpty) WoDrawingElement('defs', children: definitions),
    ...copies,
  ]);
  return result.write();
}

// A copy that needs no style sheet; [wanted] gets the ids it refers to.
WoDrawingElement _styledCopy(WoDrawing drawing, WoDrawingElement e, Set<String> wanted) {
  final WoDrawingElement copy = e.copy();
  void visit(WoDrawingElement from, WoDrawingElement to) {
    final Map<String, String> rules = <String, String>{
      for (final _CssRule rule in drawing._sheet)
        if (rule.matches(from)) ...rule.declarations,
    };
    final Map<String, String> attributes = to._state.attributes;
    if (rules.isNotEmpty) {
      attributes['style'] =
          _Change._written(<String, String>{...rules, ..._declarations(attributes['style'] ?? '')});
    }
    for (final MapEntry<String, String> a in attributes.entries) {
      if (a.key == 'href' || a.key == 'xlink:href') {
        if (a.value.trim().startsWith('#')) wanted.add(a.value.trim().substring(1));
      } else {
        for (final RegExpMatch m in RegExp(r'''url\(\s*["']?#([^"')]*?)["']?\s*\)''').allMatches(a.value)) {
          wanted.add(m[1]!);
        }
      }
    }
    final List<WoDrawingElement> others = to.elements.toList();
    int i = 0;
    for (final WoDrawingElement child in from.elements) {
      visit(child, others[i++]);
    }
  }

  visit(e, copy);
  return copy;
}

/// The elements of the drawing [svg], for [WoInsertElements] into another: definitions first.
/// Empty if it is no drawing.
///
/// Its coordinates stay: what was copied with [woCopyElements] is pasted where it was.
List<WoDrawingElement> woPasteElements(String svg) {
  final WoDrawing? drawing = WoDrawing.parse(svg.trim());
  if (drawing == null) return <WoDrawingElement>[];
  final List<WoDrawingElement> result = <WoDrawingElement>[
    for (final WoDrawingElement e in drawing.root.elements)
      if (e.kind != WoDrawingKind.other && e.name != 'metadata' && e.name != 'script') e,
  ];
  // what belongs to the root belongs to each of them
  final Map<String, String> own = <String, String>{
    for (final MapEntry<String, String> a in drawing.root.attributes.entries)
      if (_inherited.contains(a.key) || a.key == 'style' || a.key == 'opacity') a.key: a.value,
  };
  drawing.root._release();
  if (own.isEmpty) return result;
  return <WoDrawingElement>[
    for (final WoDrawingElement e in result)
      if (e.kind == WoDrawingKind.definition) e,
    WoDrawingElement('g', attributes: own, children: <WoDrawingNode>[
      for (final WoDrawingElement e in result)
        if (e.kind != WoDrawingKind.definition) e,
    ]),
  ];
}
