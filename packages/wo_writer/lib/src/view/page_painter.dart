// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Draws the content of a laid out page, on the screen or into a PDF.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// Draws what the layout engine placed on a page: shading, highlights, text
/// decorations, tab leaders, objects and the borders of table cells. The
/// document view and the PDF export both use it, so that they look alike;
/// they differ in how they draw text ([drawText]).
///
/// ```dart
/// painter.drawPage(page, left, top);   // the sheet itself is not drawn
/// ```
///
/// Subclasses: the view's own (fonts of the port) and `WoPdfPagePainter`
/// (embedded fonts, every character placed exactly).
abstract class WxPagePainter {
  /// Draws into [gc], where a twip is [unitsPerTwip] units long. Lines are
  /// at least [minThickness] units thick. With [wholePixels] the backgrounds
  /// of text begin and end at whole units, so that neighbours leave no gap
  /// on the screen.
  WxPagePainter(this.gc, {required this.unitsPerTwip, this.minThickness = 1, this.wholePixels = true, this.visible})
      : _shapes = WxPathPainter(isExact: !wholePixels);

  final WxPathPainter _shapes;

  /// The graphics context that is drawn into.
  final WxGraphicsContext gc;

  /// Length of a twip in the units of [gc].
  final double unitsPerTwip;

  /// Thickness of the thinnest line, in the units of [gc].
  final double minThickness;

  /// The part of the drawing that is seen, from its top to its bottom in the
  /// units of [gc]: what lies above or below is left out. Null draws all (the
  /// PDF, a picture of the page).
  final (double, double)? visible;

  // Whether what lies between [top] and [bottom] is not seen.
  bool _isHidden(double top, double bottom) {
    final (double, double)? v = visible;
    return v != null && !_isTurned && (bottom < v.$1 || top > v.$2);
  }

  /// Whether backgrounds of text are rounded to whole units.
  final bool wholePixels;

  /// Whether headers and footers are drawn in paler colours, as Word shows
  /// them while the body text is edited.
  bool get paleHeaders => false;

  /// Whether the body text and the notes are drawn in paler colours, while a
  /// header or footer is edited.
  bool get paleBody => false;

  // Whether something is being drawn in paler colours.
  bool _pale = false;

  double _pixels(int twips) => twips * unitsPerTwip;

  double _round(double v) => wholePixels ? v.roundToDouble() : v;

  /// Draws the text of [box] with its left end at [x].
  void drawText(WoLayoutBox box, double x, double baseline);

  /// The image of [picture], which will be [width] x [height] units large as a
  /// whole; null if there is none (yet): a placeholder is drawn instead.
  WxGraphicsBitmap? imageOf(WoPicture picture, double width, double height) => null;

  /// Called for the spaces between words; draws nothing.
  void drawSpace(WoLayoutBox box, double x, double baseline) {}

  /// Called for every line after its text, on a page whose top left corner is
  /// at [left], [top]: for the formatting marks of the view. Draws nothing.
  void drawMarks(WoPlacedLine placed, double left, double top) {}

  /// Draws the content of [page] with its top left corner at [left], [top]:
  /// the header and the footer (see [paleHeaders]), then the body text
  /// and the notes (see [paleBody]);
  /// [drawBehindText] is called after the backgrounds of the body text, or of
  /// [edited], a header or footer or the notes (for the selection), or of the
  /// text box [editedBox], which is drawn with the text that does not fit. It
  /// gets the place of the corner of the page, which is another one while text that is
  /// turned is drawn.
  void drawPage(WoPage page, double left, double top,
      {void Function(double left, double top)? drawBehindText, WoPlacedContent? edited, WoPlacedTextBox? editedBox}) {
    _editedBox = editedBox;
    _drawBehindBox = editedBox == null ? null : drawBehindText;
    if (editedBox != null) edited = WoPlacedContent.empty;
    _pale = paleHeaders;
    for (final WoPlacedContent content in <WoPlacedContent>[?page.header, ?page.footer]) {
      _drawContent(content, left, top, drawBehindText: identical(content, edited) ? drawBehindText : null);
    }
    _pale = paleBody;
    _drawContent(page, left, top, drawBehindText: identical(edited ?? page, page) ? drawBehindText : null);
    for (final WoColumnLine line in page.columnLines) {
      _drawColumnLine(line, left, top);
    }
    for (final WoPlacedContent content in <WoPlacedContent>[?page.footnotes, ?page.endnotes]) {
      _drawContent(content, left, top, drawBehindText: identical(content, edited) ? drawBehindText : null);
    }
    _pale = false;
  }

  // The text box that is edited, and what is drawn behind its text.
  WoPlacedTextBox? _editedBox;
  void Function(double left, double top)? _drawBehindBox;

  // The line between two columns of text, 0.75 points thick.
  void _drawColumnLine(WoColumnLine line, double left, double top) {
    final double width = max(minThickness, _pixels(15));
    gc.setPen(wxTRANSPARENT_PEN);
    _fill(_shown(0, 0, 0), left + _pixels(line.x) - width / 2, top + _pixels(line.top), width, _pixels(line.bottom - line.top));
  }

