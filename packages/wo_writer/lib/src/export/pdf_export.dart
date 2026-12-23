// Writes laid out pages as PDF.

import 'package:archive/archive.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../view/page_painter.dart';

/// Writes [pages] (of a finished `WoLayoutJob`) as PDF into [output], with
/// the line and page breaks of the layout. The bundled fonts the layout
/// measured with are embedded, and every character is at the position the
/// layout gave it, so that the PDF is the same on every platform. The text
/// can be searched and copied.
///
/// ```dart
/// final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
/// await woExportPdf(view.pages, output, title: 'Letter');
/// await wxExportDocument(frame, await output.result, 'Letter.pdf', mimeType: 'application/pdf');
/// ```
///
/// [onProgress] is called after every page, [isCancelled] asked before
/// every page. Returns false if cancelled (the PDF then has the pages
/// written so far). Completes with an error if a font cannot be loaded;
/// nothing has been written then.
///
/// The pages must not change while the export runs. Drawings are shown as
/// placeholders, as in the view; characters the fonts lack (e.g. Chinese)
/// as boxes.
Future<bool> woExportPdf(
  List<WoPage> pages,
  WxPDFOutput output, {
  String title = '',
  String author = '',
  void Function(WxPDFProgress progress)? onProgress,
  bool Function()? isCancelled,
}) async {
  final Map<String, WxPDFTrueTypeFont> fonts = await _loadFonts(pages);
  final WxPDFGraphicsContext pdf = WxPDFGraphicsContext(output,
      title: title, author: author, creator: 'wxoffice', deflate: (List<int> data) => const ZLibEncoder().encode(data));
  return pdf.generate(
    pageCount: pages.length,
    paperSizeForPage: (int i) => WxPDFPaperSize('', pages[i].width / 20, pages[i].height / 20),
    renderPage: (WxPDFGraphicsContext gc, int i) {
      gc.scale(1 / 20, 1 / 20); // draw in twips
      WoPdfPagePainter(gc, fonts).drawPage(pages[i], 0, 0);
    },
    onProgress: onProgress,
    isCancelled: isCancelled,
  );
}

String? _fileOf(WoLayoutBox box) => WxBundledResources.fontFile(box.metrics.family,
    bold: box.format.bold || box.metrics.bold, italic: box.format.italic || box.metrics.italic);

Future<Map<String, WxPDFTrueTypeFont>> _loadFonts(List<WoPage> pages) async {
  final Set<String> files = <String>{};
  for (final WoPage page in pages) {
    for (final WoPlacedLine placed in page.contents.expand((WoPlacedContent c) => c.lines)) {
      for (final WoLayoutBox box in placed.line.boxes) {
        if (box.text.isEmpty && box.kind != WoBoxKind.space) continue;
        final String? file = _fileOf(box);
        if (file != null) files.add(file);
      }
    }
  }
  final List<String> list = files.toList();
  final List<WxPDFTrueTypeFont> fonts = await Future.wait(list.map(WxBundledResources.pdfFont));
  return <String, WxPDFTrueTypeFont>{for (int i = 0; i < list.length; i++) list[i]: fonts[i]};
}

/// Draws pages into a PDF whose unit is a twip, see [woExportPdf].
class WoPdfPagePainter extends WxPagePainter {
  /// [_fonts] are the fonts to embed by their file ([WxBundledResources.fontFile]).
  WoPdfPagePainter(this._pdf, this._fonts)
      : super(_pdf, unitsPerTwip: 1, minThickness: 5, wholePixels: false);

  final WxPDFGraphicsContext _pdf;
  final Map<String, WxPDFTrueTypeFont> _fonts;

  @override
  void drawText(WoLayoutBox box, double x, double baseline) {
    final WoRunFormat format = box.format;
    final WoFontMetrics m = box.metrics;
    // as the layout measures (`_width` in wo_layout), but not rounded
    final double twipsPerUnit = box.fontSize * 10 / m.unitsPerEm;
    final double scale = format.scale / 100;
    final List<double> offsets = <double>[];
    int units = 0;
    int previous = -1;
    for (final int rune in box.text.runes) {
      if (format.kerning && previous >= 0) units += m.kerningOf(previous, rune);
      offsets.add(units * twipsPerUnit * scale + format.characterSpacing * offsets.length);
      units += m.advanceOf(rune);
      previous = rune;
    }
    _draw(box, box.text, x, baseline, offsets, scale);
  }

  // Spaces are written so that words are separate when the text is copied.
  @override
  void drawSpace(WoLayoutBox box, double x, double baseline) {
    if (box.length == 0) return;
    _draw(box, ' ' * box.length, x, baseline,
        <double>[for (int i = 0; i < box.length; i++) box.width * i / box.length], box.format.scale / 100);
  }

  void _draw(WoLayoutBox box, String text, double x, double baseline, List<double> offsets, double scale) {
    final double size = box.fontSize * 10; // half points in twips
    final WxPDFTrueTypeFont? trueType = _fonts[_fileOf(box)];
    final WxPDFFont font = trueType == null
        ? WxPDFFont.std(size: size, bold: box.format.bold, italic: box.format.italic)
        : WxPDFFont.trueType(trueType, size);
    _pdf.setPDFFont(font, textColour(box.format));
    _pdf.drawTextWithOffsets(text, x, baseline - font.ascent, offsets, scale: scale);
  }
}
