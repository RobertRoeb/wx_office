// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The pane where the user talks with an agent, at the right of the text.

import 'dart:async';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'text_lines.dart';

/// The chat of a window with its agent, which goes on whether it is shown or
/// not. [WxAgentPanel] shows it.
///
/// The agent runs inside of wxoffice, also in a browser; it needs no program
/// outside and no connection (`WoAgentLink`). It may read and change the
/// document, nothing else.
class WoAgentSession {
  /// Creates a session for [window]. [createAgent] makes a new agent for every
  /// document.
  WoAgentSession(this.window, {required WoAgent Function() createAgent})
      : _createAgent = createAgent,
        _agent = createAgent();

  /// The window that the agent works in.
  final WoAgentWindow window;

  final WoAgent Function() _createAgent;
  WoAgent _agent;
  late WoAgentChat _chat = _newChat();
  final List<void Function()> _listeners = <void Function()>[];

  // time to see each step
  static const Duration _pause = Duration(milliseconds: 500);

  /// The agent.
  WoAgent get agent => _agent;

  /// The messages.
  WoAgentChat get chat => _chat;

  WoAgentChat _newChat() => WoAgentChat(
      WoMcpTools(windows: () => <WoAgentWindow>[window], grant: () => WoGrant.edit),
      onChanged: _changed,
      pause: _pause);

  /// Calls [listener] after every change of the chat.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener added with [addListener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  /// Another document is shown: a new chat begins.
  void setDocument() {
    _chat.close();
    _agent = _createAgent();
    _chat = _newChat();
    _changed();
  }

  /// Before the window goes: the agent stops and nothing follows any more.
  void close() {
    _listeners.clear();
    _chat.close();
  }

  /// Sends [request] to the agent, if it does not work already.
  void send(String request) {
    if (request.trim().isEmpty || _chat.isRunning) return;
    unawaited(_chat.send(_agent, request.trim()));
  }
}

/// Shows a [WoAgentSession]: the words of both, every tool the agent calls with
/// its result, a button for each of its suggestions, and a field to write. If
/// there is no room for the buttons, they are in a menu.
///
/// It lies at the right of the text, or on a phone in a [WxAgentFrame]. Whoever
/// shows it gives it the keys first ([onKey]) and calls [detach] before it
/// goes.
///
/// ```dart
/// final WoAgentSession session = WoAgentSession(frame, createAgent: WoDemoAgent.new);
/// final WxAgentPanel pane = WxAgentPanel(frame, session, onClose: () => frame.close());
/// ```
class WxAgentPanel extends WxPanel {
  /// Creates the pane. [onClose] is called by its button Close.
  WxAgentPanel(WxWindow parent, this.session, {required void Function() onClose})
      : super(parent, -1, size: const WxSize(width, -1), style: wxTAB_TRAVERSAL) {
    WxButton button(int id, String label, void Function() action, {WxSize size = wxDefaultSize}) {
      final WxButton result = WxButton(this, id, label, size: size);
      result.bindButtonEvent((_) => action(), id);
      return result;
    }

    const WxSize small = WxSize(84, -1);
    final WxStaticText title = WxStaticText(this, -1, session.agent.name);
    title.setFont(wxNORMAL_FONT.bold());
    _log = _ChatLog(this);
    final WxBoxSizer head = WxBoxSizer(wxHORIZONTAL);
    head.add(title, proportion: 1, flag: wxALIGN_CENTER_VERTICAL);
    head.add(button(_closeId, woTr('Close'), onClose, size: small));
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.addSizer(head, flag: wxEXPAND | wxALL, border: 8);
    sizer.add(_log, proportion: 1, flag: wxEXPAND);
    final WxBoxSizer buttons = WxBoxSizer(wxVERTICAL);
    for (final (int i, String text) in session.agent.suggestions.indexed) {
      final WxButton suggestion = button(_suggestionId + i, text, () => session.send(text));
      _suggestions.add(suggestion);
      buttons.add(suggestion, flag: wxEXPAND | wxTOP, border: 4);
    }
    _menuButton = button(_menuId, woTr('Suggestions ...'), _showSuggestions);
    _menuButton.show(show: false);
    buttons.add(_menuButton, flag: wxEXPAND | wxTOP, border: 4);
    sizer.addSizer(buttons, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 8);
    _text = WxTextCtrl(this, _textId);
    _send = button(_sendId, woTr('Send'), () => session.chat.isRunning ? session.chat.stop() : _sendText(), size: small);
    final WxBoxSizer line = WxBoxSizer(wxHORIZONTAL);
    line.add(_text, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 6);
    line.add(_send, flag: wxALIGN_CENTER_VERTICAL);
    sizer.addSizer(line, flag: wxEXPAND | wxALL, border: 8);
    setSizer(sizer);
    bindSizeEvent((WxSizeEvent event) {
      _useMenu(getClientSize().height);
      event.skip();
    });
    session.addListener(showChat);
    showChat();
  }

