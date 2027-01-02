// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The previews of the table styles gallery.

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// A small table that looks like [sample], with strokes for the text; empty
/// without a sample.
WxBitmapBundle wxTablePreview(WoTableStyleSample? sample) => wxPreviewBitmap((WxDC dc) {
      if (sample == null) return;
      const int cellWidth = 12;
      const int cellHeight = 7;
      const int left = (wxPreviewWidth - 5 * cellWidth) ~/ 2;
      const int top = (wxPreviewHeight - 5 * cellHeight) ~/ 2;

      void fill(int x, int y, int width, int height, WxColour colour) {
        dc.setBrush(WxBrush(colour));
        dc.drawRectangle(x, y, width, height);
      }

      void eachCell(void Function(int x, int y, WoSampleCell cell) draw) {
        for (int r = 0; r < sample.rows.length; r++) {
          for (int c = 0; c < sample.rows[r].length; c++) {
            draw(left + c * cellWidth, top + r * cellHeight, sample.rows[r][c]);
          }
        }
      }

      dc.setPen(wxTRANSPARENT_PEN);
      eachCell((int x, int y, WoSampleCell cell) {
        final String? shading = cell.cell.shading;
        if (shading != null) fill(x, y, cellWidth, cellHeight, _colour(shading));
        fill(x + 3, y + 3, cellWidth - 5, cell.text.bold ? 2 : 1, _colour(cell.text.color));
      });
      // the lines last, over the backgrounds of the cells beside them
      eachCell((int x, int y, WoSampleCell cell) {
        final WoBorders borders = cell.cell.borders;
        void line(WoBorder? border, int x, int y, int width, int height) {
          if (woBorderVisible(border)) fill(x, y, width, height, _colour(border!.color));
        }

        line(borders.top, x, y, cellWidth + 1, 1);
        line(borders.bottom, x, y + cellHeight, cellWidth + 1, 1);
        line(borders.left, x, y, 1, cellHeight + 1);
        line(borders.right, x + cellWidth, y, 1, cellHeight + 1);
      });
    });

WxColour _colour(String? rgb) {
  final int value = int.tryParse(rgb ?? '', radix: 16) ?? 0;
  return WxColour((value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff);
}