  void _drawContent(WoPlacedContent page, double left, double top, {void Function(double left, double top)? drawBehindText}) {
    gc.setPen(wxTRANSPARENT_PEN);
    _drawFloats(page, left, top, behindText: true);
    // backgrounds: table cells, paragraphs, text
    final Set<(int, int)> shaded = <(int, int)>{
      for (final WoPlacedCell cell in page.cells)
        if (cell.shading != null) (cell.x, cell.y),
    };
    for (final WoPlacedCell cell in page.cells) {
      final WxColour? colour = _optional(cell.shading);
      if (colour == null) continue;
      // A little under the coloured cell to the right and below, which is
      // drawn later: else a light line shows between them where an edge is
      // not on a whole pixel.
      final double right = shaded.contains((cell.x + cell.width, cell.y)) ? minThickness : 0;
      final double below = shaded.contains((cell.x, cell.y + cell.height)) ? minThickness : 0;
      _fill(colour, left + _pixels(cell.x), top + _pixels(cell.y), _pixels(cell.width) + right, _pixels(cell.height) + below);
    }
    final List<_ParagraphBox> boxes = _paragraphBoxes(page.lines);
    for (final _ParagraphBox box in boxes) {
      final double x = left + _pixels(box.left);
      for (final _ParagraphFill fill in box.fills) {
        final WxColour? colour = _optional(fill.colour);
        if (colour == null) continue;
        _fill(colour, x, top + _pixels(fill.top), _pixels(box.right - box.left), _pixels(fill.bottom - fill.top));
      }
    }
    for (final WoPlacedLine placed in page.lines) {
      if (!placed.clipped) _drawTextBackgrounds(placed, left, top);
    }
    drawBehindText?.call(left, top);
    for (final WoPlacedLine placed in page.lines) {
      if (placed.clipped) continue;
      _behindText = placed.layout.format.shading ?? placed.cellShading;
      for (final WoLayoutBox box in placed.line.boxes) {
        final double x = left + _pixels(placed.x + box.x);
        final double baseline = top + _pixels(placed.y + placed.line.baseline - box.baselineShift);
        switch (box.kind) {
          case WoBoxKind.text || WoBoxKind.hyphen || WoBoxKind.label:
            // no character reaches further than 1.5 times the font size
            final double reach = _pixels(box.fontSize * 15);
            if (box.text.isNotEmpty && !_isHidden(baseline - reach, baseline + reach)) drawText(box, x, baseline);
          case WoBoxKind.tab:
            if (box.leader != null) _drawLeader(box, x, baseline);
          case WoBoxKind.object:
            _drawObject(box, x, baseline);
          case WoBoxKind.space:
            drawSpace(box, x, baseline);
        }
      }
      _drawLines(placed, left, top);
      _drawChanges(placed, page.cells, left, top);
      final double lineTop = top + _pixels(placed.y);
      if (!_isHidden(lineTop, lineTop + _pixels(placed.line.height))) drawMarks(placed, left, top);
    }
    for (final _ParagraphBox box in boxes) {
      if (box.borders != null) _drawParagraphBorders(box, left, top);
    }
    _drawBorders(page.cells, left, top);
    _drawFloats(page, left, top, behindText: false);
  }

  // The floating objects behind or in front of the text, the lowest first.
  void _drawFloats(WoPlacedContent page, double left, double top, {required bool behindText}) {
    if (page.floats.isEmpty) return;
    for (final WoPlacedFloat f in woFloatsInOrder(page, behindText: behindText)) {
      // what cannot be drawn (charts, SmartArt): a placeholder only where the
      // text leaves room for it
      final bool isShape = f.object.shape != null;
      if (f.object.picture == null && !isShape && f.floating.wrap == WoWrap.none) continue;
      final double x = left + _pixels(f.x);
      final double y = top + _pixels(f.y);
      final double height = _pixels(f.height);
      if (isShape) {
        _drawShape(f.box, x, y, _pixels(f.width), height);
        continue;
      }
      if (_isHidden(y, y + height)) continue;
      _drawPictureBox(f.object.picture, x, y, _pixels(f.width), height, cross: true);
    }
  }

  // ---- borders of paragraphs

  // The boxes around the paragraphs of [lines] that have borders or a
  // background: one for neighbours that share it, see [WoParagraphFrame].
  static List<_ParagraphBox> _paragraphBoxes(List<WoPlacedLine> lines) {
    final List<_ParagraphBox> result = <_ParagraphBox>[];
    WoPlacedLine? before;
    for (final WoPlacedLine placed in lines) {
      final WoParagraphFrame? frame = placed.layout.frame;
      if (frame == null || placed.clipped) {
        before = null;
        continue;
      }
      final WoLayoutLine line = placed.line;
      final WoPlacedLine? b = before;
      final bool joined = b != null &&
          b.x == placed.x &&
          b.y < placed.y &&
          (b.paragraph == placed.paragraph ||
              frame.joinsAbove && b.layout.frame!.joinsBelow && identical(b.line, b.layout.lines.last));
      final int bottom =
          placed.y + line.height + (identical(line, placed.layout.lines.last) ? frame.gap : 0);
      if (!joined) {
        result.add(_ParagraphBox(frame.borders, placed.x + frame.left, placed.x + frame.right, placed.y));
      }
      final _ParagraphBox box = result.last;
      final WoParagraphBorder? above = line.borderAbove > 0 ? frame.top : null;
      if (above != null) {
        final int inner = placed.y + woBorderWidth(above.line);
        if (joined) {
          box.between.add((border: above.line, at: inner - frame.rise));
        } else {
          // (at the top of a page also the line between two paragraphs)
          box.topLine = (border: above.line, at: inner);
        }
      }
      final WoParagraphBorder? below = line.borderBelow > 0 ? frame.bottom : null;
      box.bottom = bottom;
      if (below != null) {
        box.bottomLine = (border: below.line, at: bottom - woBorderWidth(below.line));
      }
      final String? colour = frame.shading;
      if (colour != null) {
        final _ParagraphFill? last = box.fills.lastOrNull;
        if (joined && last != null && last.colour == colour && last.bottom >= placed.y - 1) {
          last.bottom = bottom;
        } else {
          box.fills.add(_ParagraphFill(colour, placed.y, bottom));
        }
      }
      before = placed;
    }
    return result;
  }

