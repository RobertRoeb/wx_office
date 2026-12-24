// The pane with the comments of the document, at the right of the text.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../commands/text_edits.dart';
import '../view/document_view.dart';

/// Lists the comments with their answers, in the order of the text, and has a
/// field to write one, to answer the selected one or to change it. A click on
/// a comment shows its text in the document; the caret in a text with a comment
/// selects that in the list.
///
/// The frame tells it with [documentChanged] and [selectionChanged] what
/// happens, and gives it the keys first ([onKey]: Ctrl/Cmd+Enter sends the text
/// of the field, Esc leaves it).
class WxCommentsPanel extends WxPanel {
  /// Creates the pane, hidden.
  WxCommentsPanel(WxWindow parent, this.view, {required this.edit, required this.onShown, required this.onState})
      : super(parent, -1, size: const WxSize(width, -1), style: wxTAB_TRAVERSAL) {
    WxButton button(String label, void Function() action) {
      final int id = _nextId++;
      final WxButton result = WxButton(this, id, woTr(label), size: const WxSize(84, -1));
      result.bindButtonEvent((_) => action(), id);
      return result;
    }

    final WxStaticText title = WxStaticText(this, -1, woTr('Comments'));
    title.setFont(WxFont(wxNORMAL_FONT.getPointSize(), weight: wxFONTWEIGHT_BOLD));
    final WxButton closeButton = button(woTrMark('Close'), closePanel);
    _list = _CommentList(this, onSelect: _select);
    _label = WxStaticText(this, -1, '');
    _text = WxTextCtrl(this, _textId, style: wxTE_MULTILINE, size: const WxSize(-1, 72));
    _send = button(woTrMark('Send'), send);
    _change = button(woTrMark('Change'), _startChange);
    _cancel = button(woTrMark('Cancel'), _cancelDraft);
    _resolve = button(woTrMark('Resolve'), toggleResolved);
    _delete = button(woTrMark('Delete'), deleteSelected);
    _name = WxTextCtrl(this, _textId + 1, value: woUserName);
    woLoadUserName().then((_) => _name.changeValue(woUserName));

    final WxBoxSizer head = WxBoxSizer(wxHORIZONTAL);
    head.add(title, proportion: 1, flag: wxALIGN_CENTER_VERTICAL);
    head.add(closeButton);
    final WxBoxSizer first = WxBoxSizer(wxHORIZONTAL);
    first.add(_send);
    first.add(_change, flag: wxLEFT, border: 6);
    first.add(_cancel, flag: wxLEFT, border: 6);
    final WxBoxSizer second = WxBoxSizer(wxHORIZONTAL);
    second.add(_resolve);
    second.add(_delete, flag: wxLEFT, border: 6);
    final WxBoxSizer author = WxBoxSizer(wxHORIZONTAL);
    author.add(WxStaticText(this, -1, woTr('Your name:')), flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 6);
    author.add(_name, proportion: 1);
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.addSizer(head, flag: wxEXPAND | wxALL, border: 8);
    sizer.add(_list, proportion: 1, flag: wxEXPAND);
    sizer.add(_label, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 8);
    sizer.add(_text, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 8);
    sizer.addSizer(first, flag: wxLEFT | wxRIGHT | wxTOP, border: 8);
    sizer.addSizer(second, flag: wxLEFT | wxRIGHT | wxTOP, border: 8);
    sizer.addSizer(author, flag: wxEXPAND | wxALL, border: 8);
    setSizer(sizer);
    show(show: false);
  }

  /// The width of the pane.
  static const int width = 290;

  /// The view of the document.
  final WxDocumentView view;

  /// Applies an edit to the document and shows the selection it returns.
  final void Function(WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) edit;

  /// The pane has been shown or hidden.
  final void Function() onShown;

  /// [hasComments], [hasSelected] or [isResolved] has changed.
  final void Function() onState;
  (bool, bool, bool) _state = (false, false, false);

  static const int _textId = 5980;
  int _nextId = _textId + 2;

