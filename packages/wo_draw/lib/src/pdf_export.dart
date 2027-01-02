// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Writes a drawing as PDF.

import 'dart:async';

import 'package:archive/archive.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'drawing_painter.dart';

/// Writes [drawing] as a PDF with one page of its size (a unit is 1/96 inch) into [output]. Shapes
/// stay shapes, texts can be searched and copied; the bundled fonts are embedded. What
/// [WxDrawingPainter] cannot draw is missing here, too.
///
/// [window] is needed to measure and to load the pictures. Completes with an error if a font cannot be loaded.
///
/// ```dart
/// final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
/// await woExportDrawingPdf(frame, drawing, output, title: 'Plan');
/// await file.write(await output.result);
/// ```
Future<void> woExportDrawingPdf(WxWindow window, WoDrawing drawing, WxPDFOutput output, {String title = ''}) async {
  // (the drawing may change while it is waited for)
  final List<WoDrawingItem> items = drawing.items;
  final WoDrawingRect box = drawing.viewBox;
  final double width = drawing.width * _pointsPerUnit, height = drawing.height * _pointsPerUnit;

  final Map<String, WxPDFTrueTypeFont> fonts = <String, WxPDFTrueTypeFont>{};
  final List<WoDrawingTextRun> runs = <WoDrawingTextRun>[for (final WoDrawingItem item in items) ...item.runs];
  for (final WoDrawingTextRun run in runs) {
    final String? file = WxDrawingPainter.fontFileOf(run.style);
    if (file != null) fonts[file] ??= await WxBundledResources.pdfFont(file);
  }
  // for the characters that they lack
  WxPDFTrueTypeFont? symbols;
  if (runs.any((WoDrawingTextRun run) {
    final WxPDFTrueTypeFont? font = fonts[WxDrawingPainter.fontFileOf(run.style)];
    return run.text.runes.any((int c) => font == null ? c > 0xff : !font.hasGlyph(c));
  })) {
    symbols = await WxBundledResources.pdfFont(WxBundledResources.fontFile('DejaVu Sans')!);
  }
  final _WxPdfDrawingPainter painter = _WxPdfDrawingPainter(window, fonts, symbols);
  await painter.load(items);

  final WxPDFGraphicsContext pdf = WxPDFGraphicsContext(output,
      title: title, creator: 'WxOffice', deflate: (List<int> data) => const ZLibEncoder().encode(data));
  await pdf.generate(
      pageCount: 1,
      paperSizeForPage: (int _) => WxPDFPaperSize('', width, height),
      renderPage: (WxPDFGraphicsContext gc, int _) {
        painter.paint(
            gc,
            items,
            WoDrawingMatrix.scaling(width / box.width, height / box.height)
                .times(WoDrawingMatrix.translation(-box.left, -box.top)));
      });
  painter.dispose();
}

const double _pointsPerUnit = 72 / 96;

class _WxPdfDrawingPainter extends WxDrawingPainter {
  _WxPdfDrawingPainter(super.window, this._fonts, this._symbols) : super(onLoaded: () {}, isExact: true);

  final Map<String, WxPDFTrueTypeFont> _fonts;
  final WxPDFTrueTypeFont? _symbols;

  @override
  void drawTextRun(WxGraphicsContext gc, WoDrawingTextRun run, WxColour colour) {
    final WoDrawingStyle style = run.style;
    final WxPDFTrueTypeFont? embedded = _fonts[WxDrawingPainter.fontFileOf(style)];
    final List<WxPDFTrueTypeFont> fallbacks = <WxPDFTrueTypeFont>[?_symbols];
    final WxPDFFont font;
    if (embedded != null) {
      font = WxPDFFont.trueType(embedded, style.fontSize, fallbacks: fallbacks);
    } else {
      final WxPDFFont std = WxPDFFont.std(size: style.fontSize, bold: style.isBold, italic: style.isItalic);
      font = WxPDFFont(std.name, std.size, fallbacks: fallbacks);
    }
    final WxPDFGraphicsContext pdf = gc as WxPDFGraphicsContext;
    pdf.setPDFFont(font, colour);
    // as wide as on the screen (kerning, another font): what follows or is centred fits
    final double wanted = measure(run.text, style);
    final double width = pdf.getPreciseTextExtent(run.text).width;
    if (wanted > 0 && width > 0) pdf.scale(wanted / width, 1);
    pdf.drawText(run.text, 0, -font.ascent);
  }
}
