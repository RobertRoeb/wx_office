// Floating objects: their places on the page, and the room they leave for
// the text.

part of 'page_layout.dart';

/// A floating object placed on a page, in twips from its top left corner.
class WoPlacedFloat {
  WoPlacedFloat._(this.paragraph, this.box, this.x, this.y, this.width, this.height);

  /// The paragraph it is attached to.
  final WoParagraph paragraph;

  /// Its box in the text, which has no width: [WoLayoutBox.start] is its
  /// place there.
  final WoLayoutBox box;

  /// The object.
  WoObject get object => box.object!;

  /// How it is placed.
  WoFloating get floating => object.floating!;

  /// Its left edge.
  final int x;

  /// Its top edge.
  final int y;

  /// Its width.
  final int width;

  /// Its height.
  final int height;

  // The part of the page that lines leave free, null for none.
  _Obstacle? get _obstacle {
    final WoFloating f = floating;
    if (f.wrap == WoWrap.none) return null;
    return (
      left: x - f.distances.left,
      top: y - f.distances.top,
      right: x + width + f.distances.right,
      bottom: y + height + f.distances.bottom,
      wrap: f.wrap,
      side: f.wrapSide,
    );
  }

  WoPlacedFloat _moved(int dy) => WoPlacedFloat._(paragraph, box, x, y + dy, width, height);
}

// An obstacle in twips from the top left corner of the page.
typedef _Obstacle = WoObstacle;

// The page as far as the places of floating objects need it: its size and
// the edges of the text area.
typedef _PageBox = ({int width, int height, int left, int right, int top, int bottom, bool isOdd});

// The place of the floating object in [box] of [paragraph]. [column]: the
// text area of the paragraph; [top]: that of its first line, [lineTop] of the
// line with the object, [character] the x of the object in it.
//
// An object that moves with the text stays on the page: at its end it is
// moved up. (Known from Word, not measured.)
WoPlacedFloat _placeFloat(WoParagraph paragraph, WoLayoutBox box, _PageBox page, _Column column,
    {required int top, int? lineTop, int? character}) {
  final WoObject o = box.object!;
  final WoFloating f = o.floating!;
  final int width = o.width ?? 0;
  final int height = o.height ?? 0;
  // the position is that of the picture before it is turned on its side
  final bool sideways = o.picture?.isSideways ?? false;
  final int w = sideways ? height : width;
  final int h = sideways ? width : height;

  final (int left, int right) = switch (f.horizontalFrom) {
    'page' => (0, page.width),
    'margin' => (page.left, page.right),
    'leftMargin' => (0, page.left),
    'rightMargin' => (page.right, page.width),
    'insideMargin' => page.isOdd ? (0, page.left) : (page.right, page.width),
    'outsideMargin' => page.isOdd ? (page.right, page.width) : (0, page.left),
    'character' => (character ?? column.x, character ?? column.x),
    _ => (column.x, column.x + column.width),
  };
  final String? across = switch (f.horizontalAlign) {
    'inside' => page.isOdd ? 'left' : 'right',
    'outside' => page.isOdd ? 'right' : 'left',
    final String? other => other,
  };
  int x = switch (across) {
    'left' => left,
    'center' => (left + right - w) ~/ 2,
    'right' => right - w,
    _ => left + f.x,
  };

  final int line = lineTop ?? top;
  final (int above, int below) = switch (f.verticalFrom) {
    'page' => (0, page.height),
    'margin' => (page.top, page.bottom),
    'topMargin' || 'insideMargin' => (0, page.top),
    'bottomMargin' || 'outsideMargin' => (page.bottom, page.height),
    'line' => (line, line),
    _ => (top, top),
  };
  int y = f.movesWithText && f.verticalAlign != null
      ? above
      : switch (f.verticalAlign) {
          'top' || 'inside' => above,
          'center' => (above + below - h) ~/ 2,
          'bottom' || 'outside' => below - h,
          _ => above + f.y,
        };
  if (f.movesWithText) y = max(0, min(y, page.height - h));
  x += (w - width) ~/ 2;
  y += (h - height) ~/ 2;
  return WoPlacedFloat._(paragraph, box, x, y, width, height);
}

// [obstacles] of the page as the lines of a paragraph at [x], [y] see them:
// those that end below its top.
List<WoObstacle> _obstaclesAt(Iterable<_Obstacle> obstacles, int x, int y) => <WoObstacle>[
      for (final _Obstacle o in obstacles)
        if (o.bottom > y)
          (left: o.left - x, top: o.top - y, right: o.right - x, bottom: o.bottom - y, wrap: o.wrap, side: o.side),
    ];

