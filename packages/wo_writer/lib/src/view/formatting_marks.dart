// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Draws the formatting marks (spaces, tabs, ends of paragraphs, breaks) of
// the document view.

import 'dart:math';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wx_dart/wx_dart.dart';

import 'page_painter.dart';

/// Draws the formatting marks of [placed] with [painter] on a page whose top
/// left corner is at [left], [top], as Word shows them: a dot for a space, a
/// small ring for a fixed one, an arrow for a tab, ¶ and ¤ at the end of
/// paragraphs and cells, and a line with a label for page, column and section
/// breaks. [drawLabel] draws text of the size in pixels with its left end at a
/// point on the baseline.
///
/// All but ¶, ¤ and the labels are drawn as shapes, so that they look alike in
/// all fonts and ports.
void woDrawFormattingMarks(WxPagePainter painter, WoDocument document, WoPlacedLine placed, double left, double top,
    void Function(String text, double size, double x, double baseline, WxColour colour) drawLabel) {
  final WxGraphicsContext gc = painter.gc;
  final double unit = painter.unitsPerTwip;
  final double lineBaseline = top + (placed.y + placed.line.baseline) * unit;
  for (final WoFormattingMark mark in woFormattingMarks(document, placed)) {
    final WoLayoutBox? box = mark.box;
    final double x = left + (placed.x + mark.x) * unit;
    final double width = mark.width * unit;
    final double baseline = lineBaseline - (box?.baselineShift ?? 0) * unit;
    // the size of the text: of a break that of the line
    final double em = (box == null ? max(120, min(placed.line.ascent, 480)) : box.fontSize * 10) * unit;
    final WxColour colour = box == null ? _breakColour : painter.textColour(box.format);
    final double middle = baseline - em * 0.25;
    switch (mark.kind) {
      case WoFormattingMarkKind.space:
        final double size = max(1, (em / 10).roundToDouble());
        gc.setBrush(WxBrush(colour));
        gc.drawRectangle((x + (width - size) / 2).roundToDouble(), (middle - size / 2).roundToDouble(), size, size);
      case WoFormattingMarkKind.fixedSpace:
        final double size = max(3, em * 0.2);
        gc.setPen(_pen(colour, em));
        gc.setBrush(wxTRANSPARENT_BRUSH);
        gc.drawEllipse(x + (width - size) / 2, baseline - em * 0.65, size, size);
        gc.setPen(wxTRANSPARENT_PEN);
      case WoFormattingMarkKind.tab:
        final double length = min(width - 2, em * 0.8);
        if (length < 3) break;
        final double from = x + (width - length) / 2;
        final double y = middle.floorToDouble() + 0.5;
        _arrow(gc, _pen(colour, em), from, from + length, y, em * 0.18);
      case WoFormattingMarkKind.lineBreak:
        // down, then to the left
        final double from = x + em * 0.6;
        final double y = (baseline - em * 0.12).floorToDouble() + 0.5;
        _arrow(gc, _pen(colour, em), from, x + em * 0.1, y, em * 0.18);
        gc.setPen(_pen(colour, em));
        gc.strokeLine(from, y - em * 0.4, from, y);
        gc.setPen(wxTRANSPARENT_PEN);
      case WoFormattingMarkKind.paragraph || WoFormattingMarkKind.cell:
        painter.drawText(box!, x, baseline);
      case WoFormattingMarkKind.pageBreak || WoFormattingMarkKind.columnBreak || WoFormattingMarkKind.sectionBreak:
        _drawBreak(gc, _labelOf(mark), x, width, middle, unit, drawLabel,
            isDouble: mark.kind == WoFormattingMarkKind.sectionBreak);
    }
  }
}

final WxColour _breakColour = WxColour(0x60, 0x60, 0x60);

WxPen _pen(WxColour colour, double em) => WxPen(colour, width: max(1, (em / 16).round()));

void _arrow(WxGraphicsContext gc, WxPen pen, double from, double to, double y, double head) {
  final double back = to > from ? -head : head;
  gc.setPen(pen);
  gc.strokeLine(from, y, to, y);
  gc.strokeLine(to + back, y - head, to, y);
  gc.strokeLine(to + back, y + head, to, y);
  gc.setPen(wxTRANSPARENT_PEN);
}

String _labelOf(WoFormattingMark mark) => switch (mark.kind) {
      WoFormattingMarkKind.pageBreak => woTr('Page break'),
      WoFormattingMarkKind.columnBreak => woTr('Column break'),
      _ => switch (mark.startsWith) {
          'continuous' => woTr('Section break (continuous)'),
          'evenPage' => woTr('Section break (even page)'),
          'oddPage' => woTr('Section break (odd page)'),
          'nextColumn' => woTr('Section break (next column)'),
          _ => woTr('Section break (next page)'),
        },
    };

// A dotted line (or two) from [x] over [width], with [label] in the middle if
// there is room for it.
void _drawBreak(WxGraphicsContext gc, String label, double x, double width, double y, double unit,
    void Function(String text, double size, double x, double baseline, WxColour colour) drawLabel,
    {required bool isDouble}) {
  final double size = 160 * unit; // 8 pt
  final WoFontMetrics metrics = woFontMetrics('Arial')!;
  final double labelWidth = metrics.widthOf(label) * size / metrics.unitsPerEm;
  // (text up to the margin, or beyond it: a short piece of line is left)
  final double whole = max(width, size * 2);
  final bool hasLabel = labelWidth + size * 2 <= whole;
  final double gapStart = x + (whole - labelWidth) / 2 - size * 0.4;
  final double gapEnd = x + (whole + labelWidth) / 2 + size * 0.4;
  final double dot = max(1, (15 * unit).roundToDouble());
  gc.setBrush(WxBrush(_breakColour));
  for (final double at in isDouble ? <double>[-1.5 * dot, 1.5 * dot] : const <double>[0]) {
    final double lineY = (y + at - dot / 2).roundToDouble();
    for (double dotX = x.ceilToDouble(); dotX + dot <= x + whole; dotX += 3 * dot) {
      if (hasLabel && dotX + dot > gapStart && dotX < gapEnd) continue;
      gc.drawRectangle(dotX, lineY, dot, dot);
    }
  }
  if (hasLabel) drawLabel(label, size, x + (whole - labelWidth) / 2, y + size * 0.36, _breakColour);
}
