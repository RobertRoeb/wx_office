// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog of References -> Caption.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Asks for the label, the text and the place of a caption and calls [onDone] with
/// them after OK. [labels] are proposed, [label] first; any other can be typed.
/// [above] is the place shown first, null if the caption can only go below.
void woShowCaptionDialog(WxWindow parent,
    {required String label,
    required List<String> labels,
    required bool? above,
    required void Function({required String label, required String text, bool? above}) onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Caption'));
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 10, hgap: 12);
  grid.addGrowableCol(1);
  void name(String text) => grid.add(WxStaticText(dialog, -1, woTr(text)), flag: wxALIGN_CENTER_VERTICAL);

  name(woTrMark('Label'));
  final WxComboBox labelField = WxComboBox(dialog, -1, value: label, choices: labels, size: const WxSize(300, -1));
  grid.add(labelField, flag: wxEXPAND);
  name(woTrMark('Text'));
  final WxTextCtrl textField = WxTextCtrl(dialog, -1, size: const WxSize(300, -1));
  grid.add(textField, flag: wxEXPAND);
  name(woTrMark('Position'));
  final WxChoice place = WxChoice(dialog, -1,
      size: const WxSize(300, -1), choices: <String>[woTr('Below'), if (above != null) woTr('Above')]);
  place.setSelection(above ?? false ? 1 : 0);
  place.enable(enable: above != null);
  grid.add(place, flag: wxEXPAND);

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxEXPAND | wxALL, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  // (see woShowPageDialog)
  bool closed = false;
  textField.setFocus();
  dialog.showModal((int ret, Object? _) {
    closed = true;
    if (ret == wxID_OK) {
      final String typed = labelField.getValue().trim();
      onDone(
          label: typed.isEmpty ? label : typed,
          text: textField.getValue(),
          above: above == null ? null : place.getSelection() == 1);
    }
    dialog.destroy();
  });
  if (!closed) textField.setFocus();
}
