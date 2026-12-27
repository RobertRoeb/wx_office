// The page of the start window that sets up agents (AI programs).

import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../agents/agent_link.dart';
import 'agent_rows.dart';

/// Sets up the agents on this computer, so that they know wxoffice, and says
/// how to let them work in a document. That itself is allowed in the window of
/// the document (`woShowAgentsDialog`), never from here.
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

  static const int _width = 460;
  static const int _border = 16;
  static const int _copyId = 6030;

  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);
  WxAgentRows? _rows;

  /// Shows the agents and their state now.
  void showAgents() {
    final WxAgentRows? rows = _rows;
    if (rows != null) {
      rows.update();
      return;
    }
    _addText(woTr('AI agents'), size: 16);
    _addText(woTr('An AI program that you use, such as Claude Code, can read and change documents in wxoffice. '
        'You see every change and can undo it.'));
    _addText(woTr('1. Set up the agent, once'), size: 11);
    _sizer.addSizer((_rows = WxAgentRows(this, _width)).sizer, flag: wxLEFT | wxRIGHT, border: _border);
    _addText(woTr('For another agent: this program is the MCP server (stdio).'));
    final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
    line.add(
        WxTextCtrl(this, -1, value: woAgentLink.helper, style: wxTE_READONLY, size: const WxSize(_width - 100, -1)),
        flag: wxALIGN_CENTER_VERTICAL | wxRIGHT,
        border: 8);
    final WxButton copy = WxButton(this, _copyId, woTr('Copy'));
    copy.bindButtonEvent((_) => woCopyText(woAgentLink.helper), _copyId);
    line.add(copy, flag: wxALIGN_CENTER_VERTICAL);
    _sizer.addSizer(line, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    _addText(woTr('2. Let it work in a document'), size: 11);
    _addText(woTr('Open the document and click "AI agents: off" at the bottom of its window. '
        'There you choose whether agents may only read or also change it, until the window is closed.'));
    _addText(woTr('The agent gets the text of this document. If it uses a model in the cloud, '
        'the text leaves this computer.'));
    _sizer.addSpacer(_border);
    layout();
    fitInside();
  }

  void _addText(String text, {double size = 0}) {
    final WxStaticText label = WxStaticText(this, -1, text);
    if (size > 0) label.setFont(wxInterfaceFont(size, bold: true));
    label.wrap(_width);
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }
}
