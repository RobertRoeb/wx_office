// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The row above the status bar to find and replace text.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart' show WoTextPosition;
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../commands/find_edits.dart';
import '../commands/text_edits.dart';
import '../view/document_view.dart';

/// Finds and replaces text in [view]: a field for the text, buttons for
/// the next and the previous match, their number, and a second row to
/// replace them. Hidden until [open].
///
/// A row of the window and not a dialog, so that it never covers the text
/// that was found, and the document can be edited meanwhile. All
/// matches are marked in the view while it is open; the search follows
/// the text as it is typed.
///
/// It searches the text that is edited: the body with its tables, or the
/// header or footer the caret is in.
class WxFindPanel extends WxPanel {
  /// Creates the panel in [parent], hidden. [edit] applies an edit to the
  /// document and shows it; [onMessage] shows a message.
  WxFindPanel(WxWindow parent, this.view, {required this.edit, required this.onMessage}) : super(parent, -1) {
    _find = WxTextCtrl(this, _findId, style: wxTE_PROCESS_ENTER);
    _find.setHint(woTr('Find'));
    _find.bindTextEvent((_) => _onTyped(), _findId);
    _previousButton = _iconButton('edit.find_previous', woTr('Previous match'), () => next(back: true));
    _nextButton = _iconButton('edit.find_next', woTr('Next match'), next);
    _count = WxStaticText(this, -1, '', size: const WxSize(110, -1));
    final WxBitmapButton closeButton = _iconButton('edit.find_close', woTr('Close'), closePanel);

    WxCheckBox box(String label, bool Function() get, void Function(bool value) set) {
      final int id = _nextId++;
      final WxCheckBox result = WxCheckBox(this, id, woTr(label));
      result.bindCheckboxEvent((_) {
        set(result.getValue());
        _showOptions();
        _onTyped();
      }, id);
      _boxes.add((result, get));
      return result;
    }

    // twice: in the first row, and where that is too narrow in one of
    // their own
    List<WxCheckBox> options() => <WxCheckBox>[
          box(woTrMark('Match case'), () => _matchCase, (bool v) => _matchCase = v),
          box(woTrMark('Whole words'), () => _wholeWords, (bool v) => _wholeWords = v),
        ];
    _wideOptions = options();
    _narrowOptions = options();

    _replace = WxTextCtrl(this, -1, style: wxTE_PROCESS_ENTER);
    _replace.setHint(woTr('Replace with'));
    WxButton button(String label, void Function() action) {
      final int id = _nextId++;
      final WxButton result = WxButton(this, id, woTr(label));
      result.bindButtonEvent((_) => action(), id);
      return result;
    }

    _replaceButton = button(woTrMark('Replace'), replaceCurrent);
    _replaceAllButton = button(woTrMark('Replace all'), replaceAll);

    const int middle = wxALIGN_CENTER_VERTICAL;
    final WxBoxSizer first = WxBoxSizer(wxHORIZONTAL);
    first.add(_find, proportion: 2, flag: middle | wxRIGHT, border: 6);
    first.add(_previousButton, flag: middle);
    first.add(_nextButton, flag: middle | wxRIGHT, border: 6);
    first.add(_count, proportion: 1, flag: middle | wxRIGHT, border: 6);
    for (final WxCheckBox option in _wideOptions) {
      first.add(option, flag: middle | wxRIGHT, border: 12);
    }
    first.add(closeButton, flag: middle);
    final WxBoxSizer options2 = WxBoxSizer(wxHORIZONTAL);
    for (final WxCheckBox option in _narrowOptions) {
      options2.add(option, flag: middle | wxRIGHT | wxTOP, border: 6);
    }
    final WxBoxSizer second = WxBoxSizer(wxHORIZONTAL);
    second.add(_replace, proportion: 1, flag: middle | wxRIGHT | wxTOP, border: 6);
    second.add(_replaceButton, flag: middle | wxRIGHT | wxTOP, border: 6);
    second.add(_replaceAllButton, flag: middle | wxTOP, border: 6);
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.addSizer(first, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: 8);
    sizer.addSizer(options2, flag: wxLEFT | wxRIGHT, border: 8);
    sizer.addSizer(second, flag: wxEXPAND | wxLEFT | wxRIGHT, border: 8);
    sizer.addSpacer(8);
    setSizer(sizer);
    _showOptions();
    _arrange();
    show(show: false);
  }

  /// The view of the document.
  final WxDocumentView view;

  /// Applies an edit to the document and shows the selection it returns.
  final void Function(WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) edit;

  /// Shows a message.
  final void Function(String text) onMessage;

  static const int _findId = 5930;
  int _nextId = _findId + 1;