  // The lines of [border] with the distances of their edges from its inner
  // edge, outermost first. [outerFirst]: whether the first line given is the
  // outer one (at the top and on the left).
  List<(double, double)> _stripes(WoBorder border, {required bool outerFirst}) {
    List<int> widths = woBorderStripes(border);
    if (outerFirst) widths = widths.reversed.toList();
    final double thinnest = _pixels(widths.reduce(min));
    // several lines need their space on the screen, too
    final double scale = thinnest < minThickness ? minThickness / thinnest : 1;
    final List<(double, double)> result = <(double, double)>[];
    double at = 0;
    for (int i = 0; i < widths.length; i++) {
      final double end = at + _pixels(widths[i]) * scale;
      if (i.isEven) result.add((at, end));
      at = end;
    }
    return result.reversed.toList();
  }

  void _drawParagraphBorders(_ParagraphBox box, double left, double top) {
    final WoParagraphBorders borders = box.borders!;
    final double x1 = left + _pixels(box.left);
    final double x2 = left + _pixels(box.right);
    const List<(double, double)> none = <(double, double)>[];
    final WoBorder? leftBorder = borders.left?.line;
    final WoBorder? rightBorder = borders.right?.line;
    final List<(double, double)> l = leftBorder == null ? none : _stripes(leftBorder, outerFirst: true);
    final List<(double, double)> r = rightBorder == null ? none : _stripes(rightBorder, outerFirst: false);
    // how far line [i] of a side goes out at a corner: to the same line of
    // the other side
    double reach(List<(double, double)> stripes, int i) =>
        stripes.isEmpty ? 0 : stripes[min(i, stripes.length - 1)].$2;

    void line(WoBorder border, double a, double b, double from, double to, {required bool horizontal}) {
      final double at = (a + b) / 2;
      final bool wave = border.style == 'wave' || border.style == 'doubleWave';
      final double thickness = wave ? _pixels((border.size * 5 + 1) ~/ 2) : (b - a).abs();
      final String kind = woBorderStripes(border).length > 1 ? 'single' : _borderKind(border);
      if (horizontal) {
        _decorationLine(kind, colourOf(border.color), from, to, at, thickness);
      } else {
        _verticalLine(kind, colourOf(border.color), at, from, to, thickness);
      }
    }

    // a line from side to side with its inner edge at [y]; [out]: -1 at the
    // top, 1 at the bottom
    List<(double, double)> across(_BorderLine? edge, int out, {bool corners = true}) {
      if (edge == null) return none;
      final List<(double, double)> stripes = _stripes(edge.border, outerFirst: out < 0);
      final double y = top + _pixels(edge.at);
      for (int i = 0; i < stripes.length; i++) {
        final (double a, double b) = stripes[i];
        line(edge.border, y + out * a, y + out * b, x1 - (corners ? reach(l, i) : 0), x2 + (corners ? reach(r, i) : 0),
            horizontal: true);
      }
      return stripes;
    }

    final List<(double, double)> t = across(box.topLine, -1);
    final List<(double, double)> b = across(box.bottomLine, 1);
    for (final _BorderLine between in box.between) {
      across(between, -1, corners: false);
    }
    final double y1 = top + _pixels(box.topLine?.at ?? box.top);
    final double y2 = top + _pixels(box.bottomLine?.at ?? box.bottom);
    for (int i = 0; i < l.length; i++) {
      line(leftBorder!, x1 - l[i].$1, x1 - l[i].$2, y1 - reach(t, i), y2 + reach(b, i), horizontal: false);
    }
    for (int i = 0; i < r.length; i++) {
      line(rightBorder!, x2 + r[i].$1, x2 + r[i].$2, y1 - reach(t, i), y2 + reach(b, i), horizontal: false);
    }
  }

  // How [_decorationLine] and [_verticalLine] call the style of [border].
  static String _borderKind(WoBorder border) => switch (border.style) {
        'double' || 'triple' => 'double',
        'dotted' => 'dotted',
        'dashed' || 'dashSmallGap' => 'dash',
        'dotDash' || 'dashDotStroked' => 'dotDash',
        'dotDotDash' => 'dotDotDash',
        'wave' || 'doubleWave' => 'wave',
        _ => 'single',
      };

  // ---- decorations

