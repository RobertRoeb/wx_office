// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The main window of wxoffice: it shows one document at a time.

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart' show WoPage, WoPlacedFloat, WoTextPosition;
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'agents/agent_link.dart';
import 'commands/caption_edits.dart';
import 'commands/change_edits.dart';
import 'commands/editor_state.dart';
import 'commands/header_edits.dart';
import 'commands/link_edits.dart';
import 'commands/main_commands.dart';
import 'commands/note_edits.dart';
import 'commands/program_commands.dart';
import 'commands/table_edits.dart';
import 'commands/text_edits.dart';
import 'commands/toc_edits.dart';
import 'export/pdf_export.dart';
import 'export/png_export.dart';
import 'ribbon/ribbon_content.dart';
import 'view/document_view.dart';
import 'view/pictures.dart';
import 'window/agent_panel.dart';
import 'window/agents_dialog.dart';
import 'window/caption_dialog.dart';
import 'window/clipboard_data.dart';
import 'window/comments_panel.dart';
import 'window/document_session.dart';
import 'window/find_panel.dart';
import 'window/link_dialog.dart';
import 'window/margins_dialog.dart';
import 'window/page_dialog.dart';
import 'window/picture_distance_dialog.dart';
import 'window/picture_editing.dart';
import 'window/progress_panel.dart';
import 'window/status_bar.dart';
import 'window/table_size_dialog.dart';
import 'window/toc_dialog.dart';

/// A top level window showing one document, its [document].
///
/// From top to bottom: ribbon (File opens the backstage),
/// the document area ([WxDocumentView]) and the own status bar. Nothing is
/// placed in or below the title bar: Save and Print are in the backstage,
/// Undo and Redo in the Clipboard group of the ribbon. Every action
/// is a command of [commands].
///
/// The window may show another document later ([setDocument]): New, Open
/// and Close follow the [woWindowModel] (in wxDart Flutter there is only
/// one window, and New replaces the document in it; in wxDart Web the user
/// chooses between this window and a new browser tab). When the last window
/// showing a document is closed, the start page comes back.
class WxMainFrame extends WxFrame with WoWindowGone implements WoMainCommandHost, WoSelectionHost, WoPictureHost, WoProgramFileHost, WoAgentWindow {
  /// Creates a main window with a new, empty document.
  WxMainFrame() : this.withDocument(WoDocumentSession.newEmpty());

  /// Creates a main window showing [document].
  WxMainFrame.withDocument(WoDocumentSession document)
      : _session = document,
        super(null, -1, '', size: const WxSize(1200, 800)) {
    woSetAppIcon(this);
    woSetMacMenuBar(this, commands);
    _showTitle();
    // On a touch device (a phone, a tablet) pages are shown at the width of
    // the view; the zoom can be changed afterwards.
    if (wxTheApp.isTouch()) state.zoomFit = WoZoomFit.width;
    commands
      ..addAll(woCreateMainCommands(this, mac: wxTheApp.usesCommandKey()))
      ..addAll(woDocumentCommands(this))
      ..add(woPictureCommand(_pictureOfPage))
      ..addAll(woFileCommands(this));

    _document = WxDocumentView(this,
        onPagesChanged: _onPagesChanged,
        onResized: _onViewResized,
        onCommand: _executeFromView,
        onSelectionChanged: _onSelectionChanged,
        onContextMenu: _showContextMenu,
        onDragData: _selectedData);
    // build ribbon after document so that backstage is
    // always above the document
    _ribbon = WxMainRibbon(this, commands, woMainRibbonTabs(state), onError: showMessage, onClicked: _onRibbonClicked);
    _buildBackstage();
    final WxFindPanel find = _find = WxFindPanel(this, _document,
        edit: (WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) =>
            _edit((WoHistory history, WoViewSelection selection) => edit(history, woSelectionOf(selection))),
        onMessage: showMessage);
    _ribbon.addIconMaker(find.makeIcons);
    final WxCommentsPanel comments = _comments = WxCommentsPanel(this, _document,
        edit: (WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) =>
            _edit((WoHistory history, WoViewSelection selection) => edit(history, woSelectionOf(selection))),
        onShown: _onCommentsShown,
        onState: _onCommentState);
    _agent.addListener(_onAgentChat);
    bindButtonEvent((_) => _agent.chat.stop(), _agentStopId);
    bindButtonEvent((_) => _openAgentChat(), _agentChatId);
    final WxAgentPanel agent = _agentPanel = WxAgentPanel(this, _agent, onClose: _closeAgentChat);
    agent.show(show: false);
    _progress = WxProgressPanel(this);
    _statusBar = WxOfficeStatusBar(this, commands, state);
    _ribbon.addIconMaker(_statusBar.makeIcons);
    // after the status bar, which shows the pages
    _document.setDocument(_session.document);
    _session.history.addListener(_onHistoryChanged);

    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.add(_ribbon.bar, flag: wxEXPAND);
    final WxBoxSizer middle = WxBoxSizer(wxHORIZONTAL);
    middle.add(_document, proportion: 1, flag: wxEXPAND);
    middle.add(comments, flag: wxEXPAND);
    middle.add(agent, flag: wxEXPAND);
    sizer.addSizer(middle, proportion: 1, flag: wxEXPAND);
    sizer.add(find, flag: wxEXPAND);
    sizer.add(_progress, flag: wxEXPAND);
    sizer.add(_statusBar, flag: wxEXPAND);
    setSizer(sizer);

    _ribbon.realize();
    // Web: no bar with a back arrow above the ribbon, File has Close
    enableBackHeader(enable: false);
    _showDocumentInfo();
    bindCharHookEvent(_onCharHook);
    _openFrames.add(this);
    woDocumentWindowOpened(this, file: () => _session.file);
    bindCloseWindowEvent(_onClose);
    woAgentLink.addListener(_showAgentState);
    _showAgentState();
    layout();
    comments.setDocument();
    _showCommentState();
    // the caret is shown at the start of the document
    _document.setFocus();
  }

  /// The commands of this window, used by the ribbon, the shortcuts and
  /// agents ([WoAgentLink]).
  @override
  final WoCommandRegistry commands = WoCommandRegistry();

  @override
  final WoEditorState state = WoEditorState();

  /// Gives the document the focus (after a dialog).
  void focusDocument() => _document.setFocus();

  WoDocumentSession _session;
  late final WxMainRibbon _ribbon;
  late final WxDocumentView _document;
  // (null while the window is made: its parts may send events already)
  WxFindPanel? _find;
  WxCommentsPanel? _comments;
  WxAgentPanel? _agentPanel;
  late final WoAgentSession _agent = WoAgentSession(this, createAgent: WoDemoAgent.new);
  WxAgentFrame? _agentFrame;
  // the agent works while its frame has gone (on a phone)
  bool _agentBehind = false;
  // an info bar with a button of the agent may be shown
  bool _agentBar = false;
  late final WxProgressPanel _progress;
  late final WxOfficeStatusBar _statusBar;

  // the labels of the document information that show the document
  late final WxStaticText _infoTitle;
  late final WxStaticText _infoLocation;
  late final List<WxStaticText> _infoStatistics;

  /// The document shown in this window.
  WoDocumentSession get document => _session;

  /// Shows [document] in this window in place of the current one, which
  /// must have been closed with [_closeCurrentDocument] before.
  void setDocument(WoDocumentSession document) {
    _session.history.removeListener(_onHistoryChanged);
    _session.backup.end();
    _session = document;
    _session.history.addListener(_onHistoryChanged);
    _document.setDocument(document.document);
    _find?.documentChanged();
    _comments?.setDocument();
    _agent.setDocument();
    _showCommentState();
    showMessage('');
    _showDocumentInfo();
    // the formatting at the caret (the view, which may have the focus
    // already, does not tell it)
    state.resetFormatting();
    _lastShown = null;
    _onSelectionChanged();
    _ribbon.update();
    _statusBar.updateState();
    layout();
    // fit width or whole page for the pages of this document
    _onViewResized();
    _document.setFocus();
  }

  /// Ends the work with the current document, then calls [then]: at once
  /// if it has no unsaved changes, otherwise after asking whether to save
  /// them (Save, Don't save, Cancel) and, after Save, once it is written.
  /// After Cancel, or when saving fails or no file is chosen, [then] is
  /// not called and nothing changes. Every way of closing or replacing a
  /// document goes through here.
  void _closeCurrentDocument(void Function() then) {
    // first the pictures edited in the paint program: they are saved into it
    if (_editedPictures.isNotEmpty) {
      _editedPictures.first.finish(() => _closeCurrentDocument(then));
      return;
    }
    final WoDocumentSession session = _session;
    if (!session.isModified) {
      then();
      return;
    }
    if (_askingToSave) {
      return;
    }
    _askingToSave = true;
    final WxMessageDialog dialog = WxMessageDialog(
        this, woTr('Do you want to save the changes to {name}?', args: <String, String>{'name': session.name}),
        caption: 'WxOffice', style: wxYES_NO | wxCANCEL | wxICON_WARNING);
    dialog.setExtendedMessage(woTr("Your changes will be lost if you don't save them."));
    dialog.setYesNoCancelLabels(woTr('Save'), woTr("Don't save"), woTr('Cancel'));
    dialog.showModal((int ret, Object? _) {
      _askingToSave = false;
      if (ret == wxID_YES) {
        _save(session).then((bool saved) {
          if (saved) {
            then();
          } else {
            woQuitCancelled();
          }
        });
      } else if (ret == wxID_NO) {
        then();
      } else {
        woQuitCancelled();
      }
    });
  }

  // the question of [_closeCurrentDocument] is shown (a second close
  // request waits for its answer)
  bool _askingToSave = false;

  // the document information, the word count and the title
  void _showDocumentInfo() {
    _infoTitle.setLabel(_session.name);
    _infoLocation.setLabel(_session.location ?? woTr('Not saved yet'));
    final WoDocumentStatistics statistics = _session.statistics;
    final List<int> values = <int>[state.pageCount, statistics.paragraphs, statistics.words, statistics.characters];
    for (int i = 0; i < values.length; i++) {
      _infoStatistics[i].setLabel('${values[i]}');
    }
    _statusBar.setWordCount(statistics.words);
    _showTitle();
    _readChanges();
  }

  // ---- Editing ----

  // A command from the editing keys and the text input of the view.
  void _executeFromView(String id, [Map<String, Object?> params = const <String, Object?>{}]) {
    commands.executeById(id, params);
  }

  static const int _contextMenuId = 5900;

  // The menu of the document: right click, or a long press on touch devices.
  void _showContextMenu(WxPoint position) {
    final WxMenu menu = WxMenu();
    int id = _contextMenuId;
    void add(String commandId) {
      final WoCommand<Object> command = commands.find(commandId)!;
      final int item = id++;
      menu.appendItem(item, woTr(command.label)).enable(command.isEnabled);
      menu.bindMenuEvent((_) => commands.executeById(commandId), item);
    }

    final WoTrackedChange? change = _changesHere().firstOrNull;
    if (change != null) {
      menu.appendItem(id++, woDescribeChange(change)).enable(false);
      add('review.accept_change');
      add('review.reject_change');
      menu.appendSeparator();
    }
    add('edit.cut');
    add('edit.copy');
    add('edit.paste');
    add('edit.paste_text');
    menu.appendSeparator();
    if (isPictureSelected) {
      add('picture.edit');
    }
    if (canPlacePicture) {
      final WxMenu wrap = WxMenu();
      for (final WoMenuEntry entry in woPictureMenu(state)) {
        if (entry.isSeparator) {
          wrap.appendSeparator();
          continue;
        }
        final int item = id++;
        final String label = woTr(entry.label!);
        final bool Function()? isChecked = entry.isChecked;
        final WxMenuItem shown = isChecked == null
            ? wrap.appendItem(item, label)
            : (wrap.appendCheckItem(item, label)..check(isChecked()));
        shown.enable(commands.find(entry.command)!.isEnabled);
        // (events of a submenu go to the menu that is shown)
        menu.bindMenuEvent((_) => commands.executeById(entry.command, entry.params), item);
      }
      menu.appendSubMenu(wrap, woTr('Wrap text'));
    }
    if (_document.selectedPicture != null) add('references.caption');
    if (isPictureSelected || _document.selectedPicture != null) menu.appendSeparator();
    if (state.inLink) add('link.open');
    add('insert.link');
    if (state.inLink) add('link.remove');
    if (state.inBody) add('insert.comment');
    menu.appendSeparator();
    if (state.inTable) {
      add('table.insert_row_above');
      add('table.insert_row_below');
      add('table.insert_column_left');
      add('table.insert_column_right');
      menu.appendSeparator();
      add('table.delete_rows');
      add('table.delete_columns');
      add('table.delete');
      menu.appendSeparator();
      add('table.merge_cells');
      add('table.split_cell_into');
      add('table.distribute_columns');
      menu.appendSeparator();
    }
    final WoViewSelection? selection = _document.selection;
    if (selection != null && state.inBody && _session.document.tableOfContentsAt(selection.caret.paragraph) != null) {
      for (final (String label, bool numbersOnly) in <(String, bool)>[
        (woTr('Update table of contents'), false),
        (woTr('Update page numbers'), true),
      ]) {
        final int item = id++;
        menu.appendItem(item, label);
        menu.bindMenuEvent((_) => updateTableOfContents(numbersOnly: numbersOnly), item);
      }
      menu.appendSeparator();
    }
    add('edit.select_all');
    _document.popupMenu(menu, pos: position);
  }