  late final WxTextCtrl _find;
  late final WxTextCtrl _replace;
  late final WxStaticText _count;
  late final WxBitmapButton _previousButton;
  late final WxBitmapButton _nextButton;
  late final WxButton _replaceButton;
  late final WxButton _replaceAllButton;
  late final List<WxCheckBox> _wideOptions;
  late final List<WxCheckBox> _narrowOptions;
  final List<(WxCheckBox, bool Function())> _boxes = <(WxCheckBox, bool Function())>[];
  final List<(WxBitmapButton, String)> _icons = <(WxBitmapButton, String)>[];
  bool _matchCase = false;
  bool _wholeWords = false;
  bool _replacing = false;
  bool _narrow = false;

  // What was found, and for what: the text, the document and its state.
  WoSearchResult? _result;
  Object? _resultFor;

  static const int _iconSize = 16;

  WxBitmapButton _iconButton(String icon, String label, void Function() action) {
    final int id = _nextId++;
    final bool touch = wxTheApp.isTouch();
    final WxBitmapButton button = WxBitmapButton(this, id, wxArtBitmap(icon, _iconSize),
        size: touch ? const WxSize(40, 40) : const WxSize(26, 24), style: wxBORDER_NONE);
    button.setToolTip(label);
    button.bindButtonEvent((_) => action(), id);
    _icons.add((button, icon));
    return button;
  }

  /// Sets the icons again, in the colours of the current appearance.
  void makeIcons() {
    for (final (WxBitmapButton button, String icon) in _icons) {
      button.setBitmap(wxArtBitmap(icon, _iconSize));
    }
  }

  void _showOptions() {
    for (final (WxCheckBox box, bool Function() get) in _boxes) {
      box.setValue(get());
    }
  }

  // The width from which the options are in the first row.
  static const int _wideFrom = 640;

  // Shows the parts for the width of the window and for replacing.
  void _arrange() {
    final int width = getParent()?.getClientSize().x ?? 0;
    _narrow = width > 0 && width < _wideFrom;
    for (final WxCheckBox box in _wideOptions) {
      box.show(show: !_narrow);
    }
    for (final WxCheckBox box in _narrowOptions) {
      box.show(show: _narrow);
    }
    for (final WxWindow w in <WxWindow>[_replace, _replaceButton, _replaceAllButton]) {
      w.show(show: _replacing);
    }
  }

  /// The size of the window has changed.
  void windowResized() {
    if (!isShown()) return;
    final int width = getParent()?.getClientSize().x ?? 0;
    if (width > 0 && _narrow != width < _wideFrom) _layoutAgain();
  }

  void _layoutAgain() {
    _arrange();
    invalidateBestSize();
    layout();
    getParent()?.layout();
  }

  /// Shows the panel, with the row to replace text if [replace], and takes
  /// the selected text (within a paragraph) as the text to look for.
  void open({required bool replace}) {
    final WoViewSelection? selection = view.selection;
    if (selection != null && selection.anchor.paragraph == selection.caret.paragraph) {
      final String text = woSelectedText(selection);
      if (text.isNotEmpty && text.length <= 255 && !text.contains('\n')) _find.changeValue(text);
    }
    _replacing = replace;
    show();
    _layoutAgain();
    _update();
    _find.setFocus();
    _find.selectAll();
  }

  /// Hides the panel; the match that was found stays selected.
  void closePanel() {
    if (!isShown()) return;
    _stopTimer();
    _result = null;
    _resultFor = null;
    view.showMatches(null);
    show(show: false);
    getParent()?.layout();
    view.setFocus();
  }

  /// Handles Enter (the next match, with Shift the previous one; in the field
  /// of the replacement: replaces) and Escape (closes). Returns whether
  /// the key was handled.
  bool onKey(WxKeyEvent event) {
    if (!isShown()) return false;
    final Object? target = event.getEventObject();
    final bool inFind = target == _find;
    final bool inReplace = target == _replace;
    switch (event.getKeyCode()) {
      case WXK_ESCAPE when target != view || view.story == null:
        closePanel();
        return true;
      case WXK_RETURN || WXK_NUMPAD_ENTER when inFind && !event.cmdDown() && !event.altDown():
        next(back: event.shiftDown());
        return true;
      case WXK_RETURN || WXK_NUMPAD_ENTER when inReplace && !event.cmdDown() && !event.altDown():
        replaceCurrent();
        return true;
      default:
        return false;
    }
  }

