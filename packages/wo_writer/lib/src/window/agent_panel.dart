// The pane where the user talks with an agent, at the right of the text.

import 'dart:async';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'text_lines.dart';

/// A chat with a [WoAgent] that works in the document of [window]: the words of
/// both, every tool the agent calls with its result, a button for each of its
/// suggestions, and a field to write.
///
/// The agent runs inside of wxoffice, also in a browser; it needs no program
/// outside and no connection (`WoAgentLink`). It may read and change the
/// document, nothing else. The frame tells the pane with [setDocument] of
/// another document, gives it the keys first ([onKey]) and calls [stop] before
/// it goes.
///
/// ```dart
/// final WxAgentPanel pane = WxAgentPanel(frame, frame, createAgent: WoDemoAgent.new, onShown: frame.layout, onLeave: () {});
/// pane.openPanel();
/// ```
class WxAgentPanel extends WxPanel {
  /// Creates the pane, hidden. [createAgent] makes a new agent for every
  /// document.
  WxAgentPanel(WxWindow parent, WoAgentWindow window,
      {required WoAgent Function() createAgent, required this.onShown, required this.onLeave})
      : _window = window,
        _createAgent = createAgent,
        super(parent, -1, size: const WxSize(width, -1), style: wxTAB_TRAVERSAL) {
    _agent = _createAgent();
    final WxStaticText title = WxStaticText(this, -1, _agent.name);
    title.setFont(WxFont(wxNORMAL_FONT.getPointSize(), weight: wxFONTWEIGHT_BOLD));
    final WxButton closeButton = WxButton(this, _closeId, woTr('Close'), size: const WxSize(84, -1));
    closeButton.bindButtonEvent((_) => closePanel(), _closeId);
    _log = _ChatLog(this);
    final WxBoxSizer head = WxBoxSizer(wxHORIZONTAL);
    head.add(title, proportion: 1, flag: wxALIGN_CENTER_VERTICAL);
    head.add(closeButton);
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.addSizer(head, flag: wxEXPAND | wxALL, border: 8);
    sizer.add(_log, proportion: 1, flag: wxEXPAND);
    final WxBoxSizer buttons = WxBoxSizer(wxVERTICAL);
    for (final (int i, String text) in _agent.suggestions.indexed) {
      final WxButton button = WxButton(this, _suggestionId + i, text);
      button.bindButtonEvent((_) => send(text), _suggestionId + i);
      _suggestions.add(button);
      buttons.add(button, flag: wxEXPAND | wxTOP, border: 4);
    }
    sizer.addSizer(buttons, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 8);
    _text = WxTextCtrl(this, _textId);
    _send = WxButton(this, _sendId, woTr('Send'), size: const WxSize(84, -1));
    _send.bindButtonEvent((_) => _chat.isRunning ? _chat.stop() : send(_text.getValue()), _sendId);
    final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
    line.add(_text, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 6);
    line.add(_send, flag: wxALIGN_CENTER_VERTICAL);
    sizer.addSizer(line, flag: wxEXPAND | wxALL, border: 8);
    setSizer(sizer);
    show(show: false);
    _chat = _newChat();
    _showChat();
  }

  /// The width of the pane.
  static const int width = 320;

  // time to see each step
  static const Duration _pause = Duration(milliseconds: 500);

  static const int _closeId = 5950;
  static const int _textId = 5951;
  static const int _sendId = 5952;
  static const int _suggestionId = 5955;

  final WoAgentWindow _window;
  final WoAgent Function() _createAgent;

  /// The pane has been shown or hidden.
  final void Function() onShown;

  /// The pane has closed and the document can take the focus.
  final void Function() onLeave;

  late WoAgent _agent;
  late WoAgentChat _chat;
  late final _ChatLog _log;
  late final WxTextCtrl _text;
  late final WxButton _send;
  final List<WxButton> _suggestions = <WxButton>[];

  /// The chat.
  WoAgentChat get chat => _chat;

  WoAgentChat _newChat() => WoAgentChat(
      WoMcpTools(windows: () => <WoAgentWindow>[_window], grant: () => WoGrant.edit),
      onChanged: _showChat,
      pause: _pause);

  /// Another document is shown: a new chat begins.
  void setDocument() {
    _chat.close();
    _agent = _createAgent();
    _chat = _newChat();
    _showChat();
  }

  /// Before the window goes: the agent stops and nothing follows any more.
  void stop() => _chat.close();

  void _showChat() {
    final bool running = _chat.isRunning;
    for (final WxButton button in _suggestions) {
      button.enable(enable: !running);
    }
    _send.setLabel(running ? woTr('Stop') : woTr('Send'));
    if (isShown()) _log.setMessages(_agent.greeting, _chat.messages);
  }

  /// Sends [request] to the agent.
  void send(String request) {
    if (request.trim().isEmpty || _chat.isRunning) return;
    _text.changeValue('');
    unawaited(_chat.send(_agent, request.trim()));
  }

  // ---- Showing ----

