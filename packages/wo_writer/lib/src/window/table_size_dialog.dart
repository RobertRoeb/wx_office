// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog for the numbers of rows and columns: Insert table, Split cell.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Asks for a number of columns and rows, starting with [columns] and
/// [rows], in a dialog with the [title], and calls [onDone] with them after
/// OK.
void woShowTableSizeDialog(WxWindow parent, String title,
    {required int rows,
    required int columns,
    required int maxRows,
    required int maxColumns,
    required void Function({required int rows, required int columns}) onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, title);
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 8, hgap: 12);
  grid.addGrowableCol(1);
  WxSpinCtrl field(String label, int value, int max) {
    grid.add(WxStaticText(dialog, -1, woTr(label)), flag: wxALIGN_CENTER_VERTICAL);
    final WxSpinCtrl spin = WxSpinCtrl(dialog, -1, '$value', min: 1, max: max, initial: value, size: const WxSize(120, -1));
    grid.add(spin, flag: wxEXPAND);
    return spin;
  }

  final WxSpinCtrl columnsField = field(woTrMark('Columns'), columns, maxColumns);
  final WxSpinCtrl rowsField = field(woTrMark('Rows'), rows, maxRows);

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxEXPAND | wxALL, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  dialog.showModal((int ret, Object? _) {
    if (ret == wxID_OK) onDone(rows: rowsField.getValue(), columns: columnsField.getValue());
    dialog.destroy();
  });
}
