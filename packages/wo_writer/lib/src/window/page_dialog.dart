// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The small dialog to go to a page.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Asks for a page from 1 to [pages], starting with [page], and calls
/// [onDone] with it after OK.
void woShowPageDialog(WxWindow parent, {required int page, required int pages, required void Function(int page) onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Go to page'));
  final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
  line.add(WxStaticText(dialog, -1, woTr('Page')), flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 12);
  // (a text field: the number in a WxSpinCtrl cannot be selected)
  final WxTextCtrl field = WxTextCtrl(dialog, -1, value: '$page', size: const WxSize(80, -1));
  line.add(field, flag: wxALIGN_CENTER_VERTICAL);
  line.add(WxStaticText(dialog, -1, woTr('of {pages}', args: <String, String>{'pages': '$pages'})),
      flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 12);
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(line, flag: wxEXPAND | wxALL, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  void toField() {
    field.setFocus();
    field.selectAll();
  }

  // The number can be typed at once: in wxDart Native the focus is set before
  // the dialog is shown (showModal returns when it is closed), in the other
  // ports after it.
  bool closed = false;
  toField();
  dialog.showModal((int ret, Object? _) {
    closed = true;
    final int? number = int.tryParse(field.getValue().trim());
    if (ret == wxID_OK && number != null) onDone(number.clamp(1, pages));
    dialog.destroy();
  });
  if (!closed) toField();
}
