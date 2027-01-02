// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog of Layout → Wrap text → Distance to text: the space around a
// floating picture in centimetres, and on which sides of it there is text.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart' show woCmToTwips, woTwipsToCm;
import 'package:wx_dart/wx_dart.dart';

/// Asks for the space around a picture and the sides of the text, starting
/// with those of [current], and calls [onDone] with them (in twips) after OK.
void woShowPictureDistanceDialog(WxWindow parent, WoFloating current,
    void Function(({int left, int top, int right, int bottom}) distances, WoWrapSide side) onDone) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Distance to text'));
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 8, hgap: 12);
  grid.addGrowableCol(1);
  void label(String text) => grid.add(WxStaticText(dialog, -1, woTr(text)), flag: wxALIGN_CENTER_VERTICAL);
  // (what is not changed stays exactly as it is, not rounded to centimetres)
  int Function() field(String text, int twips) {
    label(text);
    final WxSpinCtrlDouble spin = WxSpinCtrlDouble(dialog, -1, '',
        min: 0, max: 20, inc: 0.1, initial: woTwipsToCm(twips), size: const WxSize(160, -1));
    spin.setDigits(2);
    grid.add(spin, flag: wxEXPAND);
    final double shown = spin.getValue();
    return () => (spin.getValue() - shown).abs() < 0.005 ? twips : woCmToTwips(spin.getValue());
  }

  final int Function() top = field(woTrMark('Top (cm)'), current.distances.top);
  final int Function() bottom = field(woTrMark('Bottom (cm)'), current.distances.bottom);
  final int Function() left = field(woTrMark('Left (cm)'), current.distances.left);
  final int Function() right = field(woTrMark('Right (cm)'), current.distances.right);
  label(woTrMark('Text beside it'));
  final WxChoice side = WxChoice(dialog, -1, size: const WxSize(160, -1), choices: <String>[
    for (final WoWrapSide s in WoWrapSide.values)
      woTr(switch (s) {
        WoWrapSide.both => woTrMark('On both sides'),
        WoWrapSide.left => woTrMark('Only on the left'),
        WoWrapSide.right => woTrMark('Only on the right'),
        WoWrapSide.largest => woTrMark('On the wider side'),
      }),
  ]);
  side.setSelection(current.wrapSide.index);
  // (the file has none for text that is not beside the picture)
  if (current.wrap == WoWrap.none || current.wrap == WoWrap.topAndBottom) side.disable();
  grid.add(side, flag: wxEXPAND);

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxEXPAND | wxALL, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  dialog.showModal((int ret, Object? _) {
    if (ret == wxID_OK) {
      final int chosen = side.getSelection();
      onDone((left: left(), top: top(), right: right(), bottom: bottom()),
          chosen < 0 ? current.wrapSide : WoWrapSide.values[chosen]);
    }
    dialog.destroy();
  });
}