  late final _CommentList _list;
  late final WxStaticText _label;
  late final WxTextCtrl _text;
  late final WxTextCtrl _name;
  late final WxButton _send;
  late final WxButton _change;
  late final WxButton _cancel;
  late final WxButton _resolve;
  late final WxButton _delete;

  List<WoCommentThread> _threads = const <WoCommentThread>[];
  // the comment or answer that is selected
  String? _selected;
  _Draft _draft = _Draft.reply;
  Timer? _timer;
  // the view selects what was clicked here
  bool _showing = false;

  WoCommentThread? get _thread {
    final String? id = _selected;
    if (id == null) return null;
    for (final WoCommentThread t in _threads) {
      if (t.comment.id == id || t.replies.any((WoComment c) => c.id == id)) return t;
    }
    return null;
  }

  /// Whether a comment is selected.
  bool get hasSelected => _thread != null;

  /// Whether the document has comments.
  bool get hasComments => _threads.isNotEmpty;

  /// Whether the selected comment is resolved.
  bool get isResolved => _thread?.isResolved ?? false;

  // ---- The document ----

  /// Another document is shown: the pane opens if it has comments.
  void setDocument() {
    _draft = _Draft.reply;
    _selected = null;
    _text.changeValue('');
    _update();
    final int room = getParent()?.getClientSize().x ?? 0;
    final bool open = _threads.any((WoCommentThread t) => !t.isResolved) && room >= 3 * width && !wxTheApp.isTouch();
    if (open != isShown()) _show(open);
  }

  /// The document has changed.
  void documentChanged() {
    _timer?.cancel();
    // a moment after the last change: typing in a long document stays quick
    _timer = Timer(const Duration(milliseconds: 200), _update);
  }

  /// Before the window goes: nothing follows any more.
  void stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _update() {
    stopTimer();
    _threads = view.document?.commentThreads ?? const <WoCommentThread>[];
    if (_thread == null) {
      _selected = null;
      if (_draft == _Draft.change) _draft = _Draft.reply;
    }
    _showState();
  }

  // The list, the marks in the text and the buttons.
  void _showState() {
    final WoCommentThread? thread = _thread;
    if (isShown()) _list.setThreads(_threads, _selected);
    view.showComments(_threads.isEmpty
        ? null
        : <WoCommentMark>[
            for (final WoCommentThread t in _threads)
              if (!t.isResolved || t == thread)
                (start: t.start, end: t.end, isSelected: isShown() && t.comment.id == thread?.comment.id),
          ]);
    _label.setLabel(switch (_draft) {
      _Draft.add => woTr('New comment on the selected text:'),
      _Draft.change => woTr('Change the text:'),
      _Draft.reply when thread != null => woTr('Answer:'),
      _Draft.reply => woTr('Select text, then "Comment"'),
    });
    final bool selected = thread != null;
    _text.enable(enable: selected || _draft == _Draft.add);
    _send.enable(enable: selected || _draft == _Draft.add);
    _change.enable(enable: selected && _draft == _Draft.reply);
    _cancel.enable(enable: _draft != _Draft.reply);
    _resolve.enable(enable: selected && _draft == _Draft.reply);
    _resolve.setLabel(isResolved ? woTr('Reopen') : woTr('Resolve'));
    _delete.enable(enable: selected && _draft == _Draft.reply);
    final (bool, bool, bool) state = (hasComments, hasSelected, isResolved);
    if (state != _state) {
      _state = state;
      onState();
    }
  }

  /// The caret has moved: the comment on the text there is selected.
  void selectionChanged() {
    if (_showing || _draft != _Draft.reply || _threads.isEmpty || !isShown()) return;
    final WoViewSelection? selection = view.selection;
    if (selection == null || selection.map.story != null || selection.map.notes != null) return;
    final WoTextMap map = selection.map;
    WoCommentThread? found;
    for (final WoCommentThread t in _threads) {
      if (!map.contains(t.start.paragraph) || !map.contains(t.end.paragraph)) continue;
      if (map.compare(WoTextPosition(t.start.paragraph, t.start.offset), selection.caret) <= 0 &&
          map.compare(selection.caret, WoTextPosition(t.end.paragraph, t.end.offset)) <= 0) {
        found = t; // the one that starts last
      }
    }
    if (found == null || found.comment.id == _thread?.comment.id) return;
    _selected = found.comment.id;
    _showState();
  }

