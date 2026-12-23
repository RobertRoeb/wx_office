// Draws the content of a laid out page, on the screen or into a PDF.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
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
  WxPagePainter(this.gc, {required this.unitsPerTwip, this.minThickness = 1, this.wholePixels = true});

  /// The graphics context that is drawn into.
  final WxGraphicsContext gc;

  /// Length of a twip in the units of [gc].
  final double unitsPerTwip;

  /// Thickness of the thinnest line, in the units of [gc].
  final double minThickness;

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

  /// The image of [picture], null if there is none (yet): a placeholder is
  /// drawn instead.
  WxGraphicsBitmap? imageOf(WoPicture picture) => null;

  /// Called for the spaces between words; draws nothing.
  void drawSpace(WoLayoutBox box, double x, double baseline) {}

  /// Draws the content of [page] with its top left corner at [left], [top]:
  /// the header and the footer (see [paleHeaders]), then the body text
  /// and the notes (see [paleBody]);
  /// [drawBehindText] is called after the backgrounds of the body text, or of
  /// [edited], a header or footer (for the selection).
  void drawPage(WoPage page, double left, double top, {void Function()? drawBehindText, WoPlacedContent? edited}) {
    _pale = paleHeaders;
    for (final WoPlacedContent content in <WoPlacedContent>[?page.header, ?page.footer]) {
      _drawContent(content, left, top, drawBehindText: identical(content, edited) ? drawBehindText : null);
    }
    _pale = paleBody;
    _drawContent(page, left, top, drawBehindText: edited == null ? drawBehindText : null);
    for (final WoColumnLine line in page.columnLines) {
      _drawColumnLine(line, left, top);
    }
    if (page.footnotes != null) _drawContent(page.footnotes!, left, top);
    if (page.endnotes != null) _drawContent(page.endnotes!, left, top);
    _pale = false;
  }

  // The line between two columns of text, 0.75 points thick.
  void _drawColumnLine(WoColumnLine line, double left, double top) {
    final double width = max(minThickness, _pixels(15));
    gc.setPen(wxTRANSPARENT_PEN);
    _fill(_shown(0, 0, 0), left + _pixels(line.x) - width / 2, top + _pixels(line.top), width, _pixels(line.bottom - line.top));
  }

  void _drawContent(WoPlacedContent page, double left, double top, {void Function()? drawBehindText}) {
    gc.setPen(wxTRANSPARENT_PEN);
    // backgrounds: table cells, paragraphs, text
    for (final WoPlacedCell cell in page.cells) {
      final WxColour? colour = _optional(cell.shading);
      if (colour == null) continue;
      _fill(colour, left + _pixels(cell.x), top + _pixels(cell.y), _pixels(cell.width), _pixels(cell.height));
    }
    for (final WoPlacedLine placed in page.lines) {
      final WoParagraphFormat format = placed.layout.format;
      final WxColour? colour = _optional(format.shading);
      if (colour == null || placed.clipped) continue;
      final int x = placed.x + format.indentLeft;
      final int right = placed.x + placed.layout.width - format.indentRight;
      _fill(colour, left + _pixels(x), top + _pixels(placed.y), _pixels(right - x), _pixels(placed.line.height));
    }
    for (final WoPlacedLine placed in page.lines) {
      if (!placed.clipped) _drawTextBackgrounds(placed, left, top);
    }
    drawBehindText?.call();
    for (final WoPlacedLine placed in page.lines) {
      if (placed.clipped) continue;
      _behindText = placed.layout.format.shading ?? placed.cellShading;
      for (final WoLayoutBox box in placed.line.boxes) {
        final double x = left + _pixels(placed.x + box.x);
        final double baseline = top + _pixels(placed.y + placed.line.baseline - box.baselineShift);
        switch (box.kind) {
          case WoBoxKind.text || WoBoxKind.hyphen || WoBoxKind.label:
            if (box.text.isNotEmpty) drawText(box, x, baseline);
          case WoBoxKind.tab:
            if (box.leader != null) _drawLeader(box, x, baseline);
          case WoBoxKind.object:
            _drawObject(box, x, baseline);
          case WoBoxKind.space:
            drawSpace(box, x, baseline);
        }
      }
      _drawLines(placed, left, top);
    }
    _drawBorders(page.cells, left, top);
  }

  // ---- decorations

  // Highlight colours of Word (`w:highlight`).
  static const Map<String, String> _highlights = <String, String>{
    'yellow': 'FFFF00', 'green': '00FF00', 'cyan': '00FFFF', 'magenta': 'FF00FF', 'blue': '0000FF',
    'red': 'FF0000', 'darkBlue': '000080', 'darkCyan': '008080', 'darkGreen': '008000',
    'darkMagenta': '800080', 'darkRed': '800000', 'darkYellow': '808000', 'darkGray': '808080',
    'lightGray': 'C0C0C0', 'black': '000000', 'white': 'FFFFFF',
  };

  void _fill(WxColour colour, double x, double y, double width, double height) {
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
      final double y = top + _pixels(baseline - m.unitsToTwips(m.winAscent, box.fontSize));
      final double height = _pixels(m.unitsToTwips(m.winAscent + m.winDescent, box.fontSize));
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
    // pending underline: kind, colour, y and thickness in twips, from, to
    (String, WxColour, int, int, int, int)? pending;
    void flush() {
      final (String, WxColour, int, int, int, int)? p = pending;
      pending = null;
      if (p == null) return;
      _decorationLine(p.$1, p.$2, left + _pixels(placed.x + p.$5), left + _pixels(placed.x + p.$6),
          top + _pixels(p.$3), _pixels(p.$4));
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

  // A horizontal line from [x1] to [x2] centred on [y] in the style of an
  // underline (`single`, `double`, `thick`, `dotted`, `dash`, `wave`, …;
  // `…Heavy` thick), at least [minThickness] thick. Lines are filled
  // rectangles, so that thin lines keep their width at every zoom.
  void _decorationLine(String kind, WxColour colour, double x1, double x2, double y, double thickness) {
    if (x2 <= x1) return;
    final bool heavy = kind == 'thick' || kind.endsWith('Heavy');
    final double wanted = heavy ? 2 * thickness : thickness;
    final double t = wanted < minThickness ? minThickness : wanted;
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
      segment(x1, x2, y - t);
      segment(x1, x2, y + t);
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
    final WoRunFormat format = box.format;
    final WoFontMetrics m = box.metrics;
    final WxColour colour = textColour(format);
    double units(int u) => _pixels(m.unitsToTwips(u, box.fontSize));
    if (box.leader == 'underscore' || box.leader == 'heavy') {
      final double t = _pixels(m.unitsToTwips(m.underlineThickness, format.fontSize));
      final double y = baseline + _pixels(-m.unitsToTwips(m.underlinePosition, format.fontSize));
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
    final double wholeWidth = w / (1 - crop.left - crop.right);
    final double wholeHeight = h / (1 - crop.top - crop.bottom);
    gc.drawBitmap(image, left - crop.left * wholeWidth, top - crop.top * wholeHeight, wholeWidth, wholeHeight);
    if (turned || cropped) gc.popState();
    if (_pale) {
      gc.setBrush(WxBrush(WxColour(255, 255, 255, alpha: 140)));
      gc.drawRectangle(x, y, width, height);
    }
  }

  // A picture, or a placeholder for a drawing: a grey box with a cross, as large as the
  // drawing; a small frame for objects without a size (symbols, footnote
  // references). Floating drawings are not placed yet.
  void _drawObject(WoLayoutBox box, double x, double baseline) {
    final WoObject? object = box.object;
    if (object != null && object.floating) return;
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
    if (width < 1 || height < 1) return;
    final double y = baseline - height;
    final WoPicture? picture = object?.picture;
    final WxGraphicsBitmap? image = picture == null ? null : imageOf(picture);
    if (image != null) {
      _drawPicture(picture!, image, x, y, width, height);
      return;
    }
    gc.setPen(WxPen(WxColour(0xa0, 0xa0, 0xa0), width: minThickness.round()));
    gc.setBrush(WxBrush(WxColour(0xf0, 0xf0, 0xf0)));
    gc.drawRectangle(x, y, width, height);
    if (box.objectHeight > 0) {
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
      final String kind = switch (b.style) {
        'double' || 'triple' => 'double',
        'dotted' => 'dotted',
        'dashed' || 'dashSmallGap' => 'dash',
        'dotDash' => 'dotDash',
        'dotDotDash' => 'dotDotDash',
        'wave' || 'doubleWave' => 'wave',
        _ => 'single',
      };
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
