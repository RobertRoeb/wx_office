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
    final List<({int x, int y})>? corners = f.wrap == WoWrap.tight || f.wrap == WoWrap.through ? f.outline : null;
    final WoOutline? outline = corners == null
        ? null
        : WoOutline(<({int x, int y})>[
            for (final ({int x, int y}) c in corners) (x: x + (width * c.x / 21600).round(), y: y + (height * c.y / 21600).round()),
          ], f.distances);
    final ({int left, int top, int right, int bottom}) edges = outline?.bounds ??
        (
          left: x - f.distances.left,
          top: y - f.distances.top,
          right: x + width + f.distances.right,
          bottom: y + height + f.distances.bottom,
        );
    return (
      left: edges.left,
      top: edges.top,
      right: edges.right,
      bottom: edges.bottom,
      wrap: f.wrap,
      side: f.wrapSide,
      outline: outline,
    );
  }

  // The same object with its box in another layout of the text.
  WoPlacedFloat _withBox(WoLayoutBox box) => WoPlacedFloat._(paragraph, box, x, y, width, height);

  WoPlacedFloat _moved(int dy, {int dx = 0}) => WoPlacedFloat._(paragraph, box, x + dx, y + dy, width, height);
}

/// The floating objects of [content] that are behind the text, or those in
/// front of it, in the order in which they are drawn.
List<WoPlacedFloat> woFloatsInOrder(WoPlacedContent content, {required bool behindText}) {
  final List<(int, WoPlacedFloat)> result = <(int, WoPlacedFloat)>[
    for (int i = 0; i < content.floats.length; i++)
      if (content.floats[i].floating.behindText == behindText) (i, content.floats[i]),
  ]..sort(((int, WoPlacedFloat) a, (int, WoPlacedFloat) b) {
      final int z = a.$2.floating.zOrder.compareTo(b.$2.floating.zOrder);
      return z != 0 ? z : a.$1 - b.$1;
    });
  return <WoPlacedFloat>[for (final (int _, WoPlacedFloat f) in result) f];
}

// An obstacle in twips from the top left corner of the page.
typedef _Obstacle = WoObstacle;

// The page as far as the places of floating objects need it: its size and
// the edges of the text area.
typedef _PageBox = ({int width, int height, int left, int right, int top, int bottom, bool isOdd});

// Where an object that moves with the text and has text around it is kept:
// nowhere, on the page, on it and between the margins above and below, or in
// its table cell.
enum _Keep { free, onPage, inText, inCell }

// The place of the floating object in [box] of [paragraph]. [column]: the
// text area of the paragraph; [top]: that of its first line with the space
// before it, [lineTop] of the line with the object, [character] the x of the
// object in it.
//
// [keep]: where the object is moved to if it is partly outside (measured in
// Word; one without text around it stays where it is).
WoPlacedFloat _placeFloat(WoParagraph paragraph, WoLayoutBox box, _PageBox page, _Column column,
    {required int top, int? lineTop, int? character, _Keep keep = _Keep.free}) {
  final WoObject o = box.object!;
  final WoFloating f = o.floating!;
  final int width = o.width ?? 0;
  final int height = o.height ?? 0;
  // the position is that of the picture before it is turned on its side
  final bool sideways = o.picture?.isSideways ?? o.shape?.isSideways ?? false;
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
  if (f.movesWithText && f.wrap != WoWrap.none && keep != _Keep.free) {
    x = max(0, min(x, page.width - w));
    y = switch (keep) {
      _Keep.inText => max(page.top, min(y, page.bottom - h)),
      _Keep.inCell => max(page.top, y),
      _ => max(0, min(y, page.height - h)),
    };
  }
  x += (w - width) ~/ 2;
  y += (h - height) ~/ 2;
  return WoPlacedFloat._(paragraph, box, x, y, width, height);
}

// [obstacles] of the page as the lines of a paragraph at [x], [y] see them:
// those that end below its top with the [space] before it.
List<WoObstacle> _obstaclesAt(Iterable<_Obstacle> obstacles, int x, int y, {int space = 0}) => <WoObstacle>[
      for (final _Obstacle o in obstacles)
        if (o.bottom > y - space)
          (
            left: o.left - x,
            top: o.top - y,
            right: o.right - x,
            bottom: o.bottom - y,
            wrap: o.wrap,
            side: o.side,
            outline: o.outline?.moved(-x, -y),
          ),
    ];

// Whether [obstacles] leave the text of [height] in [width] as it is, with
// the [space] before it.
bool _areBeside(List<WoObstacle> obstacles, int width, int height) =>
    obstacles.every((WoObstacle o) => o.top >= height || o.right <= 0 || o.left >= width);

// The place of the object [box] in the lines of [layout] from [first] on, of
// which the first one is to begin at [y]: its line and its x there, and the
// top of the first line.
({int top, int lineTop, int lineBottom, int character})? _lineOf(WoParagraphLayout layout, WoLayoutBox box, int y,
    {int first = 0, int space = 0}) {
  final List<WoLayoutLine> lines = layout.lines;
  final int top = y - space + (first < lines.length ? lines[first].skip : 0);
  int at = y;
  for (int n = first; n < lines.length; n++) {
    at += lines[n].skip;
    for (final WoLayoutBox b in lines[n].boxes) {
      if (b.start == box.start && b.length == box.length && b.object != null) {
        // (the first line begins with the space before it)
        return (top: top, lineTop: n == first ? at - space : at, lineBottom: at + lines[n].height, character: b.x);
      }
    }
    at += lines[n].height;
  }
  return null;
}

