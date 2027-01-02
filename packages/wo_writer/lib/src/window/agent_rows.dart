// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The agents (AI programs) on this computer, each with a button to set it up.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../agents/agent_setup.dart';

/// Puts [text] on the clipboard.
void woCopyText(String text) {
  final WxClipboard clipboard = wxGetClipboard();
  if (!clipboard.open()) return;
  clipboard.setData(WxTextDataObject(text));
  clipboard.close();
}

/// The agents that can be set up from here: a line for each on this computer, with
/// its state and a button. What a button does is done at once. For the dialog
/// of a window and the start page.
class WxAgentRows {
  /// Creates the controls in [_parent], [width] wide, or if that is null as
  /// wide as there is room; [sizer] places them. [onLayout] is called when a
  /// text has changed that may need another height.
  /// This asks the helper program for the agents and waits for it.
  WxAgentRows(this._parent, {int? width, void Function()? onLayout})
      : _width = width,
        _onLayout = onLayout {
    List<WoAgentProgram> programs = const <WoAgentProgram>[];
    String message = '';
    try {
      programs = woAgentPrograms();
    } on WoAgentSetupError catch (e) {
      message = '$e';
    }
    final List<String> others = <String>[];
    for (final WoAgentProgram program in programs) {
      if (program.isFound) {
        _addRow(program);
      } else {
        others.add(program.name);
      }
    }
    if (others.isNotEmpty) {
      final WxStaticText text = WxStaticText(
        _parent,
        -1,
        woTr('Not on this computer: {names}', args: <String, String>{'names': others.join(', ')}),
        style: _width == null ? wxST_WRAP : 0,
      );
      if (_width case final int width) text.wrap(width);
      sizer.add(text, flag: wxEXPAND | wxTOP, border: 8);
    }
    _message = _width == null
        ? WxStaticText(_parent, -1, message, style: wxST_WRAP)
        : WxStaticText(_parent, -1, message, size: WxSize(_width, 34));
    sizer.add(_message, flag: wxEXPAND | wxTOP, border: 6);
  }

  static const int _firstId = 6040;
  // for the longest label, "Copy command"
  static final int _buttonWidth = wxTheApp.isTouch() ? 170 : 150;

  final WxWindow _parent;
  final int? _width;
  final void Function()? _onLayout;

  /// The controls.
  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
  final Map<String, (WxStaticText, WxButton)> _rows = <String, (WxStaticText, WxButton)>{};
  final Map<String, WoAgentProgram> _programs = <String, WoAgentProgram>{};
  late final WxStaticText _message;

  void _addRow(WoAgentProgram program) {
    final int id = _firstId + _rows.length;
    final WxStaticText title = WxStaticText(_parent, -1, program.name, size: const WxSize(120, -1));
    final int? width = _width;
    final WxStaticText state =
        WxStaticText(_parent, -1, '', size: WxSize(width == null ? 165 : width - 120 - 8 - _buttonWidth, -1));
    final WxButton button = WxButton(_parent, id, woTr('Set up'), size: WxSize(_buttonWidth, -1));
    button.bindButtonEvent((_) => _pressed(program.id), id);
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(title, flag: wxALIGN_CENTER_VERTICAL);
    // (the button is next to the state, not at the right of a wide window)
    row.add(state, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
    row.add(button, flag: wxALIGN_CENTER_VERTICAL);
    sizer.addSizer(row, flag: wxEXPAND | wxTOP, border: 6);
    _rows[program.id] = (state, button);
    _show(program);
  }

  /// Shows the state of the agents again: it may have changed elsewhere.
  void update() {
    try {
      woAgentPrograms().forEach(_show);
    } on WoAgentSetupError catch (e) {
      _showMessage('$e');
    }
  }

  void _showMessage(String message) {
    _message.setLabel(message);
    _onLayout?.call();
  }

  void _show(WoAgentProgram program) {
    final (WxStaticText, WxButton)? row = _rows[program.id];
    if (row == null) return;
    _programs[program.id] = program;
    final (WxStaticText state, WxButton button) = row;
    state.setLabel(
      program.error != null
          ? woTr('Settings not readable')
          : switch (program.state) {
              WoAgentSetupState.none => woTr('Not set up'),
              WoAgentSetupState.ready => woTr('Set up'),
              WoAgentSetupState.other => woTr('Set up for another place'),
            },
    );
    button.setLabel(
      program.command != null && program.state != WoAgentSetupState.ready
          ? woTr('Copy command')
          : switch (program.state) {
              WoAgentSetupState.none => woTr('Set up'),
              WoAgentSetupState.ready => woTr('Remove'),
              WoAgentSetupState.other => woTr('Renew'),
            },
    );
    button.enable(
      enable: program.error == null && (program.command == null || program.state != WoAgentSetupState.ready),
    );
  }

  void _pressed(String id) {
    final WoAgentProgram? program = _programs[id];
    if (program == null) return;
    final String? command = program.command;
    if (command != null) {
      woCopyText(command);
      _showMessage(woTr('Copied. Run this command once in a terminal, where Claude Code is.'));
      return;
    }
    final bool install = program.state != WoAgentSetupState.ready;
    try {
      final WoAgentProgram changed = woSetUpAgent(id, install: install);
      _show(changed);
      _showMessage(
        woTr(
          install
              ? '{name} knows WxOffice now. Quit it and start it again.'
              : '{name} does not know WxOffice any more.',
          args: <String, String>{'name': program.name},
        ),
      );
    } on WoAgentSetupError catch (e) {
      _showMessage('$e');
    }
  }
}