  // Highlight colours of Word (`w:highlight`).
  static const Map<String, String> _highlights = <String, String>{
    'yellow': 'FFFF00', 'green': '00FF00', 'cyan': '00FFFF', 'magenta': 'FF00FF', 'blue': '0000FF',
    'red': 'FF0000', 'darkBlue': '000080', 'darkCyan': '008080', 'darkGreen': '008000',
    'darkMagenta': '800080', 'darkRed': '800000', 'darkYellow': '808000', 'darkGray': '808080',
    'lightGray': 'C0C0C0', 'black': '000000', 'white': 'FFFFFF',
  };

  void _fill(WxColour colour, double x, double y, double width, double height) {
    if (_isHidden(y, y + height)) return;
    gc.setBrush(WxBrush(colour));
    gc.drawRectangle(x, y, width, height);
  }

  // The boxes of a line that text decorations cover: all but the spaces
  // at its end (which hang over the margin).
  static int _decoratedEnd(List<WoLayoutBox> boxes) {
    int end = boxes.length;
    while (end > 0 && boxes[end - 1].kind == WoBoxKind.space) {
      end--;
    }
    return end;
  }

  // Shading and highlight of the text, from the ascent to the descent of
  // its font (shading first, the highlight above it, as in Word).
  void _drawTextBackgrounds(WoPlacedLine placed, double left, double top) {
    final List<WoLayoutBox> boxes = placed.line.boxes;
    final int end = _decoratedEnd(boxes);
    for (int i = 0; i < end; i++) {
      final WoLayoutBox box = boxes[i];
      if (box.kind == WoBoxKind.object) continue;
      final WoRunFormat format = box.format;
      final String? highlight = format.highlight == null ? null : _highlights[format.highlight];
      if (format.shading == null && highlight == null) continue;
      final WoFontMetrics m = box.metrics;
      final int baseline = placed.y + placed.line.baseline - box.baselineShift;
      final WoFontHeight h = woLayoutFontHeight(format.font) ??
          (ascent: m.winAscent * 2048 ~/ m.unitsPerEm, descent: m.winDescent * 2048 ~/ m.unitsPerEm);
      final double y = top + _pixels(baseline - (h.ascent * box.fontSize * 10 + 1024) ~/ 2048);
      final double height = _pixels(((h.ascent + h.descent) * box.fontSize * 10 + 1024) ~/ 2048);
      final double x = left + _pixels(placed.x + box.x);
      // round to whole pixels so that neighbouring boxes leave no gap
      final double w = _round(left + _pixels(placed.x + box.x + box.width)) - _round(x);
      for (final String? colour in <String?>[format.shading, highlight]) {
        final WxColour? c = _optional(colour);
        if (c != null) _fill(c, _round(x), y, w, height);
      }
    }
  }

  // Underline and strikethrough of a line. Neighbouring boxes with the same
  // line are drawn as one, so that dashes and waves go on across them.
  void _drawLines(WoPlacedLine placed, double left, double top) {
    final List<WoLayoutBox> boxes = placed.line.boxes;
    final int end = _decoratedEnd(boxes);
    // pending underline: kind, colour, top and thickness in twips, from, to
    (String, WxColour, int, int, int, int)? pending;
    void flush() {
      final (String, WxColour, int, int, int, int)? p = pending;
      pending = null;
      if (p == null) return;
      _decorationLine(p.$1, p.$2, left + _pixels(placed.x + p.$5), left + _pixels(placed.x + p.$6),
          top + _pixels(p.$3) + _pixels(p.$4) / 2, _pixels(p.$4));
    }

    for (int i = 0; i < end; i++) {
      final WoLayoutBox box = boxes[i];
      final WoRunFormat format = box.format;
      final String? kind = format.underline;
      final bool covered = kind != null &&
          box.kind != WoBoxKind.object &&
          (kind != 'words' || box.kind == WoBoxKind.text || box.kind == WoBoxKind.hyphen);
      if (covered) {
        // at the baseline of the line (not raised with superscript), with
        // the metrics of the run's size
        final WoFontMetrics m = box.metrics;
        final int thickness = m.unitsToTwips(m.underlineThickness, format.fontSize);
        final int y = placed.y + placed.line.baseline - m.unitsToTwips(m.underlinePosition, format.fontSize);
        final WxColour colour = format.underlineColor == null ? textColour(format) : colourOf(format.underlineColor);
        final (String, WxColour, int, int, int, int)? p = pending;
        if (p != null && p.$1 == kind && p.$2 == colour && p.$6 == box.x) {
          // the thickest and lowest line of the group
          pending = (kind, colour, y > p.$3 ? y : p.$3, thickness > p.$4 ? thickness : p.$4, p.$5, box.x + box.width);
        } else {
          flush();
          pending = (kind, colour, y, thickness, box.x, box.x + box.width);
        }
      } else {
        flush();
      }
      if ((format.strike || format.doubleStrike) && box.kind != WoBoxKind.object && box.width > 0) {
        final WoFontMetrics m = box.metrics;
        final int size = m.unitsToTwips(m.strikeoutSize, box.fontSize);
        final int y = placed.y + placed.line.baseline - box.baselineShift - m.unitsToTwips(m.strikeoutPosition, box.fontSize);
        final double x1 = left + _pixels(placed.x + box.x);
        final double x2 = left + _pixels(placed.x + box.x + box.width);
        final WxColour colour = textColour(format);
        if (format.doubleStrike) {
          _decorationLine('single', colour, x1, x2, top + _pixels(y - size), _pixels(size));
          _decorationLine('single', colour, x1, x2, top + _pixels(y + size), _pixels(size));
        } else {
          _decorationLine('single', colour, x1, x2, top + _pixels(y), _pixels(size));
        }
      }
    }
    flush();
  }

