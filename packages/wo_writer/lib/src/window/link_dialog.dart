// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog to make or change a link.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wx_dart/wx_dart.dart';

import '../commands/link_edits.dart';

/// Asks for the text and the target of a link: an address, or one of
/// [headings]. [text] is null where it cannot be changed; [url] and [heading]
/// are the target now. Calls [onDone] after OK, with one of the targets.
void woShowLinkDialog(WxWindow parent,
    {required String? text,
    required String url,
    required WoParagraph? heading,
    required List<({WoParagraph paragraph, int level})> headings,
    required void Function({String? text, String? url, WoParagraph? heading}) onDone,
    void Function()? onClosed}) {
  final WxDialog dialog = WxDialog(parent, -1, woTr('Link'));
  final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 10, hgap: 12);
  grid.addGrowableCol(1);
  void label(String text) => grid.add(WxStaticText(dialog, -1, woTr(text)), flag: wxALIGN_CENTER_VERTICAL);

  label(woTrMark('Text'));
  final WxTextCtrl textField = WxTextCtrl(dialog, -1, value: text ?? '', size: const WxSize(300, -1));
  textField.enable(enable: text != null);
  grid.add(textField, flag: wxEXPAND);
  label(woTrMark('Address'));
  final WxTextCtrl address = WxTextCtrl(dialog, -1, value: url, size: const WxSize(300, -1));
  grid.add(address, flag: wxEXPAND);
  WxChoice? choice;
  if (headings.isNotEmpty) {
    label(woTrMark('or heading'));
    final WxChoice c = choice = WxChoice(dialog, -1, size: const WxSize(300, -1), choices: <String>[
      '–',
      for (final ({WoParagraph paragraph, int level}) h in headings)
        '${'\u2003' * (h.level - 1)}${_short(h.paragraph.text)}',
    ]);
    c.setSelection(headings.indexWhere((({WoParagraph paragraph, int level}) h) => h.paragraph == heading) + 1);
    void update() => address.enable(enable: c.getSelection() <= 0);
    c.bindChoiceEvent((_) => update(), -1);
    update();
    grid.add(c, flag: wxEXPAND);
  }

  final WxStaticText error = WxStaticText(dialog, -1, woTr('Web pages (https://…) or e-mail addresses'));
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  sizer.addSizer(grid, flag: wxEXPAND | wxALL, border: 16);
  sizer.add(error, flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  // OK stays in the dialog until the address is one
  dialog.bindButtonEvent((WxCommandEvent event) {
    if ((choice?.getSelection() ?? 0) <= 0 && woUrlOf(address.getValue()) == null) {
      error.setLabel(woTr('This is not an address that a link can go to.'));
      address.setFocus();
      return;
    }
    event.skip();
  }, wxID_OK);

  // (see woShowPageDialog)
  bool closed = false;
  void toField() {
    address.setFocus();
    address.selectAll();
  }

  toField();
  dialog.showModal((int ret, Object? _) {
    closed = true;
    if (ret == wxID_OK) {
      final int selected = choice?.getSelection() ?? 0;
      final String? newText = text == null ? null : textField.getValue();
      if (selected > 0) {
        onDone(text: newText, heading: headings[selected - 1].paragraph);
      } else {
        onDone(text: newText, url: woUrlOf(address.getValue()));
      }
    }
    dialog.destroy();
    onClosed?.call();
  });
  if (!closed) toField();
}

String _short(String text) {
  final String line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return line.length > 60 ? '${line.substring(0, 60)}…' : line;
}
