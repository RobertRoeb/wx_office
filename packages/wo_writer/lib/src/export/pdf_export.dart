// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Writes laid out pages as PDF.

import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../view/page_painter.dart';
import '../view/pictures.dart';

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
/// The pages must not change while the export runs. Pictures are embedded,
/// JPEG images as they are, SVG drawings as images with 300 pixels per inch; shapes stay shapes. Charts and
/// SmartArt are shown as placeholders, as in the view; characters the fonts lack (e.g. Chinese)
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
  final Map<String, WxPDFGraphicsBitmap> images = await _loadImages(pages);
  final WxPDFGraphicsContext pdf = WxPDFGraphicsContext(output,
      title: title, author: author, creator: 'WxOffice', deflate: (List<int> data) => const ZLibEncoder().encode(data));
  return pdf.generate(
    pageCount: pages.length,
    paperSizeForPage: (int i) => WxPDFPaperSize('', pages[i].width / 20, pages[i].height / 20),
    renderPage: (WxPDFGraphicsContext gc, int i) {
      gc.scale(1 / 20, 1 / 20); // draw in twips
      WoPdfPagePainter(gc, fonts, images).drawPage(pages[i], 0, 0);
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
    for (final WoPlacedLine placed
        in page.contents.expand((WoPlacedContent c) => c.withShapeTexts).expand((WoPlacedContent c) => c.lines)) {
      for (final WoLayoutBox box in <WoLayoutBox>[...placed.line.boxes, ?placed.line.trackedMark]) {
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

// The images of the pictures, by part.
Future<Map<String, WxPDFGraphicsBitmap>> _loadImages(List<WoPage> pages) async {
  final Map<String, WxPDFGraphicsBitmap> images = <String, WxPDFGraphicsBitmap>{};
  final Set<String> seen = <String>{};
  // the drawings, by part, with the largest size in twips they are shown in
  final Map<String, (WoSvgImage, double, double)> svgs = <String, (WoSvgImage, double, double)>{};
  for (final WoPage page in pages) {
    final Iterable<(WoParagraph, WoPicture?, int, int)> pictures =
        page.contents.expand((WoPlacedContent c) => c.withShapeTexts).expand((WoPlacedContent c) => <(WoParagraph, WoPicture?, int, int)>[
              for (final WoPlacedLine placed in c.lines)
                for (final WoLayoutBox box in placed.line.boxes)
                  (placed.paragraph, box.object?.picture, box.width, box.objectHeight),
              for (final WoPlacedFloat f in c.floats) (f.paragraph, f.object.picture, f.width, f.height),
              // (any paragraph will do: it stands for the document)
              if (c.lines.isNotEmpty)
                for (final WoLayoutBox box in c.shapes)
                  for (final WoShapePart part in box.object!.shape!.parts)
                    (c.lines.first.paragraph, part.picture, part.width.round(), part.height.round()),
            ]);
    for (final (WoParagraph paragraph, WoPicture? picture, int width, int height) in pictures) {
      if (picture == null) continue;
      final String part = picture.part;
      final String? svgPart = picture.svgPart;
      if (svgPart != null) {
        final (WoSvgImage, double, double)? before = svgs[svgPart];
        final WoSvgImage? svg = before?.$1 ?? woSvgOf(picture, paragraph.document.package);
        if (svg != null) {
          final (width: double w, height: double h) = picture.wholeSize(width.toDouble(), height.toDouble());
          svgs[svgPart] = (svg, max(before?.$2 ?? 0, w), max(before?.$3 ?? 0, h));
        }
      }
      if (!seen.add(part)) continue;
      final Uint8List? bytes = paragraph.document.package.bytesOf(part);
      final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
      if (image == null) continue;
      if (image.format == WoImageFormat.jpeg && image.components != 4) {
        images[part] = WxPDFGraphicsBitmap.fromJPEG(image.bytes, image.width, image.height, components: image.components);
        continue;
      }
      final WxBitmap? bitmap = await woDecodeImage(bytes);
      if (bitmap != null) images[part] = WxPDFGraphicsBitmap.fromBitmap(bitmap);
    }
  }
  for (final MapEntry<String, (WoSvgImage, double, double)> e in svgs.entries) {
    final (WoSvgImage svg, double width, double height) = e.value;
    const double pixels = 300 / 1440; // in a twip
    final WxBitmap? bitmap = await woDrawSvg(svg, woSvgPixels(width * pixels, height * pixels));
    if (bitmap != null) images[e.key] = WxPDFGraphicsBitmap.fromBitmap(bitmap);
  }
  return images;
}

/// Draws pages into a PDF whose unit is a twip, see [woExportPdf].
class WoPdfPagePainter extends WxPagePainter {
  /// [_fonts] are the fonts to embed by their file ([WxBundledResources.fontFile]),
  /// [_images] the images by their part ([WoPicture.part], [WoPicture.svgPart]).
  WoPdfPagePainter(this._pdf, this._fonts, [this._images = const <String, WxPDFGraphicsBitmap>{}])
      : super(_pdf, unitsPerTwip: 1, minThickness: 5, wholePixels: false);

  final WxPDFGraphicsContext _pdf;
  final Map<String, WxPDFTrueTypeFont> _fonts;
  final Map<String, WxPDFGraphicsBitmap> _images;

  @override
  WxGraphicsBitmap? imageOf(WoPicture picture, double width, double height) =>
      _images[picture.svgPart] ?? _images[picture.part];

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
    int index = 0;
    // fonts of the document may have é, but not e and the accent alone;
    // accents that are left are placed on their letter by wxDart
    final String text = m.composed(box.text);
    for (final int rune in text.runes) {
      if (format.kerning && previous >= 0) units += m.kerningOf(previous, rune);
      offsets.add(units * twipsPerUnit * scale + format.characterSpacing * index);
      units += m.advanceOf(rune);
      if (woIsCombiningMark(rune)) continue;
      previous = rune;
      index++;
    }
    _draw(box, text, x, baseline, offsets, scale);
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