  // Tracked changes: a paragraph mark that was inserted or deleted, a line
  // through deleted pictures, and the bar beside the line, a quarter of an
  // inch from the text or the table.
  void _drawChanges(WoPlacedLine placed, List<WoPlacedCell> cells, double left, double top) {
    final WoLayoutLine line = placed.line;
    if (!line.isChanged) return;
    final double baseline = top + _pixels(placed.y + line.baseline);
    final WoLayoutBox? mark = line.trackedMark;
    if (mark != null) {
      final double x = left + _pixels(placed.x + mark.x);
      final double y = baseline - _pixels(mark.baselineShift);
      final double reach = _pixels(mark.fontSize * 15);
      if (!_isHidden(y - reach, y + reach)) drawText(mark, x, y);
      if (mark.isDeleted) {
        final double size = _pixels(mark.metrics.unitsToTwips(mark.metrics.strikeoutSize, mark.fontSize));
        final double up = _pixels(mark.metrics.unitsToTwips(mark.metrics.strikeoutPosition, mark.fontSize));
        _decorationLine('single', textColour(mark.format), x, x + _pixels(mark.width), y - up, size);
      }
    }
    for (final WoLayoutBox box in line.boxes) {
      if (!box.isDeleted || box.kind != WoBoxKind.object) continue;
      final double x = left + _pixels(placed.x + box.x);
      final double height = _pixels(box.objectHeight);
      if (_isHidden(baseline - height, baseline)) continue;
      gc.setPen(WxPen(textColour(box.format), width: max(1, (2 * minThickness).round())));
      gc.strokeLine(x, baseline - height, x + _pixels(box.width), baseline);
      gc.setPen(wxTRANSPARENT_PEN);
    }
    final double width = max(minThickness, _pixels(15));
    _fill(_shown(0x80, 0x80, 0x80), _round(left + _pixels(_leftOf(placed, cells) - 360)), top + _pixels(placed.y), width,
        _pixels(line.height));
  }

  // The left edge of [placed], or of the table row that holds it.
  static int _leftOf(WoPlacedLine placed, List<WoPlacedCell> cells) {
    bool inRow(WoPlacedCell c) => c.y <= placed.y && placed.y < c.y + c.height;
    // (the cells of a nested table come after the one that holds it)
    WoPlacedCell? cell;
    for (final WoPlacedCell c in cells) {
      if (inRow(c) && c.x <= placed.x && placed.x < c.x + c.width) {
        cell = c;
        break;
      }
    }
    if (cell == null) return placed.x;
    int x = cell.x;
    for (bool moved = true; moved;) {
      moved = false;
      for (final WoPlacedCell c in cells) {
        if (!inRow(c) || c.x >= x || (c.x + c.width - x).abs() > 2) continue;
        x = c.x;
        moved = true;
      }
    }
    return x;
  }

  // A horizontal line from [x1] to [x2] centred on [y] in the style of an
  // underline (`single`, `double`, `thick`, `dotted`, `dash`, `wave`, …;
  // `…Heavy` thick), at least [minThickness] thick. Lines are filled
  // rectangles, so that thin lines keep their width at every zoom.
  void _decorationLine(String kind, WxColour colour, double x1, double x2, double y, double thickness) {
    if (x2 <= x1) return;
    final bool heavy = kind == 'thick' || kind.endsWith('Heavy');
    final double wanted = heavy ? 2 * thickness : thickness;
    final double t = wanted < minThickness ? minThickness : wanted;
    // (two lines or a wave reach further than one line)
    if (_isHidden(y - 4 * t, y + 4 * t)) return;
    gc.setBrush(WxBrush(colour));
    void segment(double a, double b, double yy) {
      if (b > x2) b = x2;
      if (b > a) gc.drawRectangle(a, yy - t / 2, b - a, t);
    }

    // dash and gap lengths in multiples of the thickness
    final List<double>? pattern = switch (kind) {
      'dotted' || 'dottedHeavy' => <double>[1, 1],
      'dash' || 'dashedHeavy' => <double>[4, 2],
      'dashLong' || 'dashLongHeavy' => <double>[8, 3],
      'dotDash' || 'dashDotHeavy' => <double>[4, 2, 1, 2],
      'dotDotDash' || 'dashDotDotHeavy' => <double>[4, 2, 1, 2, 1, 2],
      _ => null,
    };
    if (kind == 'double') {
      // as in Word: two lines of half the thickness
      final double thin = max(t / 2, minThickness);
      final double apart = max(0.6 * t, thin);
      gc.drawRectangle(x1, y - apart - thin / 2, x2 - x1, thin);
      gc.drawRectangle(x1, y + apart - thin / 2, x2 - x1, thin);
    } else if (kind.startsWith('wav')) {
      final double amplitude = t * 1.5;
      final double step = t * 3;
      final List<WxRealPoint> points = <WxRealPoint>[];
      bool up = true;
      for (double x = x1; x <= x2 + step / 2; x += step) {
        points.add(WxRealPoint(x > x2 ? x2 : x, y + (up ? -amplitude : amplitude) / 2));
        up = !up;
      }
      gc.setPen(WxPen(colour, width: t.round() < 1 ? 1 : t.round()));
      gc.strokeLines(points);
      if (kind == 'wavyDouble') {
        gc.strokeLines(<WxRealPoint>[for (final WxRealPoint p in points) WxRealPoint(p.x, p.y + 2 * t)]);
      }
      gc.setPen(wxTRANSPARENT_PEN);
    } else if (pattern != null) {
      double x = x1;
      int k = 0;
      while (x < x2) {
        final double length = pattern[k % pattern.length] * t;
        if (k.isEven) segment(x, x + length, y);
        x += length;
        k++;
      }
    } else {
      segment(x1, x2, y);
    }
  }

