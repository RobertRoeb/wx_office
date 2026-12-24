// Borders and background of paragraphs.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';

/// What the borders and the background of a paragraph need and cover, for
/// paragraphs that have some ([WoFormats.paragraphFormat]).
///
/// The rules are those of Word (measured with Word for Mac, the same in
/// the modes for Word 2010 and Word 2013):
///
/// - Neighbours with the same borders and the same edges share one box
///   ([joinsAbove], [joinsBelow]): no lines between them but
///   [WoParagraphBorders.between], and the space between them belongs to
///   the box. It also goes on over the end of a page, without lines there.
///   Backgrounds without borders join in the same way.
/// - The lines at the top and at the bottom and their distances from the
///   text take space ([above], [below]), inside of the space before and
///   after the paragraph.
/// - Those at the sides stand outside of the text, further out than their
///   distance by [sideGap]; backgrounds without borders end there, too.
///   The left edge is that of the first line or of the others, whichever
///   is further left.
///
/// [left] and [right] are relative to the text area of the paragraph, as
/// the boxes of its lines.
class WoParagraphFrame {
  const WoParagraphFrame._({
    required this.borders,
    required this.shading,
    required this.left,
    required this.right,
    required this.joinsAbove,
    required this.joinsBelow,
    required this.gap,
    required this.rise,
  });

  /// The frame of [paragraph] with [format], laid out [width] twips wide,
  /// between the paragraphs [previous] and [next] (null for none: a table,
  /// or the start or end of the text). Null if it has neither borders nor a
  /// background.
  static WoParagraphFrame? of(WoDocument document, WoParagraph paragraph, WoParagraphFormat format, int width,
      {WoParagraph? previous, WoParagraph? next}) {
    if (format.borders == null && format.shading == null) return null;
    final WoFormats formats = document.formats;
    final WoParagraphFormat? before = previous == null ? null : formats.paragraphFormat(previous);
    final WoParagraphFormat? after = next == null ? null : formats.paragraphFormat(next);
    final bool joinsAbove = before != null && _join(before, format);
    final bool joinsBelow = after != null && _join(format, after);
    final WoParagraphBorders? b = format.borders;
    return WoParagraphFrame._(
      borders: b,
      shading: format.shading,
      left: _leftOf(format) - sideGap - 20 * (b?.left?.space ?? 0),
      right: width - format.indentRight + sideGap + 20 * (b?.right?.space ?? 0),
      joinsAbove: joinsAbove,
      joinsBelow: joinsBelow,
      gap: joinsBelow ? _spaces(format, after).fold(0, max) : 0,
      rise: joinsAbove ? max(0, _spaces(before, format).last - _spaces(before, format).first) : 0,
    );
  }

  /// How much further out than their distance from the text the lines at the
  /// sides stand, in twips.
  static const int sideGap = 27;

  /// The borders, null for none.
  final WoParagraphBorders? borders;

  /// The background as `RRGGBB`, null for none.
  final String? shading;

  /// The left edge of the background: the inner edge of the line there.
  final int left;

  /// The right edge of the background: the inner edge of the line there.
  final int right;

  /// Whether the paragraph before is in the same box.
  final bool joinsAbove;

  /// Whether the paragraph after is in the same box.
  final bool joinsBelow;

  /// The space to the next paragraph, if that is in the same box.
  final int gap;

  /// What the space before the paragraph is more than that after the one
  /// before it: it goes below the line between them.
  final int rise;

  /// The line above the paragraph, null for none.
  WoParagraphBorder? get top => joinsAbove ? borders?.between : borders?.top;

  /// The line below the paragraph, null for none. A line between two
  /// paragraphs is the [top] of the second one.
  WoParagraphBorder? get bottom => joinsBelow ? null : borders?.bottom;

  /// The space that [top] needs above the first line, with its distance.
  int get above => _needed(top);

  /// The space needed below the last line for [bottom], or for the distance
  /// from a line between two paragraphs.
  int get below => joinsBelow ? 20 * (borders?.between?.space ?? 0) : _needed(bottom);

  static int _needed(WoParagraphBorder? border) =>
      border == null ? 0 : woBorderWidth(border.line) + 20 * border.space;

  static int _leftOf(WoParagraphFormat f) => f.indentLeft + min(0, f.indentFirstLine);

  static bool _join(WoParagraphFormat a, WoParagraphFormat b) =>
      !b.pageBreakBefore &&
      a.borders == b.borders &&
      (a.borders != null || a.shading != null && b.shading != null) &&
      _leftOf(a) == _leftOf(b) &&
      a.indentRight == b.indentRight;

  // The space after [a] and before [b], which follows it.
  static List<int> _spaces(WoParagraphFormat a, WoParagraphFormat b) {
    final bool sameStyle = a.styleId == b.styleId;
    return <int>[
      if (a.contextualSpacing && sameStyle) 0 else a.spaceAfter,
      if (b.contextualSpacing && sameStyle) 0 else b.spaceBefore,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is WoParagraphFrame &&
      other.borders == borders &&
      other.shading == shading &&
      other.left == left &&
      other.right == right &&
      other.joinsAbove == joinsAbove &&
      other.joinsBelow == joinsBelow &&
      other.gap == gap &&
      other.rise == rise;

  @override
  int get hashCode => Object.hash(borders, shading, left, right, joinsAbove, joinsBelow, gap, rise);
}

/// The lines and the spaces between them that make up [border], in twips:
/// line, space, line, … from the top or from the left. One line for most
/// styles, three for `double`, more for `triple` and those of thin and
/// thick lines.
List<int> woBorderStripes(WoBorder border) {
  // w:sz is in eighths of a point: 2.5 twips
  final int t = max(1, (border.size * 5 + 1) ~/ 2);
  final int half = max(1, t ~/ 2);
  return switch (border.style) {
    'double' => <int>[t, t, t],
    'triple' => <int>[t, t, t, t, t],
    'thinThickSmallGap' => <int>[t, 15, 15],
    'thickThinSmallGap' => <int>[15, 15, t],
    'thinThickThinSmallGap' => <int>[15, 15, t, 15, 15],
    'thinThickMediumGap' => <int>[t, half, half],
    'thickThinMediumGap' => <int>[half, half, t],
    'thinThickThinMediumGap' => <int>[half, half, t, half, half],
    'thinThickLargeGap' => <int>[30, t, 15],
    'thickThinLargeGap' => <int>[15, t, 30],
    'thinThickThinLargeGap' => <int>[15, t, 30, t, 15],
    // shown as one line as wide as the pattern
    'threeDEmboss' || 'threeDEngrave' => <int>[t + 30],
    'dashDotStroked' => <int>[2 * t],
    // a wave needs more than its line
    'wave' => <int>[t * 5 ~/ 2],
    'doubleWave' => <int>[t * 7 ~/ 2],
    _ => <int>[t],
  };
}

/// The width of [border] with all its lines in twips.
int woBorderWidth(WoBorder border) => woBorderStripes(border).fold(0, (int sum, int w) => sum + w);