  // The selection of the view, also where it is not laid out yet.
  WoTextSelection? get _selection {
    final (WoTextPosition? anchor, WoTextPosition? caret) = (view.anchor, view.caret);
    if (anchor == null || caret == null) return null;
    return (
      anchor: (paragraph: anchor.paragraph, offset: anchor.offset),
      caret: (paragraph: caret.paragraph, offset: caret.offset),
    );
  }

  // Searches again if the text to look for, the document or the part of it
  // that is edited has changed since the last time.
  WoSearchResult? _search() {
    final WoDocument? document = view.document;
    final String text = _find.getValue();
    if (document == null) return null;
    final String? part = view.story?.part;
    final Object now = (document, _version, part, view.isInNote, text, _matchCase, _wholeWords);
    WoSearchResult? result = _result;
    if (result == null || now != _resultFor) {
      result = _result = WoSearchResult(document, WoSearch(text, matchCase: _matchCase, wholeWords: _wholeWords),
          view.isInNote
              ? view.noteParagraphs
              : document.withTextBoxes(
                  part == null ? document.paragraphs : document.headerFooter(part)?.paragraphs ?? const <WoParagraph>[]));
      _resultFor = now;
    }
    // with the panel closed (F3) nothing is marked
    view.showMatches(isShown() ? result.byParagraph : null);
    return result;
  }

  // Counts the changes of the document.
  int _version = 0;

  /// The document has changed, or another one is shown.
  void documentChanged() {
    _version++;
    _stopTimer();
    // a moment after the last change: typing in a long document stays quick
    if (isShown()) _timer = Timer(const Duration(milliseconds: 200), _update);
  }

  Timer? _timer;

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }

  /// The selection has changed: which match is it?
  void selectionChanged() {
    // (a search only for that would make typing slow)
    if (isShown() && _result != null) _showCount();
  }

  void _update() {
    _search();
    _showCount();
  }

  void _showCount() {
    final WoSearchResult? result = _result;
    final WoTextSelection? selection = _selection;
    final int count = result?.matches.length ?? 0;
    final int index = result == null || selection == null ? -1 : result.indexOf(selection);
    final String text;
    if (_find.getValue().isEmpty) {
      text = '';
    } else if (count == 0) {
      text = woTr('Not found');
    } else if (index < 0) {
      text = woTr('{count} found', args: <String, String>{'count': '$count'});
    } else {
      text = woTr('{index} of {count}', args: <String, String>{'index': '${index + 1}', 'count': '$count'});
    }
    if (_count.getLabel() != text) _count.setLabel(text);
    for (final WxWindow button in <WxWindow>[_previousButton, _nextButton, _replaceButton, _replaceAllButton]) {
      if (button.isEnabled() != count > 0) button.enable(enable: count > 0);
    }
  }

  // The text to look for has been typed: goes to the first match from the
  // selection on.
  void _onTyped() {
    final WoSearchResult? result = _search();
    final WoTextSelection? selection = _selection;
    if (result != null && selection != null) {
      final int index = result.next(selection, including: true);
      if (index >= 0) view.select(result.selectionOf(index));
    }
    _showCount();
  }

  /// Selects the next match, or the previous one with [back]; opens the panel
  /// if there is no text to look for yet.
  void next({bool back = false}) {
    if (_find.getValue().isEmpty) {
      open(replace: _replacing);
      return;
    }
    final WoSearchResult? result = _search();
    final WoTextSelection? selection = _selection;
    if (result == null || selection == null) return;
    final int now = result.indexOf(selection);
    final int index = result.next(selection, back: back);
    if (index < 0) {
      onMessage(woTr('Not found'));
    } else {
      view.select(result.selectionOf(index));
      final bool wrapped = now >= 0 && (back ? index >= now : index <= now);
      onMessage(!wrapped
          ? ''
          : back
              ? woTr('Continued from the end')
              : woTr('Continued from the start'));
    }
    _showCount();
  }

  /// Replaces the match that is selected and goes to the next one; if none is
  /// selected, only goes to the next one, as in Word.
  void replaceCurrent() {
    final WoSearchResult? result = _search();
    final WoTextSelection? selection = _selection;
    if (result == null || selection == null) return;
    final int index = result.indexOf(selection);
    if (index >= 0) {
      edit((WoHistory history, WoTextSelection selection) =>
          woReplaceMatch(history, selection, result, index, _replace.getValue()));
    }
    next();
  }

  /// Replaces all matches.
  void replaceAll() {
    final WoSearchResult? result = _search();
    if (result == null || result.matches.isEmpty) return;
    edit((WoHistory history, WoTextSelection selection) => woReplaceAll(history, selection, result, _replace.getValue()));
    onMessage(woTr('{count} replaced', args: <String, String>{'count': '${result.matches.length}'}));
  }
}
