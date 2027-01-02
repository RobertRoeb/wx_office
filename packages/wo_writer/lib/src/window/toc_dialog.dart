// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog for a table of contents with options.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Asks what a table of contents shows and calls [onDone] with it after OK.
void woShowTocDialog(WxWindow parent,
    {required void Function({required int levels, required bool title, required bool pageNumbers, required bool links})
        onDone}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Table of contents'));
  final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
  line.add(WxStaticText(dialog, -1, woTr('Show levels')), flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 12);
  final WxSpinCtrl levels = WxSpinCtrl(dialog, -1, '3', min: 1, max: 9, initial: 3, size: const WxSize(120, -1));
  line.add(levels);

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(line, flag: wxEXPAND | wxALL, border: 16);
  WxCheckBox box(String label) {
    final WxCheckBox result = WxCheckBox(dialog, -1, woTr(label));
    result.setValue(true);
    sizer.add(result, flag: wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
    return result;
  }

  final WxCheckBox title = box(woTrMark('Title'));
  final WxCheckBox pageNumbers = box(woTrMark('Page numbers'));
  final WxCheckBox links = box(woTrMark('Entries are links to the headings'));
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  dialog.showModal((int ret, Object? _) {
    if (ret == wxID_OK) {
      onDone(
          levels: levels.getValue(),
          title: title.getValue(),
          pageNumbers: pageNumbers.getValue(),
          links: links.getValue());
    }
    dialog.destroy();
  });
}
