part of '../wo_drawing.dart';

/// A gradient as the user chooses it, for [WoSetGradient].
final class WoDrawingGradient {
  /// Creates a gradient through [stops], two or more colours with their positions from 0 to 1. A linear
  /// one goes into the direction of [angle] in degrees, clockwise: 0 is from left to right, 90
  /// from top to bottom. A radial one goes from the middle to the sides.
  ///
  /// Without an [angle] a shape that has a gradient of this kind keeps its direction and place.
  const WoDrawingGradient(this.stops, {this.isRadial = false, this.angle});

  /// The one that [paint] describes, without its place.
  WoDrawingGradient.of(WoGradientPaint paint) : this(paint.stops, isRadial: paint.isRadial, angle: paint.angle);

  final List<(WoColour, double)> stops;
  final bool isRadial;
  final double? angle;

  /// Reads [stops] from a text like `#ff0000 0%, #00ff00 40%, #0000ff80 100%` (the last one is half
  /// transparent). Colours without a position are put evenly between the others. Null
  /// if it has less than two colours or something else.
  static List<(WoColour, double)>? parseStops(String text) {
    final List<(WoColour, double?)> read = <(WoColour, double?)>[];
    for (final String part in text.split(RegExp(r',(?![^(]*\))'))) {
      final RegExpMatch? m = RegExp(r'^(.*?)(?:\s+(\d+(?:\.\d+)?)\s*%)?$').firstMatch(part.trim());
      final WoColour? colour = m == null ? null : woParseCssColour(m[1]!);
      if (colour == null) return null;
      final String? at = m![2];
      read.add((colour, at == null ? null : (double.parse(at) / 100).clamp(0.0, 1.0)));
    }
    if (read.length < 2) return null;
    final List<double?> places = <double?>[for (final (WoColour _, double? at) in read) at];
    places.first ??= 0;
    places.last ??= 1;
    double least = 0;
    for (int i = 0; i < places.length; i++) {
      if (places[i] == null) {
        int next = i;
        while (places[next] == null) {
          next++;
        }
        places[i] = least + (math.max(least, places[next]!) - least) / (next - i + 1);
      }
      least = places[i] = math.max(least, places[i]!);
    }
    return <(WoColour, double)>[for (int i = 0; i < read.length; i++) (read[i].$1, places[i]!)];
  }

  /// [stops] as a text that [parseStops] reads.
  static String writeStops(List<(WoColour, double)> stops) => stops
      .map(((WoColour, double) s) =>
          '${woCssColour(s.$1)}${s.$1.alpha == 255 ? '' : s.$1.alpha.toRadixString(16).padLeft(2, '0')}'
          ' ${_format((s.$2 * 1000).round() / 10)}%')
      .join(', ');

  // The element with the geometry of [old] where it stays.
  WoDrawingElement _element(String id, WoGradientPaint? old) {
    final Map<String, String> attributes = <String, String>{'id': id};
    void put(Map<String, double> values) =>
        values.forEach((String name, double value) => attributes[name] = _format(value));
    if (old != null && old.isRadial == isRadial && (isRadial || angle == null || angle == old.angle)) {
      if (!old.ofBounds) attributes['gradientUnits'] = 'userSpaceOnUse';
      put(isRadial
          ? <String, double>{
              'cx': old.end.x, 'cy': old.end.y, 'r': old.radius,
              if (old.start != old.end) ...<String, double>{'fx': old.start.x, 'fy': old.start.y}, //
            }
          : <String, double>{'x1': old.start.x, 'y1': old.start.y, 'x2': old.end.x, 'y2': old.end.y});
      if (!old.matrix.isIdentity) attributes['gradientTransform'] = old.matrix.toSvg();
      if (old.spread != 'pad') attributes['spreadMethod'] = old.spread;
    } else if (!isRadial) {
      final double a = (angle ?? 0) * math.pi / 180;
      final double x = math.cos(a), y = math.sin(a);
      // (from corner to corner, so that both colours are seen)
      final double half = (x.abs() + y.abs()) / 2;
      double at(double v) => (v * 1e6).round() / 1e6;
      put(<String, double>{
        'x1': at(.5 - x * half), 'y1': at(.5 - y * half), 'x2': at(.5 + x * half), 'y2': at(.5 + y * half), //
      });
    }
    return WoDrawingElement(isRadial ? 'radialGradient' : 'linearGradient', attributes: attributes, children: <WoDrawingNode>[
      for (final (WoColour colour, double at) in stops)
        WoDrawingElement('stop', attributes: <String, String>{
          'offset': _format(at),
          'stop-color': woCssColour(colour),
          if (colour.alpha != 255) 'stop-opacity': _format((colour.alpha / 255 * 1000).round() / 1000),
        }),
    ]);
  }
}

