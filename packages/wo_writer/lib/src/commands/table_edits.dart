// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Tables: from the selection of the view to transactions in the undo
// history of the document.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

/// What [woSelectInTable] selects.
enum WoTablePart {
  /// The text of the cell of the caret.
  cell,

  /// The rows of the selected cells.
  row,

  /// The columns of the selected cells.
  column,

  /// The whole table.
  table,
}

/// The table cells of [selection]: the selected ones, or that of the caret;
/// null outside of tables.
WoCellRange? woCellsOf(WoDocument document, WoViewSelection selection) =>
    document.cellRange(selection.anchor.paragraph, selection.caret.paragraph);

/// Inserts a table of [rows] and [columns] at the end of the selection (see
/// `WoInsertTable`). Returns the selection after it: the caret in the first
/// cell.
WoTextSelection woInsertTable(WoHistory history, WoViewSelection selection, {required int rows, required int columns}) {
  final WoTextPosition at =
      selection.map.compare(selection.anchor, selection.caret) <= 0 ? selection.caret : selection.anchor;
  return _apply(history, selection, woTrMark('Insert table'),
      WoInsertTable(at.paragraph, at.offset, rows: rows, columns: columns));
}

/// The label of [action] for undo.
String _labelOf(WoTableAction action) => switch (action) {
      WoTableAction.insertRowsAbove || WoTableAction.insertRowsBelow => woTrMark('Insert rows'),
      WoTableAction.insertColumnsLeft || WoTableAction.insertColumnsRight => woTrMark('Insert columns'),
      WoTableAction.deleteRows => woTrMark('Delete rows'),
      WoTableAction.deleteColumns => woTrMark('Delete columns'),
      WoTableAction.deleteTable => woTrMark('Delete table'),
      WoTableAction.mergeCells => woTrMark('Merge cells'),
      WoTableAction.distributeColumns => woTrMark('Distribute columns'),
      WoTableAction.clearCells => woTrMark('Delete'),
    };

/// Changes the table of [selection] (see `WoEditTable`). Returns the
/// selection after it. Throws a [WoDocxException] outside of tables, or if
/// the table cannot be changed so.
WoTextSelection woEditTable(WoHistory history, WoViewSelection selection, WoTableAction action) {
  final WoTextSelection points = woSelectionOf(selection);
  return _apply(history, selection, _labelOf(action), WoEditTable(points.anchor, points.caret, action),
      keep: action == WoTableAction.distributeColumns);
}

/// Splits the cell of the caret (see `WoSplitCell`).
WoTextSelection woSplitCell(WoHistory history, WoViewSelection selection, {required int rows, required int columns}) =>
    _apply(history, selection, woTrMark('Split cell'),
        WoSplitCell(woSelectionOf(selection).caret, rows: rows, columns: columns));

/// Gives the selected cells (that of the caret) [settings]. Returns the
/// same selection.
WoTextSelection woFormatCells(WoHistory history, WoViewSelection selection, WoCellSettings settings) {
  final WoTextSelection points = woSelectionOf(selection);
  return _apply(history, selection, woTrMark('Format cells'), WoFormatCells(points.anchor, points.caret, settings),
      keep: true);
}

/// Formats the table of the caret as a whole (see `WoFormatTable`), with
/// [repeatHeader] also whether its header rows are repeated on every page:
/// the selected rows if they are the first ones of the table, else the first
/// row. Returns the same selection.
WoTextSelection woFormatTable(WoHistory history, WoViewSelection selection,
    {String? style, WoTableLook? look, bool? repeatHeader}) {
  final WoTextSelection points = woSelectionOf(selection);
  int? headerRows;
  if (repeatHeader != null) {
    final WoCellRange? cells = woCellsOf(history.document, selection);
    headerRows = !repeatHeader
        ? 0
        : cells == null || cells.firstRow > 0 || cells.lastRow + 1 == cells.table.rows.length
            ? 1
            : cells.lastRow + 1;
  }
  return _apply(
      history,
      selection,
      style != null ? woTrMark('Table style') : look != null ? woTrMark('Table style options') : woTrMark('Repeat header row'),
      WoFormatTable(points.caret, style: style, look: look, headerRows: headerRows),
      keep: true);
}

/// Sets the [widths] of the columns of the table around [at], which need
/// not be that of [selection]. Returns the same selection.
WoTextSelection woSetColumnWidths(WoHistory history, WoViewSelection selection, WoTextPoint at, List<int> widths) =>
    _apply(history, selection, woTrMark('Column width'), WoSetColumnWidths(at, widths), keep: true);

WoTextSelection _apply(WoHistory history, WoViewSelection selection, String label, WoEdit edit, {bool keep = false}) {
  final WoTextSelection before = woSelectionOf(selection);
  final WoChange change = history.transact(label, () => history.apply(edit), selection: before);
  final WoTextPoint caret = change.caret;
  if (!keep) return (anchor: caret, caret: caret);
  return (anchor: change.moved(before.anchor) ?? caret, caret: change.moved(before.caret) ?? caret);
}

/// Tab in a table ([back]: Shift+Tab): the text of the next cell, selected;
/// null at the end (start) of the table, where Tab adds a row, and outside
/// of tables.
WoTextSelection? woNextCell(WoDocument document, WoViewSelection selection, {bool back = false}) {
  final WoCellRange? range = woCellsOf(document, selection);
  final WoTableCell? cell = back ? range?.previous : range?.next;
  return cell == null ? null : _contentOf(cell);
}

/// The [part] of the table around [selection], as a selection; null outside
/// of tables.
WoTextSelection? woSelectInTable(WoDocument document, WoViewSelection selection, WoTablePart part) {
  final WoCellRange? range = woCellsOf(document, selection);
  if (range == null) return null;
  final int columns = range.columnWidths.length;
  final (int r1, int r2, int c1, int c2) = switch (part) {
    WoTablePart.cell => (range.firstRow, range.lastRow, range.firstColumn, range.lastColumn),
    WoTablePart.row => (range.firstRow, range.lastRow, 0, columns - 1),
    WoTablePart.column => (0, range.rowCount - 1, range.firstColumn, range.lastColumn),
    WoTablePart.table => (0, range.rowCount - 1, 0, columns - 1),
  };
  // rows may start after and end before the others
  WoTableCell? near(int row, int from, int step) {
    for (int c = from; c >= 0 && c < columns; c += step) {
      final WoTableCell? cell = range.cellAt(row, c);
      if (cell != null) return cell;
    }
    return null;
  }

  final WoTableCell? first = near(r1, c1, 1);
  final WoTableCell? last = near(r2, c2, -1);
  if (first == null || last == null) return null;
  return (anchor: _contentOf(first).anchor, caret: _contentOf(last).caret);
}

WoTextSelection _contentOf(WoTableCell cell) {
  final List<WoParagraph> paragraphs = cell.paragraphs.toList();
  return (
    anchor: (paragraph: paragraphs.first, offset: 0),
    caret: (paragraph: paragraphs.last, offset: paragraphs.last.text.length),
  );
}
