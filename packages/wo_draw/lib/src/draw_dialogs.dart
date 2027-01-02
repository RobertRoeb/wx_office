// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialogs of a drawing window: a text, and the size of the drawing.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'draw_commands.dart';

/// Lets the user write or change a [text] of one or more lines and calls [onDone] with it after OK.
void woShowTextDialog(WxWindow parent, {required String text, required void Function(String text) onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Text'));
  final WxTextCtrl field = WxTextCtrl(dialog, -1, value: text, size: const WxSize(320, 110), style: wxTE_MULTILINE);
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.add(field, flag: wxEXPAND | wxALL, border: 16);
  _show(dialog, sizer, field, () => onDone(field.getValue()));
}

/// Lets the user change the size of the drawing and calls [onDone] with it after OK.
void woShowSizeDialog(WxWindow parent,
    {required double width, required double height, required void Function(double width, double height) onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Size of the drawing'));
  String shown(double value) => value == value.roundToDouble() ? '${value.round()}' : value.toStringAsFixed(2);
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 8, hgap: 12);
  WxTextCtrl field(String label, double value) {
    grid.add(WxStaticText(dialog, -1, label), flag: wxALIGN_CENTER_VERTICAL);
    final WxTextCtrl result = WxTextCtrl(dialog, -1, value: shown(value), size: const WxSize(100, -1));
    grid.add(result, flag: wxALIGN_CENTER_VERTICAL);
    return result;
  }

  final WxTextCtrl widthField = field(woTr('Width'), width);
  final WxTextCtrl heightField = field(woTr('Height'), height);
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxALL, border: 16);
  _show(dialog, sizer, widthField, () {
    final double? w = woTypedNumber(widthField.getValue()), h = woTypedNumber(heightField.getValue());
    if (w != null && h != null && w > 0 && h > 0) onDone(w, h);
  });
}

void _show(WxDialog dialog, WxBoxSizer sizer, WxTextCtrl field, void Function() onOk) {
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL),
      flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  void toField() {
    field.setFocus();
    field.selectAll();
  }

  // (as woShowPageDialog of wo_writer: in wxDart Native showModal returns when the dialog is closed)
  bool closed = false;
  toField();
  dialog.showModal((int ret, Object? _) {
    closed = true;
    if (ret == wxID_OK) onOk();
  });
  if (!closed) toField();
}