/// Fills the shapes among [elements], also those in groups, with a [gradient]. Texts keep
/// their colour.
final class WoSetGradient extends WoDrawingEdit {
  /// Creates the edit.
  const WoSetGradient(this.elements, this.gradient);

  final List<WoDrawingElement> elements;
  final WoDrawingGradient gradient;

  @override
  void _apply(_Change change) {
    final WoDrawing drawing = change.drawing;
    if (gradient.stops.length < 2) return;
    final List<WoDrawingElement> shapes = <WoDrawingElement>[];
    void visit(WoDrawingElement e) {
      if (e.kind == WoDrawingKind.shape) shapes.add(e);
      if (e.kind == WoDrawingKind.group) e.elements.forEach(visit);
    }

    elements.where(drawing.contains).forEach(visit);
    if (shapes.isEmpty) return;

    // shapes with the same gradient share it
    final Map<String, String> ids = <String, String>{};
    final List<WoDrawingElement> added = <WoDrawingElement>[];
    int number = 0;
    for (final WoDrawingElement e in shapes) {
      final WoDrawingPaint fill = drawing.styleOf(e).fill;
      final WoGradientPaint? old = fill is WoGradientPaint ? fill : null;
      final String id = ids.putIfAbsent(gradient._element('', old).toString(), () {
        do {
          number++;
        } while (drawing.elementById('gradient$number') != null);
        added.add(gradient._element('gradient$number', old));
        return 'gradient$number';
      });
      WoSetStyle._set(change, e, 'fill', 'url(#$id)');
      WoSetStyle._set(change, e, 'fill-opacity', null);
    }
    WoDrawingElement? definitions =
        drawing.root.elements.where((WoDrawingElement e) => e.name == 'defs').firstOrNull;
    if (definitions == null) {
      definitions = WoDrawingElement('defs');
      WoInsertElements(<WoDrawingElement>[definitions], before: drawing.root.elements.firstOrNull)._apply(change);
    }
    WoInsertElements(added, parent: definitions)._apply(change);
    _removeUnused(change);
  }

  static final RegExp _ownId = RegExp(r'^gradient\d+$');

  // Takes out the gradients made here that nothing refers to any more.
  static void _removeUnused(_Change change) {
    final WoDrawing drawing = change.drawing;
    final Map<String, WoDrawingElement> known = <String, WoDrawingElement>{
      for (final WoDrawingElement parent in drawing.root.elements)
        if (parent.name == 'defs')
          for (final WoDrawingElement e in parent.elements)
            if (e.name.endsWith('Gradient') && _ownId.hasMatch(e.id ?? '')) e.id!: e,
    };
    if (known.isEmpty) return;
    void use(String text) {
      if (!text.contains('#gradient')) return;
      for (final RegExpMatch m in RegExp(r'#(gradient\d+)\b').allMatches(text)) {
        known.remove(m[1]);
      }
    }

    for (final WoDrawingElement e in drawing.root._all) {
      e.attributes.values.forEach(use);
      if (e.name == 'style') {
        for (final WoDrawingContent c in e.children.whereType<WoDrawingContent>()) {
          use(c.text ?? '');
        }
      }
    }
    if (known.isNotEmpty) WoDeleteElements(known.values.toList())._apply(change);
  }
}