  // The leader of a tab: dots, hyphens or middle dots repeated across it at
  // the advance of that character, or a line for underscore and heavy.
  // The marks are small rectangles rather than text, so that they do not
  // depend on how a port draws the character (fallback fonts).
  void _drawLeader(WoLayoutBox box, double x, double baseline) {
    final double width = _pixels(box.width);
    if (width < 1) return;
    final double reach = _pixels(box.fontSize * 15);
    if (_isHidden(baseline - reach, baseline + reach)) return;
    final WoRunFormat format = box.format;
    final WoFontMetrics m = box.metrics;
    final WxColour colour = textColour(format);
    double units(int u) => _pixels(m.unitsToTwips(u, box.fontSize));
    if (box.leader == 'underscore' || box.leader == 'heavy') {
      final double t = _pixels(m.unitsToTwips(m.underlineThickness, format.fontSize));
      final double y = baseline + _pixels(-m.unitsToTwips(m.underlinePosition, format.fontSize)) + t / 2;
      _decorationLine(box.leader == 'heavy' ? 'thick' : 'single', colour, x, x + width, y, t);
      return;
    }
    final String c = box.leader == 'hyphen' ? '-' : (box.leader == 'middleDot' ? '\u00B7' : '.');
    final double pitch = units(m.widthOf(c));
    if (pitch <= 0) return;
    // a dot of about a tenth of an em, a hyphen a third of an em long
    double dot = units(m.unitsPerEm ~/ 11);
    if (dot < minThickness) dot = minThickness;
    final double markWidth = box.leader == 'hyphen' ? pitch * 0.6 : dot;
    final double markY = box.leader == 'dot' ? baseline - dot : baseline - units(m.xHeight ~/ 2) - dot / 2;
    // a little space before the text after the tab, as in Word
    final int count = ((width - pitch / 2) / pitch).floor();
    if (count <= 0) return;
    final double start = x + width - pitch / 2 - count * pitch;
    gc.setBrush(WxBrush(colour));
    for (int k = 0; k < count; k++) {
      final double cx = start + k * pitch + pitch / 2;
      gc.drawRectangle(cx - markWidth / 2, markY, markWidth, dot);
    }
  }

  // Draws [image] into the box, cropped, mirrored and turned as [picture]
  // says.
  void _drawPicture(WoPicture picture, WxGraphicsBitmap image, double x, double y, double width, double height) {
    final ({double left, double top, double right, double bottom}) crop = picture.crop;
    final bool cropped = crop.left != 0 || crop.top != 0 || crop.right != 0 || crop.bottom != 0;
    final bool turned = picture.rotation != 0 || picture.flipHorizontal || picture.flipVertical;
    // the picture before it is turned
    final double w = picture.isSideways ? height : width;
    final double h = picture.isSideways ? width : height;
    if (turned || cropped) gc.pushState();
    double left = x;
    double top = y;
    if (turned) {
      gc.translate(x + width / 2, y + height / 2);
      gc.rotate(picture.rotation * pi / 180);
      gc.scale(picture.flipHorizontal ? -1 : 1, picture.flipVertical ? -1 : 1);
      left = -w / 2;
      top = -h / 2;
    }
    if (cropped) gc.clip(left, top, w, h);
    final (width: double wholeWidth, height: double wholeHeight) = picture.wholeSize(width, height);
    gc.drawBitmap(image, left - crop.left * wholeWidth, top - crop.top * wholeHeight, wholeWidth, wholeHeight);
    if (turned || cropped) gc.popState();
    if (_pale) {
      gc.setBrush(WxBrush(WxColour(255, 255, 255, alpha: 140)));
      gc.drawRectangle(x, y, width, height);
    }
  }

  // A picture, or a placeholder for a drawing: a grey box with a cross, as large as the
  // drawing; a small frame for objects without a size (symbols, footnote
  // references). Floating ones are drawn by [_drawFloats].
  void _drawObject(WoLayoutBox box, double x, double baseline) {
    final WoObject? object = box.object;
    if (object != null && object.isFloating) return;
    if (object != null && (object.kind == 'separator' || object.kind == 'continuationSeparator')) {
      // the line above notes: half a point, a fifth of the font size above
      // the baseline
      _fill(colourOf(null), x, _round(baseline - _pixels(box.fontSize * 2 + 5)), _pixels(box.width), max(_pixels(10), minThickness));
      return;
    }
    final double width = _pixels(box.width);
    final int heightTwips = box.objectHeight > 0
        ? box.objectHeight
        : box.metrics.unitsToTwips(box.metrics.capHeight, box.fontSize);
    final double height = _pixels(heightTwips);
    final double y = baseline - height;
    if (object?.shape != null) {
      _drawShape(box, x, y, width, height);
      return;
    }
    if (width < 1 || height < 1) return;
    if (_isHidden(y, baseline)) return;
    _drawPictureBox(object?.picture, x, y, width, height, cross: box.objectHeight > 0);
  }