  void _select(String id) {
    if (_draft != _Draft.reply) return;
    _selected = id;
    final WoCommentThread? thread = _thread;
    if (thread != null) {
      _showing = true;
      view.select((anchor: thread.start, caret: thread.end));
      _showing = false;
    }
    _showState();
  }

  /// Selects the next comment, or with [back] the one before.
  void next({bool back = false}) {
    if (_threads.isEmpty) return;
    if (!isShown()) openPanel();
    final int now = _threads.indexWhere((WoCommentThread t) => t.comment.id == _thread?.comment.id);
    final int index = now < 0 ? (back ? _threads.length - 1 : 0) : (now + (back ? -1 : 1)) % _threads.length;
    _select(_threads[index].comment.id);
  }

  // ---- Showing ----

  void _show(bool shown) {
    show(show: shown);
    _showState();
    getParent()?.layout();
    onShown();
  }

  /// Shows the pane.
  void openPanel() {
    if (!isShown()) _show(true);
  }

  /// Hides the pane; the texts with comments stay marked.
  void closePanel() {
    if (!isShown()) return;
    _draft = _Draft.reply;
    _show(false);
    view.setFocus();
  }

  /// Handles Ctrl/Cmd+Enter and Esc in the field. Returns whether the key was
  /// handled.
  bool onKey(WxKeyEvent event) {
    if (!isShown() || event.getEventObject() != _text) return false;
    switch (event.getKeyCode()) {
      case WXK_RETURN || WXK_NUMPAD_ENTER when event.cmdDown():
        send();
        return true;
      case WXK_ESCAPE:
        _cancelDraft();
        return true;
      default:
        return false;
    }
  }

  // ---- Editing ----

  /// Begins a comment on the selected text, or on the word at the caret.
  void startComment() {
    final WoViewSelection? selection = view.selection;
    if (selection == null) return;
    if (selection.anchor == selection.caret) {
      final ({WoTextPosition start, WoTextPosition end}) word = selection.map.wordAt(selection.caret);
      if (word.start.paragraph == word.end.paragraph) {
        final String text = word.start.paragraph.text.substring(word.start.offset, word.end.offset).trimRight();
        if (text.trim().isNotEmpty) {
          view.select((
            anchor: (paragraph: word.start.paragraph, offset: word.start.offset),
            caret: (paragraph: word.start.paragraph, offset: word.start.offset + text.length),
          ));
        }
      }
    }
    _draft = _Draft.add;
    _text.changeValue('');
    if (isShown()) {
      _showState();
    } else {
      openPanel();
    }
    _text.setFocus();
  }

  void _startChange() {
    final WoComment? comment = _comment;
    if (comment == null) return;
    _draft = _Draft.change;
    _text.changeValue(comment.text.replaceAll(RegExp('$woObjectCharacter ?'), ''));
    _showState();
    _text.setFocus();
  }

  WoComment? get _comment {
    final WoCommentThread? thread = _thread;
    if (thread == null) return null;
    return <WoComment>[thread.comment, ...thread.replies].firstWhere((WoComment c) => c.id == _selected);
  }

  void _cancelDraft() {
    _draft = _Draft.reply;
    _text.changeValue('');
    _showState();
    view.setFocus();
  }

  /// The user as the author of comments.
  WoCommentAuthor get author {
    final String typed = _name.getValue().trim();
    final String name = typed.isEmpty ? woUserName : typed;
    return (name: name, initials: woInitialsOf(name));
  }