  void _show(bool shown) {
    show(show: shown);
    getParent()?.layout();
    _showChat();
    onShown();
  }

  /// Shows the pane.
  void openPanel() {
    if (!isShown()) _show(true);
  }

  /// Hides the pane and stops the agent; the chat is kept.
  void closePanel() {
    if (!isShown()) return;
    _chat.stop();
    _show(false);
    onLeave();
  }

  /// Handles Enter (sends) and Esc (stops the agent) in the field. Returns
  /// whether the key was handled.
  bool onKey(WxKeyEvent event) {
    if (!isShown() || event.getEventObject() != _text) return false;
    switch (event.getKeyCode()) {
      case WXK_RETURN || WXK_NUMPAD_ENTER:
        send(_text.getValue());
        return true;
      case WXK_ESCAPE:
        _chat.stop();
        return true;
      default:
        return false;
    }
  }
}

// The messages, the last one at the bottom.
class _ChatLog extends WxScrolledWindow {
  _ChatLog(WxWindow parent) : super(parent, -1, size: const WxSize(-1, 60), style: wxBORDER_NONE | wxVSCROLL) {
    setScrollRate(0, _step);
    bindPaintEvent(_onPaint);
    bindSizeEvent((WxSizeEvent event) {
      _arrange();
      event.skip();
    });
  }

  static const int _step = 10;
  static const int _pad = 8;
  // the words of the user begin further right
  static const int _indent = 40;

  String _greeting = '';
  List<WoAgentMessage> _messages = const <WoAgentMessage>[];
  List<_Entry> _entries = const <_Entry>[];
  int _height = 0;

  void setMessages(String greeting, List<WoAgentMessage> messages) {
    _greeting = greeting;
    _messages = messages;
    _arrange();
    // (not getVirtualSize: in Flutter it is that of the last frame)
    final int below = _height - getClientSize().height;
    if (below > 0) scroll(0, (below + _step - 1) ~/ _step);
  }

  void _arrange() {
    final int width = getClientSize().width;
    if (width <= _indent + 4 * _pad) return;
    final int line = getTextExtent('Ag').y + 2;
    final List<_Entry> entries = <_Entry>[];
    int y = _pad;
    void add(String text, WoAgentMessageKind kind, {bool isFailed = false}) {
      final int left = kind == WoAgentMessageKind.user ? _pad + _indent : _pad;
      final List<String> lines = woWrapText(text, width - left - 3 * _pad, (String s) => getTextExtent(s).x);
      final int height = lines.length * line + _pad;
      entries.add((lines: lines, kind: kind, isFailed: isFailed, left: left, y: y, height: height, line: line));
      y += height + _pad ~/ 2;
    }

    add(_greeting, WoAgentMessageKind.agent);
    for (final WoAgentMessage m in _messages) {
      final String? result = m.result;
      add(result == null ? m.text : '${m.text}\n→ $result', m.kind, isFailed: m.isFailed);
    }
    _entries = entries;
    _height = y;
    setVirtualSize(WxSize(width, y));
    refresh();
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    doPrepareDC(dc);
    final WxColour back = wxGetSystemSettings().getColour(wxSYS_COLOUR_WINDOW);
    final WxColour text = wxGetSystemSettings().getColour(wxSYS_COLOUR_WINDOWTEXT);
    final WxColour grey = WxColour(0x80, 0x80, 0x80);
    final WxColour red = WxColour(0xd0, 0x40, 0x30);
    final WxColour accent = wxGetSystemSettings().getColour(wxSYS_COLOUR_HIGHLIGHT);
    final WxSize size = getClientSize();
    final int top = getViewStart().y * _step;
    dc.setPen(WxPen(back));
    dc.setBrush(WxBrush(back));
    dc.drawRectangle(0, top, size.width, size.height);
    dc.setFont(getFont());
    for (final _Entry e in _entries) {
      if (e.y > top + size.height || e.y + e.height < top) continue;
      final bool isTool = e.kind == WoAgentMessageKind.tool;
      final bool isBad = e.isFailed || e.kind == WoAgentMessageKind.error;
      // a frame around the words of the user, a bar beside the tools
      if (e.kind == WoAgentMessageKind.user) {
        dc.setPen(WxPen(accent));
        dc.setBrush(WxBrush(back));
        dc.drawRoundedRectangle(e.left, e.y, size.width - e.left - _pad, e.height, 6);
      } else if (isTool) {
        dc.setPen(WxPen(isBad ? red : grey));
        dc.drawLine(e.left + 2, e.y + _pad ~/ 2, e.left + 2, e.y + e.height - _pad ~/ 2);
      }
      dc.setTextForeground(isBad ? red : (isTool ? grey : text));
      int y = e.y + _pad ~/ 2;
      for (final String line in e.lines) {
        dc.drawText(line, e.left + _pad, y);
        y += e.line;
      }
    }
  }
}

typedef _Entry = ({
  List<String> lines,
  WoAgentMessageKind kind,
  bool isFailed,
  int left,
  int y,
  int height,
  int line,
});