  // Whether what is drawn now is turned: then it is not known what of it is
  // hidden.
  bool _isTurned = false;

  // The outlines of shapes, read once.
  static final Expando<WoDrawing> _outlines = Expando<WoDrawing>();

  // The parts of the shape that [box] stands for, whose box has its top left
  // corner at [x], [y].
  void _drawShape(WoLayoutBox box, double x, double y, double width, double height) {
    // (turned parts, tips of callouts and the like reach beyond it)
    final double reach = max(width, height);
    if (_isHidden(y - reach, y + height + reach)) return;
    final List<WoPlacedShapeText> texts = box.shapeTexts;
    for (final WoShapePart part in box.object!.shape!.parts) {
      final double cx = x + part.centerX * unitsPerTwip;
      final double cy = y + part.centerY * unitsPerTwip;
      final String? svg = part.svg;
      if (svg != null) {
        final WoDrawing? drawing = _outlines[part] ??= WoDrawing.parse(svg);
        if (drawing == null) continue;
        final WoDrawingMatrix matrix = WoDrawingMatrix.translation(cx, cy)
            .times(WoDrawingMatrix.rotation(part.rotation))
            .times(WoDrawingMatrix.scaling(
                part.flipHorizontal ? -unitsPerTwip : unitsPerTwip, part.flipVertical ? -unitsPerTwip : unitsPerTwip))
            .times(WoDrawingMatrix.translation(-part.width / 2, -part.height / 2));
        _shapes.paint(gc, drawing.items, matrix, opacity: _pale ? 0.5 : 1);
        gc.setPen(wxTRANSPARENT_PEN);
        continue;
      }
      final WoPicture? picture = part.picture;
      final WoPlacedShapeText? text = texts.where((WoPlacedShapeText t) => identical(t.part, part)).firstOrNull;
      if (picture == null && text == null) continue;
      final double w = part.width * unitsPerTwip;
      final double h = part.height * unitsPerTwip;
      final bool turned = part.rotation != 0 || part.flipHorizontal || part.flipVertical;
      final bool wasTurned = _isTurned;
      if (turned) {
        gc.pushState();
        gc.translate(cx, cy);
        gc.rotate(part.rotation * pi / 180);
        gc.scale(part.flipHorizontal ? -1 : 1, part.flipVertical ? -1 : 1);
        _isTurned = true;
      }
      final double left = turned ? -w / 2 : cx - w / 2;
      final double top = turned ? -h / 2 : cy - h / 2;
      if (picture != null) {
        _drawPictureBox(picture, left, top, w, h, cross: true);
      } else {
        final String? before = _shapeColour;
        final String? behind = _behindText;
        _shapeColour = text!.text.color;
        final WoPlacedTextBox? edited = _editedBox;
        if (edited != null && identical(edited.text, text)) {
          // (its places count from the corner of the page)
          _drawContent(edited.content, left - (edited.x - part.width / 2) * unitsPerTwip,
              top - (edited.y - part.height / 2) * unitsPerTwip, drawBehindText: _drawBehindBox);
        } else {
          _drawContent(text.content, left, top);
        }
        _shapeColour = before;
        _behindText = behind;
      }
      if (turned) gc.popState();
      _isTurned = wasTurned;
    }
  }

  // The colour of text in the shape that is being drawn, if it has none of
  // its own.
  String? _shapeColour;

  void _drawPictureBox(WoPicture? picture, double x, double y, double width, double height, {required bool cross}) {
    if (width < 1 || height < 1) return;
    final ({double width, double height})? whole = picture?.wholeSize(width, height);
    final WxGraphicsBitmap? image = picture == null ? null : imageOf(picture, whole!.width, whole.height);
    if (image != null) {
      _drawPicture(picture!, image, x, y, width, height);
      return;
    }
    gc.setPen(WxPen(WxColour(0xa0, 0xa0, 0xa0), width: minThickness.round()));
    gc.setBrush(WxBrush(WxColour(0xf0, 0xf0, 0xf0)));
    gc.drawRectangle(x, y, width, height);
    if (cross) {
      gc.strokeLine(x, y, x + width, y + height);
      gc.strokeLine(x, y + height, x + width, y);
    }
    gc.setPen(wxTRANSPARENT_PEN);
  }

  // The borders of the table cells, centred on their edges. Neighbours may
  // have different ones for the edge between them: the wider one is drawn
  // last.
  void _drawBorders(List<WoPlacedCell> cells, double left, double top) {
    final Map<int, List<void Function()>> bySize = <int, List<void Function()>>{};
    for (final WoPlacedCell cell in cells) {
      _cellBorders(cell, left, top, (int size, void Function() draw) => (bySize[size] ??= <void Function()>[]).add(draw));
    }
    for (final int size in bySize.keys.toList()..sort()) {
      for (final void Function() draw in bySize[size]!) {
        draw();
      }
    }
  }

