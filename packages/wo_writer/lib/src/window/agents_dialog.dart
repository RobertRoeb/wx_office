// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog that lets agents (AI programs) work in a window.

import 'dart:async';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../agents/agent_link.dart';
import 'agent_rows.dart';

/// Shows what agents may do in [window], which is [agentWindow] for them, and
/// changes it after OK;
/// [onError] is called with a message if agents cannot connect.
void woShowAgentsDialog(WxFrame window, WoAgentWindow agentWindow, {required void Function(String message) onError}) {
  const int width = 460;
  final WoAgentLink link = woAgentLink;
  final WxDialog dialog = WxDialog(window, -1, woTr('AI agents'));
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);

  WxStaticText text(String label, {int border = 16}) {
    final WxStaticText result = WxStaticText(dialog, -1, label);
    result.wrap(width);
    sizer.add(result, flag: wxLEFT | wxRIGHT | wxTOP, border: border);
    return result;
  }

  text(
    woTr(
      'An AI program that you use, such as Claude Code, can work in this window. '
      'You see every change and can undo it.',
    ),
  );

  final WxCheckBox allowed = WxCheckBox(dialog, 6001, woTr('Let AI agents work in this window until it is closed'));
  allowed.setValue(link.isAllowed(agentWindow));
  sizer.add(allowed, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);

  final List<WxRadioButton> levels = <WxRadioButton>[];
  final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
  for (final (int i, String label) in <String>[
    woTr('Only read the document'),
    woTr('Read and change the document'),
    woTr('Also open, save and export files, in these folders:'),
  ].indexed) {
    final WxRadioButton level = WxRadioButton(dialog, 6010 + i, label, style: i == 0 ? wxRB_GROUP : 0);
    level.setValue(link.access.index == i);
    levels.add(level);
    column.add(level, flag: wxTOP, border: 8);
  }
  sizer.addSizer(column, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);

  final List<String> folders = List<String>.of(link.folders);
  final WxListBox list = WxListBox(dialog, 6020, size: const WxSize(width, 70), choices: folders);
  sizer.add(list, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 16);
  final WxBoxSizer buttons = WxBoxSizer(wxHORIZONTAL);
  final WxButton add = WxButton(dialog, 6021, woTr('Add folder ...'));
  final WxButton remove = WxButton(dialog, 6022, woTr('Remove'));
  buttons.add(add, flag: wxRIGHT, border: 8);
  buttons.add(remove);
  sizer.addSizer(buttons, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);

  text(
    woTr(
      'The agent gets the text of this document. If it uses a model in the cloud, '
      'the text leaves this computer.',
    ),
  );

  text(woTr('An agent must know WxOffice; this is set up once:'));
  final WxAgentRows rows = WxAgentRows(dialog, width: width);
  sizer.addSizer(rows.sizer, flag: wxEXPAND | wxLEFT | wxRIGHT, border: 16);

  text(woTr('For another agent: this program is the MCP server (stdio).'));
  final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
  line.add(
    WxTextCtrl(dialog, -1, value: link.helper, style: wxTE_READONLY, size: const WxSize(width - 100, -1)),
    proportion: 1,
    flag: wxALIGN_CENTER_VERTICAL | wxRIGHT,
    border: 8,
  );
  final WxButton copy = WxButton(dialog, 6030, woTr('Copy'));
  line.add(copy, flag: wxALIGN_CENTER_VERTICAL);
  sizer.addSizer(line, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 16);

  final WxStaticText state = WxStaticText(dialog, -1, woTr('No agent is connected.'), size: const WxSize(width, -1));
  sizer.add(state, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
  sizer.addSizer(dialog.createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxALL, border: 16);

  void update() {
    final bool on = allowed.getValue();
    for (final WxRadioButton level in levels) {
      level.enable(enable: on);
    }
    final bool files = on && levels[WoAccess.files.index].getValue();
    list.enable(enable: files);
    add.enable(enable: files);
    remove.enable(enable: files && folders.length > 1);
    state.setLabel(switch (link.connections) {
      0 => woTr('No agent is connected.'),
      1 => woTr('An agent is connected.'),
      final int count => woTr('{count} agents are connected.', args: <String, String>{'count': '$count'}),
    });
  }

  void showFolders() {
    list.clear();
    folders.forEach(list.append);
    update();
  }

  allowed.bindCheckboxEvent((_) => update(), 6001);
  for (int i = 0; i < levels.length; i++) {
    levels[i].bindRadioButtonEvent((_) => update(), 6010 + i);
  }
  add.bindButtonEvent((_) {
    WxDirDialog(dialog, woTr('Folder for AI agents'), defaultDir: folders.lastOrNull ?? '').showModal((
      int ret,
      Object? path,
    ) {
      if (ret != wxID_OK || path is! String || path.isEmpty || folders.contains(path)) return;
      folders.add(path);
      showFolders();
    });
  }, 6021);
  remove.bindButtonEvent((_) {
    final int index = list.getSelection();
    if (index < 0 || folders.length < 2) return;
    folders.removeAt(index);
    showFolders();
  }, 6022);
  copy.bindButtonEvent((_) => woCopyText(link.helper), 6030);

  update();
  dialog.setSizerAndFit(sizer);
  dialog.centreOnParent();
  link.addListener(update);
  dialog.showModal((int ret, Object? _) {
    link.removeListener(update);
    final bool on = allowed.getValue();
    final WoAccess access = WoAccess.values[levels.indexWhere((WxRadioButton l) => l.getValue()).clamp(0, 2)];
    dialog.destroy();
    if (ret != wxID_OK) return;
    if (!on) {
      link.disallow(agentWindow);
      return;
    }
    unawaited(woLetAgentsWork(agentWindow, access, folders: folders, onError: onError));
  });
}

/// Lets agents do what [access] says in [window], with files in [folders];
/// [onError] is called with a message if agents cannot connect.
Future<void> woLetAgentsWork(WoAgentWindow window, WoAccess access,
    {required List<String> folders, required void Function(String message) onError}) async {
  try {
    await woAgentLink.setAccessOf(window, access, folders: folders);
  } on Object catch (e) {
    onError(woTr('AI agents cannot connect: {error}', args: <String, String>{'error': '$e'}));
  }
}