  /// Adds the comment or the answer in the field, or changes the text.
  void send() {
    final String text = _text.getValue().replaceAll('\r\n', '\n').trim();
    if (text.isEmpty) return;
    unawaited(woSetUserName(_name.getValue().trim()));
    final WoCommentAuthor author = this.author;
    final DateTime now = DateTime.now();
    final String? id = _selected;
    final Set<String> before = <String>{for (final WoCommentThread t in _threads) t.comment.id};
    bool done = false;
    switch (_draft) {
      case _Draft.add:
        final WoViewSelection? selection = view.selection;
        if (selection == null) return;
        final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
        edit((WoHistory history, WoTextSelection s) {
          final WoTextPoint start = forward ? s.anchor : s.caret;
          final WoTextPoint end = forward ? s.caret : s.anchor;
          history.transact(woTrMark('Comment'),
              () => history.apply(WoAddComment(start, end, text, author: author, date: now)), selection: s);
          done = true;
          final WoCommentThread added =
              history.document.commentThreads.firstWhere((WoCommentThread t) => !before.contains(t.comment.id));
          _selected = added.comment.id;
          return (anchor: added.start, caret: added.end);
        });
      case _Draft.reply when id != null:
        done = _apply(woTrMark('Answer'), WoReplyToComment(id, text, author: author, date: now));
      case _Draft.change when id != null:
        done = _apply(woTrMark('Change comment'), WoSetCommentText(id, text));
      default:
        return;
    }
    if (!done) return;
    _draft = _Draft.reply;
    _text.changeValue('');
    _update();
  }

  /// Marks the selected comment as resolved, or opens it again.
  void toggleResolved() {
    final WoCommentThread? thread = _thread;
    if (thread == null) return;
    _apply(thread.isResolved ? woTrMark('Reopen comment') : woTrMark('Resolve comment'),
        WoResolveComment(thread.comment.id, resolved: !thread.isResolved));
    _update();
  }

  /// Deletes the selected comment with its answers, or the selected answer.
  void deleteSelected() {
    final WoCommentThread? thread = _thread;
    final String? id = _selected;
    if (thread == null || id == null) return;
    if (_apply(woTrMark('Delete comment'), WoDeleteComment(id))) {
      _selected = id == thread.comment.id ? null : thread.comment.id;
    }
    _update();
  }

  bool _apply(String label, WoEdit change) {
    bool done = false;
    _showing = true;
    edit((WoHistory history, WoTextSelection s) {
      final WoTextPoint caret = history.transact(label, () => history.apply(change).caret, selection: s);
      done = true;
      return (anchor: caret, caret: caret);
    });
    _showing = false;
    return done;
  }
}

// What the text in the field will be.
enum _Draft { add, reply, change }

// The list: every comment as a card, its answers indented below it.
class _CommentList extends WxScrolledWindow {
  _CommentList(WxWindow parent, {required this.onSelect}) : super(parent, -1, style: wxBORDER_NONE | wxVSCROLL) {
    setScrollRate(0, 10);
    bindPaintEvent(_onPaint);
    bindSizeEvent((WxSizeEvent event) {
      _arrange();
      event.skip();
    });
    bindLeftDownEvent((WxMouseEvent event) {
      final int y = calcUnscrolledPosition(event.getPosition()).y;
      for (final _Card card in _cards) {
        if (y >= card.y && y < card.y + card.height) {
          onSelect(card.id);
          return;
        }
      }
    });
  }

  final void Function(String id) onSelect;
  List<WoCommentThread> _threads = const <WoCommentThread>[];
  String? _selected;
  List<_Card> _cards = const <_Card>[];

  final WxFont _bold = WxFont(wxNORMAL_FONT.getPointSize(), weight: wxFONTWEIGHT_BOLD);
  static const int _pad = 8;
  static const int _indent = 16;

  void setThreads(List<WoCommentThread> threads, String? selected) {
    final bool moved = selected != _selected;
    _threads = threads;
    _selected = selected;
    _arrange();
    if (!moved) return;
    for (final _Card card in _cards) {
      if (card.id != selected) continue;
      final int top = getViewStart().y * 10;
      final int height = getClientSize().height;
      if (card.y < top || card.y + card.height > top + height) scroll(0, card.y ~/ 10);
    }
  }