  void _cellBorders(WoPlacedCell cell, double left, double top, void Function(int size, void Function() draw) add) {
    final double x1 = left + _pixels(cell.x);
    final double y1 = top + _pixels(cell.y);
    final double x2 = left + _pixels(cell.x + cell.width);
    final double y2 = top + _pixels(cell.y + cell.height);
    void edge(WoBorder? border, bool horizontal, double at, double from, double to) {
      if (!woBorderVisible(border)) return;
      final WoBorder b = border!;
      // w:sz is in eighths of a point: 2.5 twips
      final double t = _pixels((b.size * 5 + 1) ~/ 2);
      final WxColour colour = colourOf(b.color);
      final String kind = _borderKind(b);
      add(b.size, () {
        if (horizontal) {
          _decorationLine(kind, colour, from, to, at, t);
        } else {
          _verticalLine(kind, colour, at, from, to, t);
        }
      });
    }

    // horizontal lines go to the outer side of the vertical ones
    double half(WoBorder? border) => woBorderVisible(border) ? _pixels((border!.size * 5 + 1) ~/ 2) / 2 : 0;
    final double from = x1 - half(cell.borders.left);
    final double to = x2 + half(cell.borders.right);
    edge(cell.borders.top, true, y1, from, to);
    edge(cell.borders.bottom, true, y2, from, to);
    edge(cell.borders.left, false, x1, y1, y2);
    edge(cell.borders.right, false, x2, y1, y2);
  }

  // A vertical border line (single, double or dashed) centred on [x].
  void _verticalLine(String kind, WxColour colour, double x, double y1, double y2, double thickness) {
    if (_isHidden(y1, y2)) return;
    final double t = thickness < minThickness ? minThickness : thickness;
    gc.setBrush(WxBrush(colour));
    if (kind == 'double') {
      gc.drawRectangle(x - 1.5 * t, y1, t, y2 - y1);
      gc.drawRectangle(x + 0.5 * t, y1, t, y2 - y1);
      return;
    }
    final List<double>? pattern = switch (kind) {
      'dotted' => <double>[1, 1],
      'dash' => <double>[4, 2],
      'dotDash' => <double>[4, 2, 1, 2],
      'dotDotDash' => <double>[4, 2, 1, 2, 1, 2],
      _ => null,
    };
    if (pattern == null) {
      gc.drawRectangle(x - t / 2, y1, t, y2 - y1);
      return;
    }
    double y = y1;
    int k = 0;
    while (y < y2) {
      final double length = pattern[k % pattern.length] * t;
      if (k.isEven) gc.drawRectangle(x - t / 2, y, t, (y + length > y2 ? y2 : y + length) - y);
      y += length;
      k++;
    }
  }

  // ---- colours

  WxColour? _optional(String? rgb) => rgb == null || rgb.length != 6 ? null : colourOf(rgb);

  // The background of the line being drawn (paragraph or table cell).
  String? _behindText;

  /// The colour of text with [format]. The automatic colour is black, on a
  /// dark background white, as in Word: there on 0000FF, but not on FF0000.
  WxColour textColour(WoRunFormat format) {
    if (format.color != null) return colourOf(format.color);
    if (_shapeColour != null) return colourOf(_shapeColour);
    final int? behind = int.tryParse(format.shading ?? _behindText ?? '', radix: 16);
    if (behind == null) return _shown(0, 0, 0);
    final int brightness = (299 * ((behind >> 16) & 0xff) + 587 * ((behind >> 8) & 0xff) + 114 * (behind & 0xff)) ~/ 1000;
    return brightness <= 60 ? wxWHITE : _shown(0, 0, 0);
  }

  /// The colour of [rgb] (`RRGGBB` as in the document), black for null or
  /// `auto`.
  WxColour colourOf(String? rgb) {
    if (rgb == null || rgb.length != 6) return _shown(0, 0, 0);
    final int? value = int.tryParse(rgb, radix: 16);
    if (value == null) return _shown(0, 0, 0);
    return _shown((value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff);
  }

  // A colour, paler in headers and footers ([paleHeaders]): half way to
  // white.
  WxColour _shown(int red, int green, int blue) => _pale
      ? WxColour((red + 255) ~/ 2, (green + 255) ~/ 2, (blue + 255) ~/ 2)
      : WxColour(red, green, blue);
}

// A horizontal border with its inner edge (that to the text below it, at the
// bottom to the text above it) at [at] twips from the top of the page.
typedef _BorderLine = ({WoBorder border, int at});

// The background of a paragraph, from [top] to [bottom].
class _ParagraphFill {
  _ParagraphFill(this.colour, this.top, this.bottom);

  final String colour;
  final int top;
  int bottom;
}

// The box around one or more paragraphs on a page, in twips: [left] and
// [right] are the inner edges of the lines at the sides.
class _ParagraphBox {
  _ParagraphBox(this.borders, this.left, this.right, this.top) : bottom = top;

  final WoParagraphBorders? borders;
  final int left;
  final int right;
  final int top;
  int bottom;
  _BorderLine? topLine;
  _BorderLine? bottomLine;
  final List<_BorderLine> between = <_BorderLine>[];
  final List<_ParagraphFill> fills = <_ParagraphFill>[];
}
