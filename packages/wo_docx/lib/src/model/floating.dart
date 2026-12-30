// Floating objects: where a drawing that is not part of a line stands on
// the page, and how the text goes around it.

part of '../../wo_docx.dart';

/// How the text goes around a floating object.
enum WoWrap {
  /// Not at all: the object is in front of or behind the text.
  none,

  /// Around its box.
  square,

  /// Close to its outline (laid out as [square]).
  tight,

  /// Close to its outline, also into it (laid out as [square]).
  through,

  /// Above and below it only.
  topAndBottom,
}

/// On which sides of a floating object there is text beside it.
enum WoWrapSide {
  /// On both sides.
  both,

  /// Only left of it.
  left,

  /// Only right of it.
  right,

  /// Only on the side with more space.
  largest,
}

/// The place of a floating object ([WoObject.floating]), from a `wp:anchor`
/// or the style of a VML shape. Lengths are in twips.
///
/// Attached to the page an object stands at a fixed place of the page that
/// shows its place in the text; attached to the text it moves with its
/// paragraph ([movesWithText]).
final class WoFloating {
  /// Creates the place of an object.
  const WoFloating({
    this.horizontalFrom = 'column',
    this.horizontalAlign,
    this.x = 0,
    this.verticalFrom = 'paragraph',
    this.verticalAlign,
    this.y = 0,
    this.wrap = WoWrap.none,
    this.wrapSide = WoWrapSide.both,
    this.behindText = false,
    this.distances = (left: 0, top: 0, right: 0, bottom: 0),
    this.zOrder = 0,
    this.outline,
  });

  /// What the horizontal position counts from: `page`, `margin` (the text
  /// area), `column`, `character`, `leftMargin`, `rightMargin`,
  /// `insideMargin` or `outsideMargin`.
  final String horizontalFrom;

  /// `left`, `center`, `right`, `inside` or `outside` in that area; null if
  /// [x] counts.
  final String? horizontalAlign;

  /// The distance from the left edge of that area.
  final int x;

  /// What the vertical position counts from: `page`, `margin`, `paragraph`,
  /// `line`, `topMargin`, `bottomMargin`, `insideMargin` or `outsideMargin`.
  final String verticalFrom;

  /// `top`, `center`, `bottom`, `inside` or `outside` in that area; null if
  /// [y] counts.
  final String? verticalAlign;

  /// The distance from the top of that area.
  final int y;

  /// How the text goes around the object.
  final WoWrap wrap;

  /// Where there is text beside it.
  final WoWrapSide wrapSide;

  /// Whether the object is drawn behind the text ([WoWrap.none]).
  final bool behindText;

  /// The space between the object and the text around it.
  final ({int left, int top, int right, int bottom}) distances;

  /// The order in which objects are drawn: a larger one over a smaller one.
  final int zOrder;

  /// The corners of the shape that the text goes around ([WoWrap.tight],
  /// [WoWrap.through]), in 1/21600 of the width and height of the object, on
  /// or outside its edges; null for the whole object.
  final List<({int x, int y})>? outline;

  /// The same with other values. Another position or area ([horizontalFrom],
  /// [x], [verticalFrom], [y]) replaces the alignment in that direction, if
  /// there is no new one.
  WoFloating copyWith({
    String? horizontalAlign,
    String? verticalAlign,
    String? horizontalFrom,
    int? x,
    String? verticalFrom,
    int? y,
    WoWrap? wrap,
    WoWrapSide? wrapSide,
    bool? behindText,
    ({int left, int top, int right, int bottom})? distances,
    int? zOrder,
  }) =>
      WoFloating(
        horizontalFrom: horizontalFrom ?? this.horizontalFrom,
        horizontalAlign: horizontalAlign ?? (horizontalFrom == null && x == null ? this.horizontalAlign : null),
        x: x ?? this.x,
        verticalFrom: verticalFrom ?? this.verticalFrom,
        verticalAlign: verticalAlign ?? (verticalFrom == null && y == null ? this.verticalAlign : null),
        y: y ?? this.y,
        wrap: wrap ?? this.wrap,
        wrapSide: wrapSide ?? this.wrapSide,
        behindText: behindText ?? this.behindText,
        distances: distances ?? this.distances,
        zOrder: zOrder ?? this.zOrder,
        outline: wrap == null || wrap == WoWrap.tight || wrap == WoWrap.through ? outline : null,
      );