  /// The width of the pane at the right of the text.
  static const int width = 320;

  static const int _closeId = 5950;
  static const int _textId = 5951;
  static const int _sendId = 5952;
  static const int _menuId = 5953;
  static const int _suggestionId = 5955;
  static const int _menuItemId = 5970;

  // what the messages need at least beside the buttons
  static const int _smallestLog = 120;

  /// What it shows.
  final WoAgentSession session;

  late final _ChatLog _log;
  late final WxTextCtrl _text;
  late final WxButton _send;
  late final WxButton _menuButton;
  final List<WxButton> _suggestions = <WxButton>[];
  bool _inMenu = false;

  /// Shows the chat as it is now (it does so by itself while it is shown).
  void showChat() {
    final bool running = session.chat.isRunning;
    for (final WxButton button in <WxButton>[..._suggestions, _menuButton]) {
      button.enable(enable: !running);
    }
    _send.setLabel(running ? woTr('Stop') : woTr('Send'));
    if (isShown()) _log.setMessages(session.agent.greeting, session.chat.messages);
  }

  /// Before the pane is destroyed.
  void detach() => session.removeListener(showChat);

  void _sendText() {
    final String text = _text.getValue();
    _text.changeValue('');
    session.send(text);
  }

  // The buttons, or a menu with them if the pane is [height] pixels high and
  // they leave no room for the messages.
  void _useMenu(int height) {
    if (height <= 0) return;
    final int row = _menuButton.getBestSize().y + 4;
    final bool inMenu = height < _suggestions.length * row + 2 * (row + 16) + _smallestLog;
    if (inMenu == _inMenu) return;
    _inMenu = inMenu;
    for (final WxButton button in _suggestions) {
      button.show(show: !inMenu);
    }
    _menuButton.show(show: inMenu);
    layout();
  }

  void _showSuggestions() {
    final WxMenu menu = WxMenu();
    final List<String> suggestions = session.agent.suggestions;
    for (final (int i, String text) in suggestions.indexed) {
      menu.appendItem(_menuItemId + i, text);
      menu.bindMenuEvent((_) => session.send(text), _menuItemId + i);
    }
    popupMenu(menu);
  }

  /// Handles Enter (sends) and Esc (stops the agent) in the field. Returns
  /// whether the key was handled.
  bool onKey(WxKeyEvent event) {
    if (!isShown() || event.getEventObject() != _text) return false;
    switch (event.getKeyCode()) {
      case WXK_RETURN || WXK_NUMPAD_ENTER:
        if (!session.chat.isRunning) _sendText();
        return true;
      case WXK_ESCAPE:
        session.chat.stop();
        return true;
      default:
        return false;
    }
  }
}

/// The chat on a phone, where nothing has room beside the document: a frame over
/// it. When the agent begins to change the document, the frame goes, so that
/// the user sees what happens; questions are answered in it.
class WxAgentFrame extends WxFrame {
  /// Creates the frame. [onGone] is called when it goes: with true by itself,
  /// because the agent changes the document, with false by the user.
  WxAgentFrame(this.session, {required this.onGone}) : super(null, -1, session.agent.name) {
    // (the pane has Close)
    enableBackHeader(enable: false);
    _panel = WxAgentPanel(this, session, onClose: () => _go(working: false));
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.add(_panel, proportion: 1, flag: wxEXPAND);
    setSizer(sizer);
    bindCharHookEvent((WxKeyEvent event) {
      if (!_panel.onKey(event)) event.skip();
    });
    // the back button of the browser or the phone
    bindCloseWindowEvent((_) => _go(working: false));
    _stays = session.chat.isRunning;
    session.addListener(_onChat);
  }

  /// What it shows.
  final WoAgentSession session;

  /// See the constructor.
  final void Function(bool working) onGone;

  late final WxAgentPanel _panel;
  bool _gone = false;
  // opened by the user while the agent works: then it stays
  bool _stays = false;

  void _onChat() {
    final List<WoAgentMessage> messages = session.chat.messages;
    if (!session.chat.isRunning) _stays = false;
    if (session.chat.isRunning && !_stays && messages.isNotEmpty && messages.last.isChange && !messages.last.isFailed) {
      _go(working: true);
    }
  }

  void _go({required bool working}) {
    if (_gone) return;
    closeFrame();
    onGone(working);
  }

  /// Takes the frame away; [onGone] is not called.
  void closeFrame() {
    if (_gone) return;
    _gone = true;
    session.removeListener(_onChat);
    _panel.detach();
    destroy();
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
  // the font the entries are measured with: getTextExtent() of a window enlarges
  // the text by the text scale, a DC draws in the size of its font
  WxFont _textFont = wxNORMAL_FONT;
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
    _textFont = getFont().scaled(wxTheApp.getTextScale());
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
    dc.setFont(_textFont);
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
