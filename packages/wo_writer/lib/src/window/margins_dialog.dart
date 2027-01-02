// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog of Layout → Margins → Custom margins: the four margins of the
// page in centimetres.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart' show woCmToTwips, woTwipsToCm;
import 'package:wx_dart/wx_dart.dart';

/// Asks for the margins of the page, starting with those of [current], and
/// calls [onDone] with them (in twips) after OK.
void woShowMarginsDialog(WxWindow parent, WoSectionProperties current, void Function(WoPageSetup setup) onDone) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Margins'));
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 8, hgap: 12);
  grid.addGrowableCol(1);
  WxSpinCtrlDouble field(String label, int? twips) {
    grid.add(WxStaticText(dialog, -1, woTr(label)), flag: wxALIGN_CENTER_VERTICAL);
    final WxSpinCtrlDouble spin = WxSpinCtrlDouble(dialog, -1, '',
        min: 0, max: 20, inc: 0.1, initial: woTwipsToCm((twips ?? 1440).abs()), size: const WxSize(120, -1));
    spin.setDigits(2);
    grid.add(spin, flag: wxEXPAND);
    return spin;
  }

  final WxSpinCtrlDouble top = field(woTrMark('Top (cm)'), current.marginTop);
  final WxSpinCtrlDouble bottom = field(woTrMark('Bottom (cm)'), current.marginBottom);
  final WxSpinCtrlDouble left = field(woTrMark('Left (cm)'), current.marginLeft);
  final WxSpinCtrlDouble right = field(woTrMark('Right (cm)'), current.marginRight);

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxEXPAND | wxALL, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  dialog.showModal((int ret, Object? _) {
    if (ret == wxID_OK) {
      // (a margin of 0 is allowed by Word; the model needs at least a twip)
      int twips(WxSpinCtrlDouble spin) => woCmToTwips(spin.getValue()).clamp(1, 31680);
      onDone(WoPageSetup(
          marginTop: twips(top), marginBottom: twips(bottom), marginLeft: twips(left), marginRight: twips(right)));
    }
    dialog.destroy();
  });
}
