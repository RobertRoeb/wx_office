// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The page of the start window that sets up agents (AI programs).

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../agents/agent_link.dart';
import 'agent_rows.dart';

/// Sets up the agents on this computer, so that they know wxoffice, and says
/// how to let them work in a document. That itself is allowed in the window of
/// the document (`woShowAgentsDialog`), never from here; here the user can let
/// agents make new documents.
///
/// It is empty until [showAgents] is called: that asks a helper program.
///
/// ```dart
/// woStartPages.add(WoStartPage(title: woTrMark('AI agents'), icon: 'file.agents',
///     build: WxAgentsPage.new, onChosen: (WxWindow page) => (page as WxAgentsPage).showAgents()));
/// ```
class WxAgentsPage extends WxScrolledWindow {
  /// Creates the page.
  WxAgentsPage(WxWindow parent) : super(parent, -1, style: wxBORDER_NONE | wxVSCROLL) {
    setScrollRate(0, 10);
    setSizer(_sizer);
  }

  static const int _border = 16;
  static const int _copyId = 6030;
  static const int _createId = 6031;

  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);
  WxAgentRows? _rows;
  late final WxCheckBox _create;

  /// Shows the agents and their state now.
  void showAgents() {
    final WxAgentRows? rows = _rows;
    if (rows != null) {
      rows.update();
      _showCreate();
      return;
    }
    _addText(woTr('AI agents'), size: 16);
    _addText(woTr('An AI program that you use, such as Claude Code, can read and change documents in WxOffice. '
        'You see every change and can undo it.'));
    _addText(woTr('1. Set up the agent, once'), size: 11);
    _sizer.addSizer((_rows = WxAgentRows(this, onLayout: _layoutTexts)).sizer,
        flag: wxEXPAND | wxLEFT | wxRIGHT, border: _border);
    _addText(woTr('For another agent: this program is the MCP server (stdio).'));
    final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
    line.add(WxTextCtrl(this, -1, value: woAgentLink.helper, style: wxTE_READONLY),
        proportion: 1,
        flag: wxALIGN_CENTER_VERTICAL | wxRIGHT,
        border: 8);
    final WxButton copy = WxButton(this, _copyId, woTr('Copy'));
    copy.bindButtonEvent((_) => woCopyText(woAgentLink.helper), _copyId);
    line.add(copy, flag: wxALIGN_CENTER_VERTICAL);
    _sizer.addSizer(line, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: _border);
    _addText(woTr('2. Let it work in a document'), size: 11);
    _create = WxCheckBox(this, _createId, woTr('Agents may create new documents, images and drawings'));
    _create.bindCheckboxEvent((_) => unawaited(_setCreate()), _createId);
    _sizer.add(_create, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    _addText(woTr('While WxOffice is open an agent can then create a document, an image or a drawing and work in it, without you '
        'opening one before. Your other documents stay closed to it unless you allow it there.'));
    _createMessage = _addText('');
    _createMessage.hide();
    _showCreate();
    unawaited(woAgentLink.load().then((_) => _showCreate()));
    _addText(woTr('To let it work in a document of yours, open the document and click "AI agents: off" at the '
        'bottom of its window. '
        'There you choose whether agents may only read or also change it, until the window is closed.'));
    _addText(woTr('The agent gets the text of this document. If it uses a model in the cloud, '
        'the text leaves this computer.'));
    _sizer.addSpacer(_border);
    _layoutTexts();
  }

  late final WxStaticText _createMessage;

  void _showCreate() {
    if (!_gone) _create.setValue(woAgentLink.mayCreate);
  }

  Future<void> _setCreate() async {
    String message = '';
    try {
      await woAgentLink.setMayCreate(allowed: _create.getValue());
    } on Object catch (e) {
      message = woTr('AI agents cannot connect: {error}', args: <String, String>{'error': '$e'});
    }
    if (_gone) return;
    _createMessage
      ..setLabel(message)
      ..show(show: message.isNotEmpty);
    _layoutTexts();
  }

  // whether the page is gone, for what goes on later (see WoWindowGone)
  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  void _layoutTexts() {
    layout();
    fitInside();
  }

  WxStaticText _addText(String text, {double size = 0}) {
    // (a heading is short: see WxWelcomePanel)
    final WxStaticText label = WxStaticText(this, -1, text, style: size > 0 ? 0 : wxST_WRAP);
    if (size > 0) label.setFont(wxInterfaceFont(size, bold: true));
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    return label;
  }
}
