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
      other.zOrder == zOrder;

  @override
  int get hashCode => Object.hash(horizontalFrom, horizontalAlign, x, verticalFrom, verticalAlign, y, wrap, wrapSide,
      behindText, distances, zOrder);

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
      zOrder: zIndex,
    );
  }
}

/// Whether an object floats.
extension WoObjectFloating on WoObject {
  /// Whether the object is not part of the line: an anchored drawing or an
  /// absolutely positioned VML shape.
  bool get isFloating => floating != null;
}