  void _arrange() {
    final int width = getClientSize().width;
    final List<_Card> cards = <_Card>[];
    final int line = getTextExtent('Ag').y + 2;
    int y = 0;
    for (final WoCommentThread t in _threads) {
      for (final WoComment c in <WoComment>[t.comment, ...t.replies]) {
        final int left = c == t.comment ? _pad : _pad + _indent;
        final List<String> lines = _wrap(c.text.replaceAll(RegExp('$woObjectCharacter ?'), ''), width - left - _pad);
        final int height = (lines.length + 2) * line + 2 * _pad;
        cards.add(_Card(c.id, c.author, _date(c.date) + (c == t.comment && t.isResolved ? ' · ${woTr('Resolved')}' : ''),
            lines, left, y, height, line,
            isFirst: c == t.comment, isResolved: t.isResolved));
        y += height;
      }
    }
    _cards = cards;
    setVirtualSize(WxSize(width, y));
    refresh();
  }

  static String _date(DateTime? d) {
    if (d == null) return '';
    String two(int n) => '$n'.padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  // The lines of [text] in [width] pixels.
  List<String> _wrap(String text, int width) {
    final List<String> result = <String>[];
    bool fits(String s) => getTextExtent(s).x <= width;
    for (final String paragraph in text.split('\n')) {
      String line = '';
      for (String word in paragraph.split(' ')) {
        final String longer = line.isEmpty ? word : '$line $word';
        if (fits(longer)) {
          line = longer;
          continue;
        }
        if (line.isNotEmpty) result.add(line);
        // a word wider than the pane is broken
        while (!fits(word) && word.length > 1) {
          int n = word.length - 1;
          while (n > 1 && !fits(word.substring(0, n))) {
            n--;
          }
          result.add(word.substring(0, n));
          word = word.substring(n);
        }
        line = word;
      }
      result.add(line);
    }
    return result;
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    doPrepareDC(dc);
    final WxColour back = wxGetSystemSettings().getColour(wxSYS_COLOUR_WINDOW);
    final WxColour text = wxGetSystemSettings().getColour(wxSYS_COLOUR_WINDOWTEXT);
    final WxColour grey = WxColour(0x80, 0x80, 0x80);
    final WxColour accent = wxGetSystemSettings().getColour(wxSYS_COLOUR_HIGHLIGHT);
    final int width = getClientSize().width;
    final int top = getViewStart().y * 10;
    final int bottom = top + getClientSize().height;
    dc.setPen(WxPen(back));
    dc.setBrush(WxBrush(back));
    dc.drawRectangle(0, top, width, bottom - top);
    for (final _Card card in _cards) {
      if (card.y > bottom || card.y + card.height < top) continue;
      if (card.isFirst) {
        dc.setPen(WxPen(WxColour(0xc0, 0xc0, 0xc0)));
        dc.drawLine(0, card.y, width, card.y);
      }
      if (card.id == _selected) {
        dc.setPen(WxPen(accent));
        dc.setBrush(WxBrush(accent));
        dc.drawRectangle(card.left - _pad + 1, card.y + 3, 3, card.height - 6);
      }
      int y = card.y + _pad;
      dc.setFont(_bold);
      dc.setTextForeground(card.isResolved ? grey : text);
      dc.drawText(card.author, card.left, y);
      dc.setFont(getFont());
      dc.setTextForeground(grey);
      dc.drawText(card.about, card.left, y += card.line);
      dc.setTextForeground(card.isResolved ? grey : text);
      for (final String line in card.lines) {
        dc.drawText(line, card.left, y += card.line);
      }
    }
  }
}

class _Card {
  const _Card(this.id, this.author, this.about, this.lines, this.left, this.y, this.height, this.line,
      {required this.isFirst, required this.isResolved});

  final String id;
  final String author;
  final String about;
  final List<String> lines;
  final int left;
  final int y;
  final int height;
  final int line;
  final bool isFirst;
  final bool isResolved;
}