  // Undo, Redo, the modified state and the title follow the history.
  void _onHistoryChanged() {
    _session.backup.changed();
    if (!isBeingDeleted()) _showTitle();
    commands.notifyStateChanged();
  }

  @override
  bool get canUndo => _session.history.canUndo;

  @override
  bool get canRedo => _session.history.canRedo;

  @override
  void undo() {
    final WoTextSelection? selection = _session.history.undo();
    if (selection != null) _showChange(selection);
    _readChanges(); // (at once: accepted changes may be back)
  }

  @override
  void redo() {
    final WoTextSelection? selection = _session.history.redo();
    if (selection != null) _showChange(selection);
    _readChanges(); // (at once: accepted changes may be back)
  }

  @override
  void deleteBackward() => _edit(woDeleteBackward);

  @override
  void deleteForward() => _edit(woDeleteForward);

  @override
  void newParagraph() => _edit(woNewParagraph);

  @override
  void deleteWordBackward() => _edit(woDeleteWordBackward);

  @override
  void deleteWordForward() => _edit((WoHistory history, WoViewSelection selection) =>
      // macOS: to the end of the word, as Option+Right moves
      woDeleteWordForward(history, selection, toWordEnd: wxTheApp.usesCommandKey()));

  @override
  void insertText(String text) => _edit((WoHistory history, WoViewSelection selection) =>
      woInsertText(history, selection, text, format: _typingFormat));

  @override
  bool get hasSelection {
    final WoViewSelection? selection = _document.selection;
    return selection != null && selection.anchor != selection.caret;
  }

  @override
  void cut() {
    if (!_copySelection()) return;
    _edit(woDeleteBackward);
  }

  @override
  void copy() => _copySelection();

  // Puts the selected text on the clipboard, formatted (for wxoffice) and
  // as plain text; false if there was none.
  bool _copySelection() {
    if (!hasSelection) return false;
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return false;
    final WxDataObject? data = _selectedData();
    final bool ok = data != null && clipboard.setData(data);
    clipboard.close();
    return ok;
  }

  // The pastes not finished yet, of all windows: one after the other, since
  // the clipboard is open from open() until the asynchronous read is done,
  // and wxWidgets (wxDart Native) asserts when it is opened again before
  // it was closed (a quick second Ctrl+V). Null if none is running: the
  // clipboard is then read at once, still in the key event of Ctrl+V.
  // Only there do browsers give all formats without asking the user.
  static Future<void>? _pasting;

  @override
  void paste() => _queuePaste(WoTextFormats.all);

  @override
  void pasteText() => _queuePaste(WoTextFormats.plain);

  void _queuePaste(WoTextFormats formats) {
    final Future<void>? before = _pasting;
    final Future<void> next = before == null ? _paste(formats) : before.then((_) => _paste(formats));
    final Future<void> settled = next.catchError((Object _) {});
    _pasting = settled;
    unawaited(settled.whenComplete(() {
      if (identical(_pasting, settled)) _pasting = null;
    }));
    unawaited(next);
  }