  /// Whether the object moves up and down with the text it is attached to.
  bool get movesWithText => verticalFrom == 'paragraph' || verticalFrom == 'line';

  @override
  bool operator ==(Object other) =>
      other is WoFloating &&
      other.horizontalFrom == horizontalFrom &&
      other.horizontalAlign == horizontalAlign &&
      other.x == x &&
      other.verticalFrom == verticalFrom &&
      other.verticalAlign == verticalAlign &&
      other.y == y &&
      other.wrap == wrap &&
      other.wrapSide == wrapSide &&
      other.behindText == behindText &&
      other.distances == distances &&
      other.zOrder == zOrder &&
      _outlineText(other.outline) == _outlineText(outline);

  @override
  int get hashCode => Object.hash(horizontalFrom, horizontalAlign, x, verticalFrom, verticalAlign, y, wrap, wrapSide,
      behindText, distances, zOrder, _outlineText(outline));

  // A `wp:anchor` with this place; [height] is its `relativeHeight` if
  // [zOrder] is 0.
  XmlElement _toAnchor(int height) {
    String position(String name, String from, String? align, int offset) =>
        '<wp:$name relativeFrom="$from">${align != null ? '<wp:align>$align</wp:align>' : '<wp:posOffset>${offset * _emuPerTwip}</wp:posOffset>'}</wp:$name>';
    final String side = switch (wrapSide) { WoWrapSide.both => 'bothSides', _ => wrapSide.name };
    final List<({int x, int y})> corners = this.outline ?? _whole;
    final StringBuffer outline = StringBuffer('<wp:wrapPolygon edited="0">');
    for (int i = 0; i < corners.length; i++) {
      outline.write('<wp:${i == 0 ? 'start' : 'lineTo'} x="${corners[i].x}" y="${corners[i].y}"/>');
    }
    outline.write('<wp:lineTo x="${corners.first.x}" y="${corners.first.y}"/></wp:wrapPolygon>');
    return XmlDocument.parse('<wp:anchor xmlns:wp="${WoRun._nsWp}" distT="${distances.top * _emuPerTwip}" '
            'distB="${distances.bottom * _emuPerTwip}" distL="${distances.left * _emuPerTwip}" distR="${distances.right * _emuPerTwip}" '
            'simplePos="0" relativeHeight="${zOrder > 0 ? zOrder : height}" behindDoc="${behindText ? 1 : 0}" '
            'locked="0" layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/>'
            '${position('positionH', horizontalFrom, horizontalAlign, x)}'
            '${position('positionV', verticalFrom, verticalAlign, y)}'
            '${switch (wrap) {
              WoWrap.none => '<wp:wrapNone/>',
              WoWrap.square => '<wp:wrapSquare wrapText="$side"/>',
              WoWrap.tight => '<wp:wrapTight wrapText="$side">$outline</wp:wrapTight>',
              WoWrap.through => '<wp:wrapThrough wrapText="$side">$outline</wp:wrapThrough>',
              WoWrap.topAndBottom => '<wp:wrapTopAndBottom/>',
            }}</wp:anchor>')
        .rootElement;
  }

  // The outline of the whole object.
  static const List<({int x, int y})> _whole = <({int x, int y})>[
    (x: 0, y: 0), (x: 0, y: 21600), (x: 21600, y: 21600), (x: 21600, y: 0), //
  ];

  // The outline with these [corners], null if it is none or that of the whole
  // object.
  static List<({int x, int y})>? _outlineOf(Iterable<({int x, int y})> corners) {
    final List<({int x, int y})> result = <({int x, int y})>[];
    for (final ({int x, int y}) c in corners) {
      if (result.isEmpty || result.last != c) result.add(c);
    }
    if (result.length > 1 && result.first == result.last) result.removeLast();
    if (result.length < 3 || result.length == 4 && result.toSet().containsAll(_whole)) return null;
    return List<({int x, int y})>.unmodifiable(result);
  }

  static String _outlineText(List<({int x, int y})>? outline) =>
      outline == null ? '' : outline.map((({int x, int y}) c) => '${c.x} ${c.y}').join(' ');

  static List<({int x, int y})>? _outlineOfText(String? text) {
    final List<int> numbers = <int>[for (final RegExpMatch m in RegExp(r'-?\d{1,7}').allMatches(text ?? '')) int.parse(m[0]!)];
    return _outlineOf(<({int x, int y})>[
      for (int i = 0; i + 1 < numbers.length; i += 2) (x: numbers[i], y: numbers[i + 1]),
    ]);
  }

  // The place as text, for the pictures of a fragment.
  String get _asText => <Object>[
        horizontalFrom, horizontalAlign ?? '', x, verticalFrom, verticalAlign ?? '', y, //
        wrap.name, wrapSide.name, behindText ? 1 : 0, //
        distances.left, distances.top, distances.right, distances.bottom, zOrder, //
        if (outline != null) _outlineText(outline),
      ].join(',');

  static final RegExp _textForm = RegExp(r'^(page|margin|column|character|(?:left|right|inside|outside)Margin),'
      r'(|left|center|right|inside|outside),(-?\d{1,6}),'
      r'(page|margin|paragraph|line|(?:top|bottom|inside|outside)Margin),(|top|center|bottom|inside|outside),(-?\d{1,6}),'
      r'([a-zA-Z]+),([a-z]+),([01]),(\d{1,5}),(\d{1,5}),(\d{1,5}),(\d{1,5}),(-?\d{1,10})(?:,([-\d ]{1,20000}))?$');

  // The reverse of [_asText]; null if [text] is none.
  static WoFloating? _ofText(String text) {
    final RegExpMatch? m = _textForm.firstMatch(text);
    final WoWrap? wrap = WoWrap.values.asNameMap()[m?.group(7)];
    final WoWrapSide? side = WoWrapSide.values.asNameMap()[m?.group(8)];
    if (m == null || wrap == null || side == null) return null;
    int number(int group) => int.parse(m.group(group)!);
    String? align(int group) => m.group(group)!.isEmpty ? null : m.group(group);
    return WoFloating(
      horizontalFrom: m.group(1)!,
      horizontalAlign: align(2),
      x: number(3),
      verticalFrom: m.group(4)!,
      verticalAlign: align(5),
      y: number(6),
      wrap: wrap,
      wrapSide: side,
      behindText: number(9) == 1,
      distances: (left: number(10), top: number(11), right: number(12), bottom: number(13)),
      zOrder: number(14),
      outline: _outlineOfText(m.group(15)),
    );
  }

  // What `z-index` and `relativeHeight` of an object behind the text differ by.
  static const int _vmlBehind = 2 * 251658240;

  static int _twips(String? emu) {
    final int? value = _int(emu?.trim());
    return value == null ? 0 : (value / _emuPerTwip).round();
  }

  // The place that a `wp:anchor` gives.
  static WoFloating _ofAnchor(XmlElement anchor) {
    XmlElement? child(String local) => _childNs(anchor, WoRun._nsWp, local);
    bool flag(String name) => const <String>{'1', 'true', 'on'}.contains(anchor.getAttribute(name));
    // (a position in percent is in mc:AlternateContent, whose fallback has
    // the same one as a length)
    String? valueIn(XmlElement? position, String local) => position?.descendantElements
        .where((XmlElement e) => e.name.local == local && e.name.namespaceUri == WoRun._nsWp)
        .firstOrNull
        ?.innerText
        .trim();

    XmlElement? wrapping;
    for (final XmlElement e in anchor.childElements) {
      if (e.name.namespaceUri == WoRun._nsWp && e.name.local.startsWith('wrap')) wrapping = e;
    }
    final WoWrap wrap = switch (wrapping?.name.local) {
      'wrapSquare' => WoWrap.square,
      'wrapTight' => WoWrap.tight,
      'wrapThrough' => WoWrap.through,
      'wrapTopAndBottom' => WoWrap.topAndBottom,
      _ => WoWrap.none,
    };
    // the distances of the wrapping, else those of the anchor
    int distance(String name) => _twips(wrapping?.getAttribute(name) ?? anchor.getAttribute(name));
    final XmlElement? h = child('positionH');
    final XmlElement? v = child('positionV');
    final XmlElement? simple = flag('simplePos') ? child('simplePos') : null;
    return WoFloating(
      horizontalFrom: simple != null ? 'page' : h?.getAttribute('relativeFrom') ?? 'column',
      horizontalAlign: simple != null ? null : valueIn(h, 'align'),
      x: _twips(simple != null ? simple.getAttribute('x') : valueIn(h, 'posOffset')),
      verticalFrom: simple != null ? 'page' : v?.getAttribute('relativeFrom') ?? 'paragraph',
      verticalAlign: simple != null ? null : valueIn(v, 'align'),
      y: _twips(simple != null ? simple.getAttribute('y') : valueIn(v, 'posOffset')),
      wrap: wrap,
      wrapSide: switch (wrapping?.getAttribute('wrapText')) {
        'left' => WoWrapSide.left,
        'right' => WoWrapSide.right,
        'largest' => WoWrapSide.largest,
        _ => WoWrapSide.both,
      },
      behindText: wrap == WoWrap.none && flag('behindDoc'),
      distances: (left: distance('distL'), top: distance('distT'), right: distance('distR'), bottom: distance('distB')),
      zOrder: _int(anchor.getAttribute('relativeHeight')) ?? 0,
      outline: wrap != WoWrap.tight && wrap != WoWrap.through
          ? null
          : _outlineOf(<({int x, int y})>[
              for (final XmlElement e in wrapping!.childElements.where((XmlElement e) => e.name.local == 'wrapPolygon').take(1))
                for (final XmlElement c in e.childElements)
                  (x: _int(c.getAttribute('x')) ?? 0, y: _int(c.getAttribute('y')) ?? 0),
            ]),
    );
  }

  // The place that the [style] of the VML [shape] gives.
  static WoFloating _ofStyle(String style, XmlElement shape) {
    String? value(String property) =>
        RegExp('(?:^|;)\\s*$property\\s*:\\s*([^;]+)').firstMatch(style)?.group(1)?.trim();
    int length(String property) => WoRun._cssLength(style, property) ?? 0;
    String? align(String property) {
      final String? v = value(property);
      return v == 'absolute' ? null : v;
    }

    final XmlElement? wrapping =
        shape.childElements.where((XmlElement e) => e.name.local == 'wrap').firstOrNull;
    final WoWrap wrap = switch (wrapping?.getAttribute('type')) {
      'square' => WoWrap.square,
      'tight' => WoWrap.tight,
      'through' => WoWrap.through,
      'topAndBottom' => WoWrap.topAndBottom,
      _ => WoWrap.none,
    };
    final int zIndex = _int(value('z-index')) ?? 0;
    return WoFloating(
      horizontalFrom: switch (value('mso-position-horizontal-relative')) {
        'margin' => 'margin',
        'page' => 'page',
        'left-margin-area' => 'leftMargin',
        'right-margin-area' => 'rightMargin',
        'inner-margin-area' => 'insideMargin',
        'outer-margin-area' => 'outsideMargin',
        _ => 'column',
      },
      horizontalAlign: align('mso-position-horizontal'),
      x: length('margin-left') + length('left'),
      verticalFrom: switch (value('mso-position-vertical-relative')) {
        'margin' => 'margin',
        'page' => 'page',
        'line' => 'line',
        'top-margin-area' => 'topMargin',
        'bottom-margin-area' => 'bottomMargin',
        'inner-margin-area' => 'insideMargin',
        'outer-margin-area' => 'outsideMargin',
        _ => 'paragraph',
      },
      verticalAlign: align('mso-position-vertical'),
      y: length('margin-top') + length('top'),
      wrap: wrap,
      wrapSide: switch (wrapping?.getAttribute('side')) {
        'left' => WoWrapSide.left,
        'right' => WoWrapSide.right,
        'largest' => WoWrapSide.largest,
        _ => WoWrapSide.both,
      },
      behindText: wrap == WoWrap.none && zIndex < 0,
      // (9 points beside it if not given)
      distances: (
        left: WoRun._cssLength(style, 'mso-wrap-distance-left') ?? 180,
        top: length('mso-wrap-distance-top'),
        right: WoRun._cssLength(style, 'mso-wrap-distance-right') ?? 180,
        bottom: length('mso-wrap-distance-bottom'),
      ),
      // Word counts from the same number in both forms, down from it behind
      // the text: 251659264 in a `wp:anchor` is -251657216 here
      zOrder: zIndex < 0 ? max(0, zIndex + _vmlBehind) : zIndex,
      outline: wrap == WoWrap.tight || wrap == WoWrap.through ? _outlineOfText(shape.getAttribute('wrapcoords')) : null,
    );
  }
}

/// Whether an object floats.
extension WoObjectFloating on WoObject {
  /// Whether the object is not part of the line: an anchored drawing or an
  /// absolutely positioned VML shape.
  bool get isFloating => floating != null;
}