  Future<void> _paste(WoTextFormats formats) async {
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return;
    final WoTextReceiver? received;
    try {
      received = await WoTextReceiver.from(clipboard, formats);
    } finally {
      clipboard.close();
    }
    if (isBeingDeleted()) return;
    final WoFragment? fragment = received?.fragment;
    final String text = fragment == null ? received?.text ?? '' : '';
    if (fragment == null && text.isEmpty) {
      showMessage(formats == WoTextFormats.plain
          ? woTr('The clipboard has no text.')
          : woTr('The clipboard has no text and no picture.'));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) => fragment != null
        ? woPasteFragment(history, selection, fragment)
        : woPasteText(history, selection, text));
  }

  static const List<String> _imageExtensions = <String>['png', 'jpg', 'jpeg', 'gif', 'bmp', 'svg'];

  static const String _imageWildcard =
      'Pictures (*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.svg)|*.png;*.jpg;*.jpeg;*.gif;*.bmp;*.svg';

  @override
  void insertPictureFromFile() {
    final WxFileDialog dialog = WxFileDialog(this, woTr('Insert picture'),
        defaultWildCard: _imageWildcard, style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file != null) unawaited(_insertPicture(file));
    });
  }

  // The pictures that are open in the paint or drawing program.
  final List<WoPictureEditing> _editedPictures = <WoPictureEditing>[];

  @override
  bool get canDraw => woEditDrawing != null;

  @override
  void insertDrawing() => _openPicture((void Function(void Function()) change, void Function(WoPictureEditing) onClosed) =>
      WoPictureEditing.newDrawing(_session,
          insert: _insertDrawing, change: change, onClosed: onClosed));

  // Puts a new drawing where the caret is now; the text selected stays, it may be another than
  // when the drawing was begun.
  WoPictureReference _insertDrawing(WoImageData image) {
    final WoViewSelection? selection = _document.selection;
    if (selection == null) throw FormatException(woTr('This cannot be edited yet.'));
    final WoTextSelection after = woPasteFragment(
        history, (map: selection.map, anchor: selection.caret, caret: selection.caret), WoFragment.picture(image),
        label: woTrMark('Insert drawing'));
    return WoPictureReference(_session.document, after.caret.paragraph, after.caret.offset - 1);
  }

  @override
  bool get isPictureSelected => woEditImage != null && _document.selectedPicture != null;

  @override
  void editPicture() {
    final WoTextPosition? at = _document.selectedPicture;
    if (at == null) return;
    for (final WoPictureEditing editing in _editedPictures) {
      final WoTextPoint? place = editing.reference?.find();
      if (place != null && place.paragraph == at.paragraph && place.offset == at.offset) {
        editing.show();
        return;
      }
    }
    final WoDocument document = _session.document;
    final WoPicture picture = document.pictureAt(at.paragraph, at.offset)!;
    final WoPictureReference reference = WoPictureReference(document, at.paragraph, at.offset);
    final Uint8List? svg = canDraw && picture.svgPart != null ? document.package.bytesOf(picture.svgPart!) : null;
    if (svg != null) {
      _openPicture((void Function(void Function()) change, void Function(WoPictureEditing) onClosed) =>
          WoPictureEditing.drawing(_session, reference, svg, change: change, onClosed: onClosed));
      return;
    }
    final Uint8List? bytes = document.package.bytesOf(picture.part);
    final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
    if (image == null) {
      _refuse(woTr('Only PNG, JPEG, GIF and BMP images can be edited.'));
      return;
    }
    _openPicture((void Function(void Function()) change, void Function(WoPictureEditing) onClosed) =>
        WoPictureEditing(_session, reference, image, change: change, onClosed: onClosed));
  }

  // Opens what [make] makes in its program.
  void _openPicture(
      WoPictureEditing Function(void Function(void Function() change) change, void Function(WoPictureEditing) onClosed)
          make) {
    final WoDocumentSession session = _session;
    final WoPictureEditing editing = make((void Function() change) {
      if (isBeingDeleted() || !identical(session, _session)) throw const WoImageGoneException();
      edit(change);
    }, (WoPictureEditing editing) {
      _editedPictures.remove(editing);
      if (isBeingDeleted()) return;
      raise();
      _document.setFocus();
    });
    _editedPictures.add(editing);
    editing.open().then((_) {}, onError: (Object error) {
      _editedPictures.remove(editing);
      if (!isBeingDeleted()) _showError(woTr('The picture could not be opened.'), error);
    });
  }

  @override
  bool get canPlacePicture {
    final WoTextPosition? at = _document.selectedPicture;
    return at != null && _session.document.canPlacePicture(at.paragraph, at.offset);
  }

  // The place of the selected picture; null if it is in the line or there is
  // none.
  WoFloating? get _pictureFloating {
    final WoTextPosition? at = _document.selectedPicture;
    return at == null ? null : _session.document.objectAt(at.paragraph, at.offset)?.floating;
  }

  @override
  void wrapPicture(String mode) {
    if (!canPlacePicture) return;
    final WoFloating? now = _pictureFloating;
    if (mode == 'inline') {
      if (now != null) _placePicture(null);
      return;
    }
    final WoWrap wrap = switch (mode) {
      'square' => WoWrap.square,
      'top_bottom' => WoWrap.topAndBottom,
      _ => WoWrap.none,
    };
    if (now != null) {
      _placePicture(now.copyWith(wrap: wrap, behindText: mode == 'behind'));
      return;
    }
    // it stays where it is in the line
    _placePicture(
        WoFloating(
            wrap: wrap,
            behindText: mode == 'behind',
            distances: (left: 180, top: 0, right: 180, bottom: 0)), // as Word: an eighth of an inch
        at: _document.shownPicture);
  }

  @override
  void attachPicture({required bool toPage}) {
    final WoFloating? now = _pictureFloating;
    final ({int page, int x, int y, int width, int height})? shown = _document.shownPicture;
    if (!canPlacePicture || now == null || shown == null || toPage != now.movesWithText) return;
    _placePicture(
        now.copyWith(
            horizontalFrom: toPage ? 'page' : 'column',
            x: shown.x,
            verticalFrom: toPage ? 'page' : 'paragraph',
            y: toPage ? shown.y : 0),
        at: shown);
  }

  @override
  void movePicture(int x, int y, {int? page}) {
    final WoFloating? now = _pictureFloating;
    final ({int page, int x, int y, int width, int height})? shown = _document.shownPicture;
    if (!canPlacePicture || now == null || shown == null) return;
    final int index = page ?? shown.page;
    if (index < 0 || index >= _document.pages.length) {
      _refuse(woTr('There is no such page.'));
      return;
    }
    // it stays on the page
    final WoPage target = _document.pages[index];
    int within(int value, int most) => max(0, min(value, most));
    _placePicture(now, at: (
      page: index,
      x: within(x, target.width - shown.width),
      y: within(y, target.height - shown.height),
      width: shown.width,
      height: shown.height,
    ));
  }

  @override
  void alignPicture(String to) {
    final WoFloating? now = _pictureFloating;
    if (!canPlacePicture || now == null) return;
    // (aligned from top to bottom it does not move with the text any more)
    _placePicture(switch (to) {
      'left' || 'center' || 'right' => now.copyWith(horizontalFrom: 'margin', horizontalAlign: to),
      _ => now.copyWith(verticalFrom: 'margin', verticalAlign: to == 'middle' ? 'center' : to),
    });
  }

  @override
  void setPictureDistance({int? left, int? top, int? right, int? bottom, WoWrapSide? side}) {
    final WoFloating? now = _pictureFloating;
    if (!canPlacePicture || now == null) return;
    final WoFloating changed = now.copyWith(wrapSide: side, distances: (
      left: left ?? now.distances.left,
      top: top ?? now.distances.top,
      right: right ?? now.distances.right,
      bottom: bottom ?? now.distances.bottom,
    ));
    if (changed != now) _placePicture(changed);
  }

  @override
  void showPictureDistance() {
    _refuseDialog();
    final WoFloating? now = _pictureFloating;
    if (!canPlacePicture || now == null) return;
    woShowPictureDistanceDialog(this, now, (({int left, int top, int right, int bottom}) d, WoWrapSide side) {
      setPictureDistance(left: d.left, top: d.top, right: d.right, bottom: d.bottom, side: side);
      _document.setFocus();
    });
  }

  @override
  void resizePicture(int width, int height, {int? x, int? y}) {
    final ({int page, int x, int y, int width, int height})? shown = _document.shownPicture;
    if (!canPlacePicture || shown == null) return;
    final WoFloating? now = _pictureFloating;
    if (width == shown.width && height == shown.height && x == null && y == null) return;
    final bool moves = now != null && (x != null || y != null);
    _placePicture(now,
        size: (width: width, height: height),
        at: moves ? (page: shown.page, x: x ?? shown.x, y: y ?? shown.y, width: width, height: height) : null);
  }

  @override
  void orderPicture({required bool forward, required bool all}) {
    final WoTextSelection? selection = _document.place;
    final WoTextPosition? selected = _document.selectedPicture;
    final ({int page, int x, int y, int width, int height})? shown = _document.shownPicture;
    if (!canPlacePicture || selection == null || selected == null || shown == null) return;
    // the objects of the page in the order in which they are drawn
    final List<WoPlacedFloat> order = _document.floatsBeside(selected, shown.page);
    bool isSelected(WoPlacedFloat f) => f.paragraph == selected.paragraph && f.box.start == selected.offset;
    final int from = order.indexWhere(isSelected);
    if (from < 0) return;
    final WoPlacedFloat picture = order[from];
    // (as Word: a step passes the next object, also one that does not overlap)
    final int last = forward ? order.length - 1 : 0;
    final int to = all || from == last ? last : from + (forward ? 1 : -1);
    if (to == from) {
      _refuse(forward ? woTr('There is nothing in front of the picture.') : woTr('There is nothing behind the picture.'));
      return;
    }
    // the same numbers in the new order, each larger than the one before
    final List<int> numbers = <int>[for (final WoPlacedFloat f in order) max(0, f.floating.zOrder)];
    for (int i = 1; i < numbers.length; i++) {
      if (numbers[i] <= numbers[i - 1]) numbers[i] = numbers[i - 1] + 1;
    }
    order
      ..removeAt(from)
      ..insert(to, picture);
    final List<WoTextPoint> places = <WoTextPoint>[
      for (final WoPlacedFloat f in order) (paragraph: f.paragraph, offset: f.box.start),
    ];
    _session.history.transact(forward ? woTrMark('Bring forward') : woTrMark('Send backward'), () {
      // the selected one last: after Redo the caret is there
      for (final int i in <int>[for (int i = 0; i < order.length; i++) if (i != to) i, to]) {
        if (order[i].floating.zOrder == numbers[i]) continue;
        final WoParagraph before = places[i].paragraph;
        final WoParagraph after =
            _session.history.apply(WoOrderObject(before, places[i].offset, numbers[i])).caret.paragraph;
        for (int k = 0; k < places.length; k++) {
          if (places[k].paragraph == before) places[k] = (paragraph: after, offset: places[k].offset);
        }
      }
    }, selection: selection);
    final WoTextPoint at = places[to];
    _showChange((anchor: at, caret: (paragraph: at.paragraph, offset: at.offset + 1)), scroll: false);
  }

  int _picturePlacings = 0;

  // Gives the selected picture the place [floating], as one step of the
  // history. With [at] it goes there: what the lengths of [floating] count
  // from is where the layout says, so the difference is taken from the
  // picture as it is then shown. With [size] it gets that size first.
  void _placePicture(WoFloating? floating,
      {({int page, int x, int y, int width, int height})? at, ({int width, int height})? size}) {
    final WoTextSelection? selection = _document.place;
    final WoTextPosition? selected = _document.selectedPicture;
    if (selection == null || selected == null) return;
    WoTextPoint picture = (paragraph: selected.paragraph, offset: selected.offset);
    final String key = 'picture.place ${_picturePlacings++}';
    final String label = size != null
        ? woTrMark('Resize picture')
        : floating == null || _pictureFloating == null || at == null
            ? woTrMark('Wrap text')
            : woTrMark('Move picture');
    bool place(WoFloating? floating, {WoTextPoint? to, WoTextSelection? before}) {
      try {
        final WoTextPoint after = _session.history.transact(label, () {
          if (size != null && before != null) {
            final WoTextPoint resized = _session.history
                .apply(WoResizePicture(picture.paragraph, picture.offset, size.width, size.height))
                .caret;
            if (at == null) return resized;
            if (to?.paragraph == picture.paragraph) to = (paragraph: resized.paragraph, offset: to!.offset);
            picture = (paragraph: resized.paragraph, offset: resized.offset - 1);
          }
          return _session.history.apply(WoPlacePicture(picture.paragraph, picture.offset, floating, to: to)).caret;
        }, selection: before, mergeKey: key);
        picture = (paragraph: after.paragraph, offset: after.offset - 1);
        _showChange((anchor: picture, caret: after), scroll: false);
        return true;
      } on WoDocxException {
        _refuse(woTr('This cannot be edited yet.'));
        return false;
      }
    }

    WoTextPoint? to;
    if (at != null && floating != null) {
      final bool otherPage = at.page != _document.shownPicture?.page;
      if (otherPage || floating.movesWithText) {
        to = _document.anchorFor(selected, at.page, at.x + at.width ~/ 2, at.y);
        if (to == null && otherPage) {
          _refuse(woTr('The picture cannot be moved there.'));
          return;
        }
      }
    }
    if (!place(floating, to: to, before: selection) || at == null || floating == null) return;
    WoFloating now = floating;
    WoFloating? before;
    ({int page, int x, int y, int width, int height})? last;
    // Whether the layout keeps it on the page there.
    bool keptX = false;
    bool keptY = false;
    for (int i = 0; i < 5; i++) {
      final ({int page, int x, int y, int width, int height})? shown = _document.shownPicture;
      if (shown == null || shown.page != at.page || shown.x == at.x && shown.y == at.y) return;
      // no further than where it stopped
      final bool stoppedX = !keptX && last != null && shown.x != at.x && shown.x == last.x;
      final bool stoppedY = !keptY && last != null && shown.y != at.y && shown.y == last.y;
      keptX = keptX || stoppedX;
      keptY = keptY || stoppedY;
      final WoFloating next = now.copyWith(
          x: stoppedX ? before!.x : (keptX || shown.x == at.x ? null : (now.horizontalAlign == null ? now.x : 0) + at.x - shown.x),
          y: stoppedY ? before!.y : (keptY || shown.y == at.y ? null : (now.verticalAlign == null ? now.y : 0) + at.y - shown.y));
      if (next == now) return;
      before = now;
      now = next;
      last = shown;
      if (!place(now)) return;
    }
  }

  static Future<WoImageData> _readPicture(WxFileStoreFile file) async =>
      await woReadPicture(await file.read()) ??
      (throw const FormatException('not a PNG, JPEG, GIF, BMP or SVG image'));

  Future<void> _insertPicture(WxFileStoreFile file) async {
    final WoDocumentSession session = _session;
    final WoImageData image;
    try {
      image = await _readPicture(file);
    } on Object catch (e) {
      if (!isBeingDeleted()) _showError(woTr('{name} could not be opened.', args: <String, String>{'name': file.name}), e);
      return;
    }
    if (isBeingDeleted() || !identical(session, _session)) return;
    final WoFragment picture = WoFragment.picture(image);
    _edit((WoHistory history, WoViewSelection selection) =>
        woPasteFragment(history, selection, picture, label: woTrMark('Insert picture')));
    _document.setFocus();
  }

  @override
  void setPageSetup(WoPageSetup setup) {
    _edit((WoHistory history, WoViewSelection selection) {
      try {
        return woSetPageSetup(history, selection, setup);
      } on WoDocxException {
        _refuse(woTr('The margins leave too little room for the text.'));
        return null;
      }
    });
  }

  @override
  void setColumns(int count) {
    _edit((WoHistory history, WoViewSelection selection) => woSetColumns(history, selection, count));
  }

  @override
  void insertBreak(WoBreakKind kind, {bool blankPage = false}) {
    _edit((WoHistory history, WoViewSelection selection) {
      try {
        return woInsertBreak(history, selection, kind, blankPage: blankPage);
      } on WoDocxException {
        _refuse(woTr('Breaks cannot be inserted here.'));
        return null;
      }
    });
  }

  // ---- Header and footer ----

  // The header or footer of the page of the caret.
  WoHeaderPlace _headerPlace({required bool footer, bool? titlePage, bool? evenPages}) => woHeaderPlaceOf(
      _session.document, _document.pages, _document.headerPage,
      footer: footer, titlePage: titlePage, evenPages: evenPages);

  // Whether the header or footer that is edited is a footer.
  bool get _inFooter => _document.story?.footer ?? false;

  // An edit after which the header or footer of the page of the caret is
  // edited.
  void _editHeader(WoTextSelection? Function(WoHistory history, WoTextSelection selection) edit) {
    final int page = _document.headerPage;
    _edit((WoHistory history, WoViewSelection selection) => edit(history, woSelectionOf(selection)), page: page);
  }

  @override
  void editHeaderFooter({required bool footer}) {
    if (_document.pages.isEmpty) return;
    final int page = _document.headerPage;
    final WoPage shown = _document.pages[page];
    if ((footer ? shown.footer : shown.header) != null) {
      _document.editHeaderFooter(page, footer: footer);
    } else {
      _editHeader((WoHistory history, WoTextSelection selection) =>
          woEditHeaderFooter(history, _headerPlace(footer: footer), selection.caret));
    }
    _document.setFocus();
  }

  @override
  void closeHeaderFooter() {
    _document.editBody();
    _document.setFocus();
  }

  @override
  void removeHeaderFooter({required bool footer}) => _editHeader((WoHistory history, WoTextSelection selection) =>
      woRemoveHeaderFooter(history, _headerPlace(footer: footer), selection));

  @override
  void insertPageNumber({required bool footer, required String alignment}) {
    if (_document.pages.isEmpty) return;
    _editHeader((WoHistory history, WoTextSelection selection) =>
        woInsertPageNumber(history, _headerPlace(footer: footer), alignment, selection));
    _document.setFocus();
  }

  @override
  void insertPageField(String instruction) {
    _edit((WoHistory history, WoViewSelection selection) => woInsertField(history, selection, instruction));
    _document.setFocus();
  }

  @override
  void setTitlePage(bool value) => _editHeader((WoHistory history, WoTextSelection selection) =>
      woSetTitlePage(history, _headerPlace(footer: _inFooter, titlePage: value), selection, value: value));

  @override
  void setEvenPages(bool value) => _editHeader((WoHistory history, WoTextSelection selection) =>
      woSetEvenPages(history, _headerPlace(footer: _inFooter, evenPages: value), selection, value: value));

  @override
  void setLinkedToPrevious(bool value) => _editHeader((WoHistory history, WoTextSelection selection) =>
      woLinkToPrevious(history, _headerPlace(footer: _inFooter), selection, value: value));

  // What the ribbon shows of the header or footer that is edited.
  void _updateHeaderState(WoViewSelection selection) {
    final ({int page, bool footer, String part})? story = _document.story;
    state.inHeaderFooter = story != null;
    state.inNote = _document.isInNote;
    state.inTextBox = _document.isInTextBox;
    if (story == null) return;
    final WoHeaderPlace place = _headerPlace(footer: story.footer);
    final WoSectionProperties section = woPageSetupOf(_session.document, selection);
    state.titlePage = section.titlePage;
    state.evenPages = _session.document.formats.evenAndOddHeaders;
    state.hasPreviousSection = place.section > 0;
    state.linkedToPrevious = woIsLinkedToPrevious(_session.document, place);
    state.headerDistance = section.headerDistance ?? 720;
    state.footerDistance = section.footerDistance ?? 720;
  }

  @override
  void customMargins() {
    _refuseDialog();
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    woShowMarginsDialog(this, woPageSetupOf(_session.document, selection), setPageSetup);
  }

  @override
  void insertTable({required int rows, required int columns}) {
    if (rows < 1 || rows > WoInsertTable.maxRows || columns < 1 || columns > WoInsertTable.maxColumns) {
      _refuse(woTr('A table has 1 to {rows} rows and 1 to {columns} columns.',
          args: <String, String>{'rows': '${WoInsertTable.maxRows}', 'columns': '${WoInsertTable.maxColumns}'}));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) =>
        woInsertTable(history, selection, rows: rows, columns: columns));
  }

  @override
  void insertTableOfSize() => woShowTableSizeDialog(this, woTr('Insert table'),
      rows: 3,
      columns: 3,
      maxRows: WoInsertTable.maxRows,
      maxColumns: WoInsertTable.maxColumns,
      onDone: ({required int rows, required int columns}) => insertTable(rows: rows, columns: columns));

  @override
  void insertTableOfContents({int levels = 3, bool title = true, bool pageNumbers = true, bool links = true}) {
    _edit((WoHistory history, WoViewSelection selection) => woInsertToc(history, woSelectionOf(selection),
        levels: levels,
        title: title,
        pageNumbers: pageNumbers,
        links: links,
        layout: _document.layoutJob,
        hyphenation: _document.hyphenation));
    _document.setFocus();
  }

  // ---- Comments ----

  void _onCommentsShown() {
    // (room for one of the two)
    if (_comments?.isShown() ?? false) _showAgentPanel(false);
    _showCommentState();
    _onViewResized();
    commands.notifyStateChanged();
  }

  void _onCommentState() {
    _showCommentState();
    commands.notifyStateChanged();
  }

  void _showCommentState() {
    state.rightPanel = _comments?.isShown() ?? false;
    state.hasComments = _comments?.hasComments ?? false;
    state.commentSelected = _comments?.hasSelected ?? false;
    state.commentResolved = _comments?.isResolved ?? false;
  }

  @override
  void addComment() => _comments?.startComment();

  @override
  void nextComment({bool back = false}) => _comments?.next(back: back);

  @override
  void resolveComment() => _comments?.toggleResolved();

  @override
  void deleteComment() => _comments?.deleteSelected();

  @override
  void toggleComments() => state.rightPanel ? _comments?.closePanel() : _comments?.openPanel();

  // ---- Tracked changes ----

  // The changes of the document as last read: a moment after an edit they are
  // read again. (Commands read them themselves.)
  List<WoTrackedChange> _changes = const <WoTrackedChange>[];
  // the change that was gone to, and the selection it was given
  (WoTrackedChange, WoTextSelection)? _changeGoneTo;

  void _readChanges() {
    _changes = _session.document.trackedChanges;
    // (those in comments and text boxes can only be accepted with all others)
    final bool any = _changes.isNotEmpty || _session.document.hasTrackedChanges;
    final bool here = state.changeSelected;
    final bool same = any == state.hasChanges;
    state.hasChanges = any;
    _showChangeState();
    if (!same || here != state.changeSelected) commands.notifyStateChanged();
  }

  // The change that was gone to, while its text is still selected: there may be
  // several at the same place.
  WoTrackedChange? get _currentChange {
    final (WoTrackedChange, WoTextSelection)? last = _changeGoneTo;
    return last != null && _document.place == last.$2 && _changes.contains(last.$1) ? last.$1 : null;
  }

  // The changes at the caret or in the selected text.
  List<WoTrackedChange> _changesHere() {
    if (_changes.isEmpty) return _changes;
    final WoTrackedChange? current = _currentChange;
    if (current != null) return <WoTrackedChange>[current];
    final WoViewSelection? selection = _document.selection;
    return selection == null ? const <WoTrackedChange>[] : woChangesAt(_changes, selection);
  }

  void _showChangeState() {
    final List<WoTrackedChange> here = _changesHere();
    state.changeSelected = here.isNotEmpty;
    _statusBar.showPlace(here.length == 1 ? woDescribeChange(here.single) : '');
  }

  void _goToChange(WoTrackedChange change) {
    final WoTextSelection selection = (anchor: change.start, caret: change.end);
    _changeGoneTo = (change, selection);
    final WoTextSelection? now = _document.place;
    final WoDocument document = _session.document;
    if (now != null && document.partOf(now.caret.paragraph) == document.partOf(change.end.paragraph)) {
      _document.select(selection);
    } else {
      _document.showChange(selection); // into a header, footer or note, or out of it
    }
    _showChangeState();
    commands.notifyStateChanged();
  }

  @override
  bool get isTracking => _session.document.isTracking;

  @override
  void setTracking(bool value) {
    if (value) _showChanges();
    _edit((WoHistory history, WoViewSelection selection) => woSetTracking(history, selection, value: value));
  }

  void _showChanges() {
    if (state.trackedChanges) return;
    state.trackedChanges = true;
    applyView();
  }

  @override
  void nextChange({bool back = false}) {
    _showChanges();
    _readChanges();
    final WoViewSelection? selection = _document.selection;
    final WoTrackedChange? next =
        selection == null ? null : woNextChange(_changes, selection, current: _currentChange, back: back);
    if (next == null) return _refuse(woTr('There is no tracked change in the text.'));
    showMessage('');
    _goToChange(next);
  }

  @override
  void resolveChanges({required bool accept, bool all = false}) {
    _readChanges();
    final List<WoTrackedChange> here = all ? const <WoTrackedChange>[] : _changesHere();
    if (all ? !state.hasChanges : here.isEmpty) return _refuse(woTr('There is no tracked change here.'));
    _edit((WoHistory history, WoViewSelection selection) =>
        woResolveChanges(history, selection, here, accept: accept, all: all));
    _readChanges();
    // on to the next one
    final WoViewSelection? selection = _document.selection;
    if (here.length != 1 || selection == null) return;
    final WoTrackedChange? next = woNextChange(_changes, selection, here: true);
    if (next != null) _goToChange(next);
  }

  @override
  void insertNote(WoNoteKind kind) {
    _edit((WoHistory history, WoViewSelection selection) => woInsertNote(history, selection, kind));
    _document.setFocus();
  }

  @override
  void insertCaption({required String label, String text = '', bool? above}) {
    _edit((WoHistory history, WoViewSelection selection) =>
        woInsertCaption(history, selection, label: label, text: text, above: above));
    _document.setFocus();
  }

  // The labels last chosen for figures and for tables.
  String? _figureLabel;
  String? _tableLabel;

  @override
  void showCaptionDialog() {
    _refuseDialog();
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    final ({WoTextPoint at, bool isTable, bool isFloating}) place = woCaptionPlace(_session.document, selection);
    final String first = place.isTable ? _tableLabel ?? woTr('Table') : _figureLabel ?? woTr('Figure');
    woShowCaptionDialog(this,
        label: first,
        labels: <String>{
          first,
          for (final WoCaption c in _session.document.captions)
            if (c.label.isNotEmpty) c.label,
          woTr('Figure'),
          woTr('Table'),
          woTr('Equation'),
        }.toList(),
        above: place.isFloating ? null : place.isTable, onDone: ({required String label, required String text, bool? above}) {
      if (place.isTable) {
        _tableLabel = label;
      } else {
        _figureLabel = label;
      }
      insertCaption(label: label, text: text, above: above);
    });
  }

  @override
  void updateCaptions() {
    if (_session.document.captions.isEmpty) {
      _refuse(woTr('The document has no captions.'));
    } else {
      _edit(woUpdateCaptions);
    }
    _document.setFocus();
  }

  @override
  void goToNotes() {
    if (!_document.goToNotes()) _refuse(woTr('The document has no footnotes or endnotes.'));
    _document.setFocus();
  }

  @override
  void editLink() {
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    final WoDocument document = _session.document;
    final WoLinkPlace place = woLinkPlaceOf(document, selection);
    final String? anchor = place.link?.url == null ? place.link?.anchor : null;
    String url = place.link?.url ?? '';
    // an address in the text is the first proposal
    if (url.isEmpty && (place.text ?? '').contains(RegExp(r'\w[.@:]\w'))) url = woUrlOf(place.text!) ?? '';
    woShowLinkDialog(this,
        text: place.text,
        url: url,
        heading: anchor == null ? null : document.paragraphOfBookmark(anchor),
        headings: document.headings,
        onDone: ({String? text, String? url, WoParagraph? heading}) => _edit((WoHistory history, WoViewSelection selection) =>
            woSetLink(history, selection, url: url, heading: heading, text: text)),
        onClosed: _document.setFocus);
  }

  @override
  void setLink(String url) {
    final String? address = woUrlOf(url);
    if (address == null) {
      _refuse(woTr('This is not an address that a link can go to.'));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) => woSetLink(history, selection, url: address));
  }

  @override
  void openLink() {
    final WoViewSelection? selection = _document.selection;
    final WoLink? link = selection == null ? null : woLinkPlaceOf(_session.document, selection).link;
    if (link == null) return;
    final String? url = link.url;
    if (url == null) {
      if (!_document.followLink(WoTextPosition(link.paragraph, link.start))) {
        _refuse(woTr('The place the link goes to does not exist.'));
      }
    } else if (woIsSafeUrl(url)) {
      wxLaunchDefaultBrowser(url);
    } else {
      _refuse(woTr('This link is not opened: {url}', args: <String, String>{'url': url}));
    }
  }

  @override
  void removeLink() {
    _edit(woRemoveLink);
    _document.setFocus();
  }

  @override
  void insertCustomTableOfContents() {
    _refuseDialog();
    woShowTocDialog(this, onDone: insertTableOfContents);
  }

  @override
  void updateTableOfContents({bool numbersOnly = false}) {
    if (_session.document.tablesOfContents.isEmpty) {
      _refuse(woTr('The document has no table of contents.'));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) => woUpdateToc(history, woSelectionOf(selection),
        numbersOnly: numbersOnly, layout: _document.layoutJob, hyphenation: _document.hyphenation));
    _document.setFocus();
  }

  @override
  void removeTableOfContents() {
    if (_session.document.tablesOfContents.isEmpty) {
      _refuse(woTr('The document has no table of contents.'));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) => woRemoveToc(history, woSelectionOf(selection)));
    _document.setFocus();
  }

  @override
  void setTocLevel(int level) {
    _edit((WoHistory history, WoViewSelection selection) => woSetTocLevel(history, selection, level));
    _document.setFocus();
  }

  @override
  void editTable(WoTableAction action) =>
      _editTable((WoHistory history, WoViewSelection selection) => woEditTable(history, selection, action));

  @override
  void splitCell({required int rows, required int columns}) => _editTable((WoHistory history, WoViewSelection selection) =>
      woSplitCell(history, selection, rows: rows, columns: columns));

  @override
  void splitCellInto() => woShowTableSizeDialog(this, woTr('Split cell'),
      rows: 1,
      columns: 2,
      maxRows: WoSplitCell.maxRows,
      maxColumns: WoInsertTable.maxColumns,
      onDone: ({required int rows, required int columns}) => splitCell(rows: rows, columns: columns));

  @override
  void formatCells(WoCellSettings settings) =>
      _editTable((WoHistory history, WoViewSelection selection) => woFormatCells(history, selection, settings));

  @override
  void formatTable({String? style, WoTableLook? look, bool? repeatHeader}) =>
      _editTable((WoHistory history, WoViewSelection selection) =>
          woFormatTable(history, selection, style: style, look: look, repeatHeader: repeatHeader));

  @override
  void setColumnWidths() {
    final ({WoTextPoint at, List<int> widths})? dragged = _document.columnWidths;
    if (dragged == null) return;
    _editTable((WoHistory history, WoViewSelection selection) =>
        woSetColumnWidths(history, selection, dragged.at, dragged.widths));
  }

  @override
  void nextCell({bool back = false}) {
    final WoViewSelection? selection = _document.selection;
    if (selection == null || woCellsOf(_session.document, selection) == null) return;
    final WoTextSelection? next = woNextCell(_session.document, selection, back: back);
    if (next != null) {
      _document.select(next);
    } else if (!back) {
      editTable(WoTableAction.insertRowsBelow);
    }
  }

  @override
  void selectInTable(WoTablePart part) {
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    final WoTextSelection? cells = woSelectInTable(_session.document, selection, part);
    if (cells != null) _document.select(cells);
  }

  // As [_edit], with a message for what a table does not allow.
  void _editTable(WoTextSelection? Function(WoHistory history, WoViewSelection selection) edit) =>
      _edit((WoHistory history, WoViewSelection selection) {
        try {
          return edit(history, selection);
        } on WoDocxException {
          _refuse(woTr('The table cannot be changed like this.'));
          return null;
        }
      });

  @override
  void formatCharacters(WoCharacterFormat format) {
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    if (selection.anchor == selection.caret) {
      // nothing selected: for the text typed next, as in Word
      _typingFormat = (_typingFormat ?? const WoCharacterFormat()).merge(format);
      _updateFormatState();
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) => woFormatText(history, selection, format));
  }

  // The selected text for the clipboard or drag and drop, null without one.
  WxDataObject? _selectedData() {
    final WoViewSelection? selection = _document.selection;
    if (selection == null || selection.anchor == selection.caret) return null;
    return woTextData(woSelectedText(selection), woSelectedFragment(_session.document, selection),
        bitmap: _document.selectedBitmap);
  }

  @override
  void dropData() {
    final WoTextPosition? to = _document.dropTarget;
    if (to == null) return;
    final List<WxFileStoreFile> files = _document.dropped.files;
    if (files.isNotEmpty) {
      // after the drop: in wxDart Native the other program waits for its end,
      // and a dialog must not open during it
      Timer.run(() => _takeDroppedFiles(to, files));
      return;
    }
    unawaited(_insertDropped(to, _document.dropped));
    // In wxDart Native, code after an await runs only after the next event of
    // Dart. None may come: the mouse is in the hands of the other program.
    Timer.run(() {});
  }

  // The image files are inserted at [to], the documents are opened (as with
  // Open: here if the document is new and empty).
  Future<void> _takeDroppedFiles(WoTextPosition to, List<WxFileStoreFile> files) async {
    final List<WxFileStoreFile> pictures = <WxFileStoreFile>[];
    final List<WxFileStoreFile> documents = <WxFileStoreFile>[];
    WxFileStoreFile? unknown;
    for (final WxFileStoreFile file in files) {
      final String name = file.name.toLowerCase();
      if (name.endsWith('.docx')) {
        documents.add(file);
      } else if (_imageExtensions.any((String extension) => name.endsWith('.$extension'))) {
        pictures.add(file);
      } else {
        unknown ??= file;
      }
    }
    if (pictures.isNotEmpty) await _dropPictures(to, pictures);
    if (isBeingDeleted()) return;
    if (documents.isNotEmpty) await _openDropped(documents);
    if (isBeingDeleted() || unknown == null) return;
    _refuse(woTr('{name} is neither a picture nor a Word document.', args: <String, String>{'name': unknown.name}));
  }

  Future<void> _dropPictures(WoTextPosition to, List<WxFileStoreFile> files) async {
    final WoDocumentSession session = _session;
    final List<WoImageData> images = <WoImageData>[];
    (WxFileStoreFile, Object)? failed;
    for (final WxFileStoreFile file in files) {
      try {
        images.add(await _readPicture(file));
      } on Object catch (e) {
        failed ??= (file, e);
      }
    }
    if (isBeingDeleted()) return;
    if (images.isNotEmpty && identical(session, _session)) {
      _edit((WoHistory history, WoViewSelection selection) => woDropPictures(history, selection, to, images));
      raise();
      _document.setFocus();
    }
    if (failed != null) {
      _showError(woTr('{name} could not be opened.', args: <String, String>{'name': failed.$1.name}), failed.$2);
    }
  }

  // Where only one document can be shown at a time, the first one is opened.
  Future<void> _openDropped(List<WxFileStoreFile> files) async {
    if (woWindowModel == WoWindowModel.windows) {
      for (final WxFileStoreFile file in files) {
        await _readDocument(file);
        if (isBeingDeleted()) return;
      }
      return;
    }
    final bool inTab = woOffersTabs && !_session.isUntouchedNew && await woOpenFileInNewTab(files.first);
    if (!inTab && !isBeingDeleted()) await _readDocument(files.first);
    if (files.length > 1 && !isBeingDeleted()) {
      showMessage(woTr('Only {name} is opened: one document at a time.',
          args: <String, String>{'name': files.first.name}));
    }
  }

  Future<void> _insertDropped(WoTextPosition to, WoTextReceiver received) async {
    final String text = received.text;
    final WoFragment? fragment = await received.read();
    if (isBeingDeleted()) return;
    if (fragment == null && text.isEmpty) {
      _refuse(woTr('This cannot be inserted here. Try copy and paste.'));
      return;
    }
    _edit((WoHistory history, WoViewSelection selection) =>
        woDropData(history, selection, to, fragment: fragment, text: text));
    raise();
    _document.setFocus();
  }

  @override
  void dropText({required bool copy}) {
    final WoTextPosition? to = _document.dropTarget;
    if (to == null) return;
    _edit((WoHistory history, WoViewSelection selection) => woDropText(history, selection, to, copy: copy));
  }

  @override
  void setParagraphStyle(String name) =>
      _edit((WoHistory history, WoViewSelection selection) => woSetParagraphStyle(history, selection, name));

  @override
  void toggleList(WoListKind kind) =>
      _edit((WoHistory history, WoViewSelection selection) => woToggleList(history, selection, kind));

  @override
  void formatParagraphs(WoParagraphSettings settings) =>
      _edit((WoHistory history, WoViewSelection selection) => woFormatParagraphs(history, selection, settings));

  // Formatting chosen with nothing selected, for the text typed next; it
  // goes when the caret moves.
  WoCharacterFormat? _typingFormat;
  // the selection the formatting in the ribbon belongs to
  (WoTextPosition?, WoTextPosition?) _selectionShown = (null, null);

  void _onSelectionChanged() {
    final WoViewSelection? selection = _document.selection;
    final (WoTextPosition?, WoTextPosition?) now = (selection?.anchor, selection?.caret);
    if (now != _selectionShown) {
      _selectionShown = now;
      _typingFormat = null;
      _find?.selectionChanged();
      _comments?.selectionChanged();
    }
    _updateFormatState();
  }

  // The character formatting of the selection (and of the text typed
  // next) in the ribbon.
  void _updateFormatState() {
    _showCommentState();
    _showChangeState();
    final WoViewSelection? selection = _document.selection;
    if (selection == null) return;
    WoCharacterFormat format = woFormatOf(_session.document, selection);
    final WoCharacterFormat? typing = _typingFormat;
    if (typing != null) format = format.merge(typing);
    state.bold = format.bold ?? false;
    state.italic = format.italic ?? false;
    state.underline = format.underline != null && format.underline != 'none';
    state.strikethrough = format.strike ?? false;
    state.superscript = format.verticalAlign == 'superscript';
    state.subscript = format.verticalAlign == 'subscript';
    // empty where the selection is mixed
    state.fontName = format.font ?? '';
    state.fontSize = (format.fontSize ?? 0) / 2;
    final WoParagraphSettings paragraph = woParagraphFormatOf(_session.document, selection);
    state.alignment = switch (paragraph.alignment) {
      'left' => WoAlignment.left,
      'center' => WoAlignment.center,
      'right' => WoAlignment.right,
      'both' || 'distribute' => WoAlignment.justify,
      _ => null,
    };
    // where the paragraphs differ, the spin buttons show the first one
    final WoParagraphFormat first =
        _session.document.formats.paragraphFormat(selection.anchor.paragraph);
    state.indentLeft = paragraph.indentLeft ?? first.indentLeft;
    state.indentRight = paragraph.indentRight ?? first.indentRight;
    state.spaceBefore = paragraph.spaceBefore ?? first.spaceBefore;
    state.spaceAfter = paragraph.spaceAfter ?? first.spaceAfter;
    state.paragraphFlow = <String>{
      if (paragraph.keepWithNext ?? false) 'keep_with_next',
      if (paragraph.keepLines ?? false) 'keep_lines',
      if (paragraph.pageBreakBefore ?? false) 'page_break_before',
      if (paragraph.widowControl ?? false) 'widow_control',
    };
    final int? line = paragraph.lineSpacing;
    state.lineSpacing = line != null && paragraph.lineRule == 'auto' ? line / 240 : 0;
    final WoListKind? list = woListKindOfSelection(_session.document, selection);
    // the style gallery marks a style of its own (by name, case ignored)
    final String? style = woParagraphStyleOf(_session.document, selection)?.toLowerCase();
    state.style = woGalleryStyles
            .map(((String, String) s) => s.$1)
            .where((String name) => name.toLowerCase() == style)
            .firstOrNull ??
        '';
    state.bullets = list == WoListKind.bullet;
    state.numbering = list == WoListKind.number;
    state.inLink = woLinkPlaceOf(_session.document, selection).link != null;
    final WoTableCell? cell = _session.document.cellOf(selection.caret.paragraph);
    _updateHeaderState(selection);
    final WoFloating? floating = _pictureFloating;
    state.pictureWrap = !canPlacePicture
        ? ''
        : switch (floating?.wrap) {
            null => 'inline',
            WoWrap.none => floating!.behindText ? 'behind' : 'front',
            WoWrap.topAndBottom => 'top_bottom',
            _ => 'square',
          };
    state.pictureAttached = floating == null || !canPlacePicture ? '' : (floating.movesWithText ? 'text' : 'page');
    state.pictureAlign = (
      floating?.horizontalFrom == 'margin' ? floating?.horizontalAlign ?? '' : '',
      switch (floating?.verticalFrom == 'margin' ? floating?.verticalAlign : null) {
        'center' => 'middle',
        final String? align => align ?? '',
      },
    );
    state.inTable = cell != null && _session.document.cellOf(selection.anchor.paragraph) != null;
    state.severalCells = state.inTable && woSelectedCells(_session.document, selection) != null;
    state.cellAlignment = cell == null ? 'top' : _session.document.formats.cellFormat(cell).verticalAlignment;
    final WoTable? table =
        cell == null ? null : _session.document.cellRange(selection.caret.paragraph, selection.caret.paragraph)?.table;
    state.tableStyle = table?.styleName ?? '';
    state.repeatHeader = (table?.headerRows ?? 0) > 0;
    if (table != null) {
      final WoTableLook look = table.look;
      if (state.tableStyleSamples.isEmpty || look != state.tableLook) {
        state.tableStyleSamples = _session.document.tableStyleSamples(look: look);
      }
      state.tableLook = look;
    }
    // the ribbon is updated only when something changed (not on every key)
    final Object shown = _formatShown();
    if (shown != _lastShown) {
      _lastShown = shown;
      commands.notifyStateChanged();
    }
  }

  // What the ribbon shows of the selection, as last notified.
  Object? _lastShown;

  Object _formatShown() => (
        hasSelection, // Cut and Copy
        state.changeSelected,
        isPictureSelected,
        (state.pictureWrap, state.pictureAttached, state.pictureAlign),
        state.bullets,
        state.numbering,
        state.style,
        state.bold,
        state.italic,
        state.underline,
        state.strikethrough,
        state.superscript,
        state.subscript,
        state.fontName,
        state.fontSize,
        state.alignment,
        state.indentLeft,
        state.indentRight,
        state.spaceBefore,
        state.spaceAfter,
        state.paragraphFlow.join(' '),
        state.lineSpacing,
        state.inLink,
        state.inTable,
        state.severalCells,
        state.cellAlignment,
        (state.tableStyle, state.tableLook, state.repeatHeader),
        state.inHeaderFooter,
        state.inNote,
        state.inTextBox,
        state.titlePage,
        state.evenPages,
        state.hasPreviousSection,
        state.linkedToPrevious,
        state.headerDistance,
        state.footerDistance,
      );

  // Tells why a command does nothing: the user in the status bar, a program
  // with an error.
  void _refuse(String message) {
    if (commands.isCalling) throw WoCommandException(message, WoCommandError.failed);
    showMessage(message);
  }

  // Before a dialog: a program cannot answer it.
  void _refuseDialog() {
    if (commands.isCalling) {
      throw const WoCommandException('this asks the user in a dialog', WoCommandError.needsUser);
    }
  }

  // ---- WoAutomationHost ----

  @override
  WoHistory get history => _session.history;

  @override
  WoCommentAuthor get author => _comments!.author;

  @override
  Map<String, Object?> get documentInfo {
    final WoDocumentStatistics statistics = _session.statistics;
    return <String, Object?>{
      'name': _session.name,
      'location': ?_session.location,
      'pages': _document.pageCount,
      if (!_document.isLayoutDone) 'pagesIncomplete': true,
      'words': statistics.words,
      'characters': statistics.characters,
    };
  }

  @override
  WoTextSelection? get selection => _document.place;

  @override
  void select(WoTextSelection selection) => _document.showChange(selection);

  // (the selection of the user and the part of the document they look at stay)
  @override
  void edit(void Function() change) {
    final int version = history.version;
    final WoKeptSelection kept = WoKeptSelection(_session.document, _document.place);
    _session.document.editorName = woUserName;
    change();
    if (history.version != version) _showChange(kept.restore(), scroll: false);
  }

  // ---- WoPictureHost ----

  @override
  Future<Uint8List> readPictureFile(WoParamReader p) => woReadFileFor(p);

  @override
  Future<WoImageData?> decodePicture(Uint8List bytes) => woReadPicture(bytes);

  @override
  Uint8List pictureOfWindow(int number) => woAgentLink.pictureOfWindow(number);

  // ---- WoProgramFileHost ----

  @override
  WxFileStoreFile? get currentFile => _session.file;

  @override
  Future<bool> openForProgram(WxFileStoreFile file) async =>
      _showForProgram(WoDocumentSession.opened(WoDocument.read(await file.read()), file));

  @override
  bool createForProgram() => _showForProgram(WoDocumentSession.newEmpty());

  bool _showForProgram(WoDocumentSession session) {
    if (!_session.isUntouchedNew && woWindowModel == WoWindowModel.windows) {
      final WxMainFrame frame = WxMainFrame.withDocument(session)..show();
      // the agent goes on in the window it has opened
      if (woAgentLink.isAllowed(this)) unawaited(woAgentLink.allow(frame));
      return false;
    }
    if (_session.isModified) {
      throw const WoCommandException(
          'this window shows a document with changes that are not saved: save them before', WoCommandError.failed);
    }
    setDocument(session);
    return true;
  }

  /// Shows a new empty document for an agent, see [WoAgentLink.createDocument].
  /// Throws a [WoCommandException] where only one document can be shown and
  /// there is one.
  static WxMainFrame createForAgent() {
    if (woWindowModel != WoWindowModel.windows && woHasDocumentWindows) {
      throw const WoCommandException(
          'WxOffice shows one document at a time here, and one is open: ask the user to close it, or to let '
          'agents work in it',
          WoCommandError.failed);
    }
    final WxMainFrame frame = WxMainFrame()..show();
    WxStartFrame.programShown();
    return frame;
  }

  @override
  Future<void> saveForProgram(WxFileStoreFile file) => _writeSession(_session, file, newFile: true);

  @override
  Future<void> exportForProgram(WxFileStoreFile file) async {
    if (_exporting) throw const WoCommandException('another export is running', WoCommandError.notEnabled);
    _setExporting(true);
    try {
      if (!await _writePdf(file, title: _pdfTitle)) {
        throw const WoCommandException('the export was cancelled', WoCommandError.failed);
      }
    } finally {
      if (!isBeingDeleted()) {
        _progress.end();
        _setExporting(false);
      }
    }
  }

  // ---- Agents ----

  @override
  final int agentNumber = woNextAgentNumber();

  @override
  String get agentTitle => _session.name;

  @override
  void showAgents() {
    unawaited(woAgentLink.load().then((_) {
      if (!isBeingDeleted()) woShowAgentsDialog(this, this, onError: showMessage);
    }));
  }

  @override
  WoAccess? get agentAccess => woAgentLink.accessOf(this);

  @override
  void setAgentAccess(WoAccess? access) {
    if (access == null) return woAgentLink.disallow(this);
    // (loaded first: the folders the user has chosen stay)
    unawaited(woAgentLink.load().then((_) {
      if (isBeingDeleted()) return null;
      return woLetAgentsWork(this, access, folders: woAgentLink.folders, onError: showMessage);
    }));
  }

  static const int _agentStopId = 5940;
  static const int _agentChatId = 5941;

  // Whether a pane beside the document would leave it no room: on a phone, also
  // when it is turned. (Not in Native, where a frame is a window of its own and
  // does not lie over this one.)
  bool get _isSmall {
    final WxSize size = getClientSize();
    return (wxIsWeb() || wxUsesFlutter()) && (size.width < 600 || size.height < 500);
  }

  @override
  void toggleAgentPanel() => state.agentPanel ? _closeAgentChat() : _openAgentChat();

  void _openAgentChat() {
    if (state.agentPanel) return;
    if (!_isSmall) return _showAgentPanel(true);
    _agentBehind = false;
    _hideAgentBar();
    _agentFrame = WxAgentFrame(_agent, onGone: _onAgentFrameGone)..show();
    _agentChatShown();
  }

  // The user closes the chat: the agent stops.
  void _closeAgentChat() {
    _agent.chat.stop();
    _showAgentPanel(false);
    _document.setFocus();
  }

  void _showAgentPanel(bool shown) {
    final WxAgentPanel? panel = _agentPanel;
    if (panel == null || panel.isShown() == shown) return;
    if (!shown) _agent.chat.stop();
    panel.show(show: shown);
    layout();
    panel.showChat();
    _agentChatShown();
    if (shown) _comments?.closePanel();
    _onViewResized();
  }

  void _agentChatShown() {
    state.agentPanel = _agentFrame != null || (_agentPanel?.isShown() ?? false);
    commands.notifyStateChanged();
  }

  void _onAgentFrameGone(bool working) {
    _agentFrame = null;
    if (!working) _agent.chat.stop();
    _agentBehind = working;
    _agentChatShown();
    if (working) {
      _agentBar = true;
      showInfoBar(woTr('{name} works ...', args: <String, String>{'name': _agent.agent.name}),
          actionId: _agentStopId, action: woTr('Stop'));
    }
  }

  // An info bar with a button stays until it is pressed; one without takes its
  // place and goes by itself.
  void _hideAgentBar() {
    if (!_agentBar) return;
    _agentBar = false;
    showInfoBar(_agent.agent.name, duration: 1);
  }

  // What the agent says at the end is shown over the document if its frame has
  // gone, with the way back to it.
  void _onAgentChat() {
    if (!_agentBehind || _agent.chat.isRunning) return;
    _agentBehind = false;
    // (none: another document has been opened)
    if (_agent.chat.messages.isEmpty) return _hideAgentBar();
    showInfoBar(_agent.chat.messages.last.text, actionId: _agentChatId, action: woTr('Chat'));
  }

  void _showAgentState() => _statusBar.showAgents(agentAccess);

  Future<Uint8List?> _pictureOfPage(int page, double zoom) async {
    final WxBitmap? picture = await _document.pagePicture(page - 1, zoom: zoom);
    return picture == null ? null : woPngOf(picture);
  }

  // Applies an edit to the selection of the view. If the caret is in a header
  // or footer after it, that of the page with the index [page] is shown.
  void _edit(WoTextSelection? Function(WoHistory history, WoViewSelection selection) edit, {int? page}) {
    final WoViewSelection? selection = _document.selection;
    if (selection == null) {
      if (commands.isCalling) {
        throw const WoCommandException('the text of the selection is not laid out yet', WoCommandError.notEnabled);
      }
      return;
    }
    _session.document.editorName = woUserName;
    final WoTextSelection? after;
    try {
      after = edit(_session.history, selection);
    } on WoDocxException {
      // e.g. a selection from the body into a table
      _refuse(woTr('This cannot be edited yet.'));
      return;
    }
    if (after != null) _showChange(after, page: page);
  }

  // The document has changed: the view now, the counts a
  // moment after the last change (counting the words of a long document
  // after every key would slow typing down).
  void _showChange(WoTextSelection selection, {int? page, bool scroll = true}) {
    showMessage('');
    _document.showChange(selection, page: page, scroll: scroll);
    _find?.documentChanged();
    _comments?.documentChanged();
    _infoTimer?.cancel();
    _infoTimer = Timer(const Duration(milliseconds: 400), () {
      _infoTimer = null;
      _showDocumentInfo();
    });
  }

  Timer? _infoTimer;

  @override
  void dispose() {
    _infoTimer?.cancel();
    super.dispose();
  }

  void _showTitle() => woShowDocumentTitle(this, _session.name, isModified: _session.isModified);

  // ---- Backstage (File tab) ----

  late final void Function() _showRecent;

  void _buildBackstage() {
    final WxRibbonBackstage backstage = WxRibbonBackstage(_ribbon.bar);
    int id = 5800;

    // New: blank document and templates
    final int newListId = id++;
    final WxRibbonBackstageList newList = WxRibbonBackstageList(backstage, id: newListId, title: woTr('New document'));
    // the icon of every entry and what a click on it does
    final List<(String, void Function())> actions = <(String, void Function())>[];
    void addNew(String title, String subtitle, String icon, void Function() action) {
      newList.addEntry(title, subtitle: subtitle, icon: wxArtBitmap(icon, 32));
      actions.add((icon, action));
    }

    String inTab(String name) => woTr('{program} in a new tab', args: <String, String>{'program': name});
    final String blank = woTr('Blank document');
    final String blankText = woTr('An empty A4 page');
    if (woOffersTabs) {
      addNew(blank, blankText, 'file.template', () => commands.executeById('file.new_in_window'));
      addNew(inTab(blank), blankText, 'file.template', () => commands.executeById('file.new'));
    } else {
      addNew(blank, blankText, 'file.template', () => commands.executeById('file.new'));
    }
    void addTemplate(String template, String title, String subtitle) => addNew(title, subtitle, 'file.template',
        () => commands.executeById('file.new_from_template', <String, Object?>{'template': template}));
    addTemplate('letter', woTr('Letter'), woTr('A letter with sender, address and date'));
    addTemplate('report', woTr('Report'), woTr('Title page, table of contents and chapters'));
    // the other programs, e.g. a new image (not with one window: they are
    // reached through the start page then)
    if (woWindowModel != WoWindowModel.single) {
      for (final WoAppKind kind in woAppKinds) {
        if (kind.id == 'writer') continue;
        final String title = woTr(kind.title);
        final String subtitle = woTr(kind.subtitle);
        if (woOffersTabs) {
          addNew(title, subtitle, kind.icon, () => _replaceByOther(kind));
          addNew(inTab(title), subtitle, kind.icon, () => wxLaunchDefaultBrowser(kind.newTabPage().toString()));
        } else {
          addNew(title, subtitle, kind.icon, () => unawaited(kind.newDocument()));
        }
      }
    }
    _ribbon.addIconMaker(() {
      final List<WxRibbonBackstageListEntry> entries = newList.getEntries();
      for (int i = 0; i < entries.length; i++) {
        entries[i].icon = wxArtBitmap(actions[i].$1, 32);
      }
      newList.refresh();
    });
    newList.bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
      final int index = event.getIndex();
      backstage.hideBackstage();
      if (index >= 0 && index < actions.length) actions[index].$2();
    }, newListId);

    // Open, Save as and Export: the file chooser of the system, or other places
    WxRibbonBackstageList placesList(String title, String browse, String browseText, String otherCommand,
        String otherText, String browseCommand) {
      final int listId = id++;
      final WxRibbonBackstageList list = WxRibbonBackstageList(backstage, id: listId, title: title);
      list.addEntry(browse, subtitle: browseText, icon: wxArtBitmap('file.open', 32));
      list.addEntry(woTr(commands.find(otherCommand)!.label), subtitle: otherText, icon: wxArtBitmap('file.open', 32));
      final String? tabCommand = browseCommand == 'file.open' && woOffersTabs ? 'file.open_in_tab' : null;
      if (tabCommand != null) {
        list.addEntry(woTr(commands.find(tabCommand)!.label),
            subtitle: woTr('The file is chosen in the new tab'), icon: wxArtBitmap('file.open', 32));
      }
      _ribbon.addIconMaker(() {
        for (final WxRibbonBackstageListEntry entry in list.getEntries()) {
          entry.icon = wxArtBitmap('file.open', 32);
        }
        list.refresh();
      });
      list.bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
        backstage.hideBackstage();
        final String? command = switch (event.getIndex()) {
          0 => browseCommand,
          1 => otherCommand,
          _ => tabCommand,
        };
        if (command != null) commands.executeById(command);
      }, listId);
      return list;
    }

    final String otherPlaces = wxIsWeb()
        ? woTr('The storage of this browser, or a cloud service')
        : woTr('The documents folder, or a cloud service');
    final WxRibbonBackstageList openList = placesList(woTr('Open'), woTr('Browse'),
        wxIsWeb() ? woTr('A file on this device') : woTr('A file on this computer'), 'file.open_other_places',
        otherPlaces, 'file.open');
    final WxRibbonBackstageList saveAsList = placesList(woTr('Save as'), woTr('Browse'),
        wxIsWeb() ? woTr('Download the document') : woTr('A file on this computer'), 'file.save_other_places',
        otherPlaces, 'file.save_as');
    final WxRibbonBackstageList exportList = placesList(woTr('Export as PDF'), woTr('Browse'),
        wxIsWeb() ? woTr('Download the PDF') : woTr('A file on this computer'), 'file.export_pdf_other_places',
        otherPlaces, 'file.export_pdf');

    final WxRecentList recent = WxRecentList(backstage, id++,
        extensions: const <String>['docx'],
        onChosen: (String path) => commands.executeById('file.open_recent', <String, Object?>{'path': path}));
    _ribbon.addIconMaker(recent.showFiles);
    woRecentFiles.addListener(_showRecent = recent.showFiles);

    // Document information
    final WxPanel info = _buildInfoPage(backstage);

    final int infoItem = id++;
    // the labels, and in touch mode one word each: the sidebar is narrow
    final List<(int, String, String)> sidebarLabels = <(int, String, String)>[];
    final List<(int, String)> sidebarIcons = <(int, String)>[];
    void addItem(int item, String label, String icon, {String? short, WxWindow? page}) {
      backstage.addItem(item, label, icon: wxArtBitmap(icon, 24), page: page);
      sidebarIcons.add((item, icon));
      sidebarLabels.add((item, label, short ?? label));
    }

    void addCommand(String commandId, {String? short, WxWindow? page, int? itemId}) {
      final WoCommand<Object> command = commands.find(commandId)!;
      final int item = itemId ?? id++;
      addItem(item, woTr(command.label), command.icon ?? '', short: short, page: page);
      if (page == null) {
        bindRibbonBackstageItemClickedEvent((_) => commands.executeById(commandId), item);
      }
    }

    final int backId = id++;
    addItem(backId, woTr('Back'), 'file.back');
    bindRibbonBackstageItemClickedEvent((_) {}, backId);
    backstage.addSeparator();
    addCommand('file.new', short: woTr('New'), page: newList);
    addCommand('file.open', page: openList);
    final int recentItem = id++;
    addItem(recentItem, woTr('Open recent'), 'file.recent', short: woTr('Recent'), page: recent);
    backstage.addSeparator();
    addCommand('file.save');
    addCommand('file.save_as', page: saveAsList);
    addItem(id++, woTr('Export'), 'file.export', page: exportList);
    addCommand('file.print');
    backstage.addSeparator();
    if (woAgentLink.isPossible) addCommand('file.agents');
    addItem(infoItem, woTr('Document information'), 'file.info', short: woTr('Info'), page: info);
    backstage.addSeparator();
    addCommand('file.close');
    backstage.selectItem(infoItem);
    // when it opens, since touch mode may change (the width of the window)
    backstage.bindRibbonBackstageOpenedEvent((_) {
      unawaited(woRecentFiles.load());
      final bool touch = wxTheApp.isTouch();
      for (final (int item, String label, String short) in sidebarLabels) {
        backstage.getItem(item)?.label = touch ? short : label;
      }
      backstage.refresh();
    }, backstage.getId());
    // the icons of the sidebar, made again when the appearance changes
    _ribbon.addIconMaker(() {
      for (final (int item, String icon) in sidebarIcons) {
        backstage.getItem(item)?.icon = wxArtBitmap(icon, 24);
      }
      backstage.refresh();
    });

    _ribbon.bar.setBackstage(backstage, label: woTr('File'));
  }

  WxPanel _buildInfoPage(WxWindow parent) {
    final WxPanel page = WxPanel(parent, -1);
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    final WxStaticText heading = WxStaticText(page, -1, woTr('Document information'));
    heading.setFont(wxInterfaceFont(16));
    sizer.add(heading, flag: wxALL, border: 16);

    // returns the labels of the values
    List<WxStaticText> section(String title, List<(String, String)> rows) {
      final WxStaticText label = WxStaticText(page, -1, title);
      label.setFont(wxInterfaceFont(12, bold: true));
      sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
      final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 4, hgap: 24);
      final List<WxStaticText> values = <WxStaticText>[];
      for (final (String key, String value) in rows) {
        grid.add(WxStaticText(page, -1, key));
        final WxStaticText text = WxStaticText(page, -1, value);
        grid.add(text);
        values.add(text);
      }
      sizer.addSizer(grid, flag: wxALL, border: 16);
      return values;
    }

    final List<WxStaticText> general = section(woTr('General'), <(String, String)>[
      (woTr('Title'), _session.name),
      (woTr('Location'), woTr('Not saved yet')),
    ]);
    _infoTitle = general[0];
    _infoLocation = general[1];
    _infoStatistics = section(woTr('Statistics'), <(String, String)>[
      (woTr('Pages'), '1'),
      (woTr('Paragraphs'), '0'),
      (woTr('Words'), '0'),
      (woTr('Characters'), '0'),
    ]);
    page.setSizer(sizer);
    return page;
  }

  // ---- Keyboard shortcuts ----

  static final Map<int, String> _namedKeyCodes = <int, String>{
    WXK_F1: 'F1', WXK_F2: 'F2', WXK_F3: 'F3', WXK_F4: 'F4', WXK_F5: 'F5', WXK_F6: 'F6',
    WXK_F7: 'F7', WXK_F8: 'F8', WXK_F9: 'F9', WXK_F10: 'F10', WXK_F11: 'F11', WXK_F12: 'F12',
    WXK_RETURN: 'Enter', WXK_TAB: 'Tab', WXK_SPACE: 'Space', WXK_BACK: 'Backspace',
    WXK_DELETE: 'Delete', WXK_INSERT: 'Insert', WXK_ESCAPE: 'Escape', WXK_HOME: 'Home',
    WXK_END: 'End', WXK_PAGEUP: 'PageUp', WXK_PAGEDOWN: 'PageDown', WXK_LEFT: 'Left',
    WXK_RIGHT: 'Right', WXK_UP: 'Up', WXK_DOWN: 'Down',
    43: 'Plus', 61: 'Plus', WXK_ADD: 'Plus', WXK_NUMPAD_ADD: 'Plus',
    45: 'Minus', WXK_SUBTRACT: 'Minus', WXK_NUMPAD_SUBTRACT: 'Minus',
    44: 'Comma', 46: 'Period',
  };

  /// Shortcuts that text fields (combo boxes, spin controls) handle
  /// themselves.
  static const Set<String> _textFieldKeys = <String>{'A', 'C', 'V', 'X', 'Y', 'Z'};

  void _onCharHook(WxKeyEvent event) {
    if (_find?.onKey(event) ?? false) return;
    if (_comments?.onKey(event) ?? false) return;
    if (_agentPanel?.onKey(event) ?? false) return;
    final int code = event.getKeyCode();
    final String? key = (code >= 65 && code <= 90) || (code >= 48 && code <= 57)
        ? String.fromCharCode(code)
        : _namedKeyCodes[code];
    if (key == null) {
      event.skip();
      return;
    }
    // cmdDown() is the Command key on macOS and Ctrl elsewhere, like
    // WoShortcut.primary.
    final WoShortcut shortcut = WoShortcut(key, primary: event.cmdDown(), shift: event.shiftDown(), alt: event.altDown());
    final WoCommand<Object>? command = commands.findByShortcut(shortcut);
    final Object? target = event.getEventObject();
    final bool inTextField = target is WxComboBox || target is WxTextCtrl || target is WxSpinCtrlDouble;
    if (command == null || (inTextField && shortcut.primary && _textFieldKeys.contains(key))) {
      event.skip();
      return;
    }
    try {
      commands.executeById(command.id);
    } on WoCommandException {
      // A command with parameters cannot be called by a shortcut.
      event.skip();
    }
  }

  /// The main windows that are open, in the order they were opened.
  static final List<WxMainFrame> _openFrames = <WxMainFrame>[];

  /// The end of the session, bound to the app: Quit on macOS, logging
  /// off, and in wxDart Web leaving the page (reload, the tab closed).
  /// When documents have unsaved changes, it is vetoed and their windows
  /// ask whether to save them (in wxDart Web the browser asks first
  /// whether to leave). Otherwise the session may end; the windows are
  /// then closed without a question.
  static void onQueryEndSession(WxCloseEvent event) {
    final List<WxMainFrame> modified = <WxMainFrame>[
      for (final WxMainFrame frame in _openFrames)
        if (frame._session.isModified) frame,
    ];
    // (another program's windows may have started the quit already)
    if ((modified.isEmpty && !woQuitPending) || !event.canVeto()) {
      return;
    }
    event.veto(true);
    // the windows ask; when the last one has gone, the quit goes on
    // (woDocumentWindowClosed); the others close at once
    woQuitPending = true;
    for (final WxMainFrame frame in List<WxMainFrame>.of(_openFrames)) {
      frame.close();
    }
  }

  void _onClose(WxCloseEvent event) {
    if (!event.canVeto()) {
      // the user was not asked
      _session.backup.end(keep: true);
      _destroyFrame();
      return;
    }
    // the question whether to save comes later than the answer to this
    // event: the window goes (or stays) in the callback
    event.veto(true);
    if (woIsQuitting()) return;
    _closeCurrentDocument(_destroyFrame);
  }

  // (the start page comes back after the last document window, before
  // this one goes: wxDart Native would end the application otherwise)
  void _destroyFrame() {
    _session.backup.end();
    _openFrames.remove(this);
    woRecentFiles.removeListener(_showRecent);
    woAgentLink
      ..removeListener(_showAgentState)
      ..disallow(this);
    // an export that runs ends without a file
    _exportCancelled = true;
    _agent.close();
    _agentFrame?.closeFrame();
    _document.dropPictures();
    woDocumentWindowClosed(this);
    destroy();
  }

  // ---- WoMainCommandHost ----

  @override
  void showMessage(String text) {
    // on a phone the status bar has no room for messages
    final bool touch = wxTheApp.isTouch();
    _statusBar.showMessage(touch ? '' : text);
    if (touch && text.isNotEmpty) showInfoBar(text, duration: _infoBarMilliseconds);
  }

  static const int _infoBarMilliseconds = 2500;

  /// Shows a new empty document, as the [woWindowModel] says: a new frame
  /// on the desktop, a new tab of the browser in wxDart Web (another
  /// instance of wxoffice; the browser allows this because it follows a
  /// click), or in place of the current document in wxDart Flutter and
  /// with [inWindow].
  @override
  void newDocument({bool inWindow = false}) {
    if (inWindow) {
      _closeCurrentDocument(() => setDocument(WoDocumentSession.newEmpty()));
      return;
    }
    switch (woWindowModel) {
      case WoWindowModel.browserTabs:
        wxLaunchDefaultBrowser(newPage().toString());
      case WoWindowModel.single:
        _closeCurrentDocument(() => setDocument(WoDocumentSession.newEmpty()));
      case WoWindowModel.windows:
        WxMainFrame().show();
    }
  }

  /// The page of a browser tab with a new document (wxDart Web).
  static Uri newPage() => Uri.base.replace(queryParameters: <String, String>{
        'app': 'writer',
        'doc': '${WoDocumentSession.takeNumber()}',
      });

  // A new document of another program in this browser window (wxDart Web),
  // in place of this one.
  void _replaceByOther(WoAppKind kind) {
    _closeCurrentDocument(() async {
      try {
        // first the new frame: the start page does not come back
        await kind.newDocument();
      } on Object catch (e) {
        _showError(woTr('{program} could not be started.', args: <String, String>{'program': woTr(kind.title)}), e);
        return;
      }
      if (!isBeingDeleted()) _destroyFrame();
    });
  }

  /// Reads the document [file] and shows it in a new window (for the start
  /// page); completes with an error if it cannot be read.
  static Future<void> openFile(WxFileStoreFile file) async {
    if (await woShowOpenFile(file)) return;
    final WoDocument document = WoDocument.read(await file.read());
    WxMainFrame.withDocument(WoDocumentSession.opened(document, file)).show();
    unawaited(woRecentFiles.add(file));
  }

  /// Shows a document recovered after a crash in a new window; completes with
  /// an error if it cannot be read.
  static Future<void> openRecovered(WoRecovered recovered) async {
    final WoDocumentSession session =
        WoDocumentSession.recovered(WoDocument.read(await recovered.read()), recovered.newName);
    WxMainFrame.withDocument(session).show();
    await session.backup.takeOver(recovered);
  }

  /// Closes the document; the close handler decides with the
  /// [woWindowModel] whether the window goes or shows a new document.
  @override
  void closeDocument() => close();

  // ---- Opening and saving ----

  static const String _wildcard = 'Word documents (*.docx)|*.docx';

  @override
  void openDocument({bool otherPlaces = false}) {
    if (otherPlaces) {
      final WxFileStoreDialog dialog = WxFileStoreDialog(this, woTr('Open document'), wildcard: _wildcard);
      dialog.showModal((int ret, Object? _) {
        final WxFileStoreFile? file = dialog.getFile();
        if (ret == wxID_OK && file != null) {
          _readDocument(file);
        }
      });
      return;
    }
    final WxFileDialog dialog =
        WxFileDialog(this, woTr('Open document'), defaultWildCard: _wildcard, style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      // the file must be taken in the callback (wxDart Native destroys the
      // dialog after it)
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file != null) {
        _readDocument(file);
      }
    });
  }

  @override
  void openRecent(String path) => unawaited(woOpenRecent(this, path, _readDocument));

  @override
  void openInNewTab() => woOffersTabs ? WxStartFrame.openInNewTab() : openDocument();

  Future<void> _readDocument(WxFileStoreFile file) async {
    if (await woShowOpenFile(file) || isBeingDeleted()) return;
    showMessage(woTr('Opening {name} ...', args: <String, String>{'name': file.name}));
    final WoDocument document;
    try {
      document = WoDocument.read(await file.read());
    } on Object catch (e) {
      showMessage('');
      _showError(woTr('{name} could not be opened.', args: <String, String>{'name': file.name}), e);
      return;
    }
    if (isBeingDeleted()) return;
    if (await woShowOpenFile(file)) {
      // (chosen twice, quickly)
      if (!isBeingDeleted()) showMessage('');
      return;
    }
    if (isBeingDeleted()) return;
    _showOpened(WoDocumentSession.opened(document, file));
    unawaited(woRecentFiles.add(file));
    showMessage(woTr('Opened {name}', args: <String, String>{'name': file.name}));
  }

  /// Shows an opened document: in place of an untouched new document,
  /// otherwise as the [woWindowModel] says (a new window; in wxDart Flutter
  /// and in a browser tab in place of the current document, which is
  /// closed first).
  void _showOpened(WoDocumentSession session) {
    if (_session.isUntouchedNew) {
      setDocument(session);
      return;
    }
    switch (woWindowModel) {
      case WoWindowModel.windows:
        WxMainFrame.withDocument(session).show();
      case WoWindowModel.browserTabs:
      case WoWindowModel.single:
        _closeCurrentDocument(() => setDocument(session));
    }
  }

  @override
  void saveDocument() => _save(_session);

  @override
  void saveDocumentAs({bool otherPlaces = false}) => _save(_session, askForFile: true, otherPlaces: otherPlaces);

  /// Saves [session] into its file, or into one the user chooses when it
  /// has none or [askForFile] is true ([otherPlaces]: in a file store of
  /// wxDart). Completes with true once it is written; false when no file
  /// was chosen or writing failed (the user has been told).
  Future<bool> _save(WoDocumentSession session, {bool askForFile = false, bool otherPlaces = false}) async {
    final WxFileStoreFile? known = askForFile ? null : session.file;
    if (known != null) {
      return _writeDocument(session, known);
    }
    final WxFileStoreFile? chosen = await _chooseFileToSave(woTr('Save document'),
        name: session.fileName, wildcard: _wildcard, otherPlaces: otherPlaces);
    if (chosen == null) {
      return false;
    }
    return _writeDocument(session, _withExtension(chosen, '.docx'), newFile: true);
  }

  Future<WxFileStoreFile?> _chooseFileToSave(String title,
      {required String name, required String wildcard, required bool otherPlaces}) {
    final Completer<WxFileStoreFile?> chosen = Completer<WxFileStoreFile?>();
    // From a timer: what waits for a future after an event of wxWidgets
    // runs in wxDart Native only with the next message to Dart, which may
    // not come (without the caret blinking, e.g. in an inactive window).
    void done(WxFileStoreFile? file) => Timer.run(() => chosen.complete(file));
    if (otherPlaces) {
      final WxFileStoreDialog dialog = WxFileStoreDialog(this, title,
          wildcard: wildcard, defaultFile: name, style: wxFD_SAVE | wxFD_OVERWRITE_PROMPT);
      dialog.showModal((int ret, Object? _) {
        final WxFileStoreFile? file = dialog.getFile();
        done(ret == wxID_OK ? file : null);
      });
    } else {
      final WxFileDialog dialog = WxFileDialog(this, title,
          defaultFile: name, defaultWildCard: wildcard, style: wxFD_SAVE | wxFD_OVERWRITE_PROMPT);
      dialog.showModal((int ret, Object? _) {
        // taken in the callback: wxDart Native destroys the dialog after it
        done(ret == wxID_OK ? dialog.getStoreFile() : null);
      });
    }
    return chosen.future;
  }

  // a name typed without the extension gets it
  static WxFileStoreFile _withExtension(WxFileStoreFile file, String extension) =>
      file.name.toLowerCase().endsWith(extension) ? file : WxFileStoreFile(file.store, '${file.path}$extension');

  Future<bool> _writeDocument(WoDocumentSession session, WxFileStoreFile file, {bool newFile = false}) async {
    showMessage(woTr('Saving {name} ...', args: <String, String>{'name': file.name}));
    try {
      await _writeSession(session, file, newFile: newFile);
    } on Object catch (e) {
      showMessage('');
      _showError(woTr('{name} could not be saved.', args: <String, String>{'name': file.name}), e);
      return false;
    }
    showMessage(woTr('Saved {name}', args: <String, String>{'name': file.name}));
    if (!isBeingDeleted()) await woNoticeBrowserStorage(this, file.store);
    return true;
  }

  // Writes [session] into [file], with [newFile] its file from now on.
  Future<void> _writeSession(WoDocumentSession session, WxFileStoreFile file, {required bool newFile}) async {
    // the state the bytes are made of: the document may change while they
    // are written
    final int version = session.history.version;
    await file.write(session.document.save());
    session.history.markSaved(version);
    if (!newFile) return;
    session.file = file;
    unawaited(woRecentFiles.add(file));
    if (identical(session, _session) && !isBeingDeleted()) _showDocumentInfo();
  }

  // ---- Export ----

  bool _exporting = false;
  bool _exportCancelled = false;

  @override
  bool get isExporting => _exporting;

  @override
  void exportPdf({bool otherPlaces = false}) => unawaited(_exportPdf(otherPlaces: otherPlaces));

  // Writes the document as it is when the file has been chosen; the user
  // may go on working. The file is written at the end, so a cancelled or
  // failed export leaves none (and keeps the old one).
  Future<void> _exportPdf({required bool otherPlaces}) async {
    if (_exporting) return;
    _setExporting(true);
    WxFileStoreFile? file;
    try {
      final WoDocumentSession session = _session;
      final String title = _pdfTitle;
      final WxFileStoreFile? chosen = await _chooseFileToSave(woTr('Export as PDF'),
          name: '$title.pdf', wildcard: 'PDF (*.pdf)|*.pdf', otherPlaces: otherPlaces);
      // (the file dialog may have outlived the window or the document)
      if (chosen == null || _exportCancelled || !identical(session, _session)) return;
      file = _withExtension(chosen, '.pdf');
      if (!await _writePdf(file, title: title)) {
        if (!isBeingDeleted()) showMessage(woTr('Export cancelled'));
        return;
      }
      if (!isBeingDeleted()) showMessage(woTr('Exported {name}', args: <String, String>{'name': file.name}));
      if (!isBeingDeleted()) await woNoticeBrowserStorage(this, file.store);
    } on Object catch (e) {
      if (isBeingDeleted()) return;
      showMessage('');
      _showError(woTr('{name} could not be exported.', args: <String, String>{'name': file?.name ?? 'PDF'}), e);
    } finally {
      if (!isBeingDeleted()) {
        _progress.end();
        _setExporting(false);
      }
    }
  }

  String get _pdfTitle => _session.fileName.replaceFirst(RegExp(r'\.docx$', caseSensitive: false), '');

  // Writes the document into [file] and shows the progress; false if that was
  // cancelled.
  Future<bool> _writePdf(WxFileStoreFile file, {required String title}) async {
    final String name = file.name;
    showMessage('');
    _progress.begin(woTr('Exporting {name} ...', args: <String, String>{'name': name}), () {
      _exportCancelled = true;
      _progress.end();
    });

    final List<WoPage>? pages = await _document.finishedPages();
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    final bool done = pages != null &&
        !_exportCancelled &&
        await woExportPdf(pages, output, title: title, isCancelled: () => _exportCancelled,
            onProgress: (WxPDFProgress progress) {
          if (_exportCancelled) return;
          _progress.setProgress(
              woTr('Page {page} of {pages}: {name}', args: <String, String>{
                'name': name,
                'page': '${progress.page}',
                'pages': '${progress.pageCount}',
              }),
              progress.fraction);
        });
    if (!done || _exportCancelled) return false;
    await file.write(await output.result);
    return true;
  }

  void _setExporting(bool exporting) {
    _exporting = exporting;
    if (exporting) _exportCancelled = false;
    commands.notifyStateChanged();
  }

  void _showError(String message, Object error) {
    final WxMessageDialog dialog =
        WxMessageDialog(this, message, caption: 'WxOffice', style: wxOK | wxICON_ERROR);
    dialog.setExtendedMessage('$error');
    dialog.showModal(null);
  }

  @override
  void setTheme(String mode) {
    final int appearance = switch (mode) {
      'light' => wxAPPEARANCE_LIGHT,
      'dark' => wxAPPEARANCE_DARK,
      _ => wxAPPEARANCE_SYSTEM,
    };
    wxTheApp.setAppearance(appearance);
  }

  @override
  void applyView() {
    _statusBar.show(show: state.statusBar);
    _ribbon.bar.showPanels(state.alwaysShowToolbar);
    layout();
    _document.showMarginMarks(show: state.marginMarks);
    _document.showFormattingMarks(show: state.formattingMarks);
    _document.showRevisions(show: state.trackedChanges);
    _document.setZoom(state.zoom);
  }

  @override
  int fitZoom(WoZoomFit fit) => _document.fitZoom(fit);

  // After a button of the ribbon: back to the document after commands
  // that change the text or its formatting, as in Word, so that typing
  // and the arrow keys go on there. (Not after the others: they may open
  // a dialog or the backstage, which keep the focus.)
  void _onRibbonClicked(String command) {
    final bool editing = command.startsWith('header.') || command.startsWith('edit.') || command.startsWith('format.') || command.startsWith('para.') ||
        command.startsWith('review.') && (command == 'review.track_changes' || command.endsWith('_change') || command.endsWith('_all_changes'));
    if (editing && !command.startsWith('edit.find') && command != 'edit.replace') _document.setFocus();
  }

  @override
  void find({bool replace = false}) => _find?.open(replace: replace);

  @override
  void findNext({bool back = false}) => _find?.next(back: back);

  @override
  void goToPage(int page) {
    _document.goToPage(page);
    _document.setFocus();
  }

  @override
  void askForPage() {
    if (_document.pageCount == 0) return;
    woShowPageDialog(this, page: _document.currentPage, pages: _document.pageCount, onDone: goToPage);
  }

  @override
  void selectAll() {
    _document.selectAll();
    _document.setFocus();
  }

  // The current page or the number of pages of the view has changed.
  void _onPagesChanged() {
    if (state.currentPage == _document.currentPage &&
        state.pageCount == _document.pageCount &&
        state.layoutDone == _document.isLayoutDone) {
      return;
    }
    state.currentPage = _document.currentPage;
    state.pageCount = _document.pageCount;
    state.layoutDone = _document.isLayoutDone;
    _statusBar.updateState();
    _infoStatistics[0].setLabel('${state.pageCount}');
  }

  // Fit width and whole page follow the size of the view.
  void _onViewResized() {
    _find?.windowResized();
    if (state.zoomFit == WoZoomFit.none) return;
    final int zoom = _document.fitZoom(state.zoomFit).clamp(woZoomMin, woZoomMax);
    if (zoom == state.zoom) return;
    state.zoom = zoom;
    _document.setZoom(zoom);
    commands.notifyStateChanged();
  }
}
