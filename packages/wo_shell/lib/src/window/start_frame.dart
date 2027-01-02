// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The start page: a backstage that is always shown, with the welcome text
// as its first page.

import 'dart:async';
import 'dart:math';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/art.dart';
import 'app_kinds.dart';
import 'drop_field.dart';
import 'image_formats.dart';
import 'mac_menu_bar.dart';
import 'new_tab.dart';
import 'recent_files.dart';
import 'recovery.dart';
import 'welcome_panel.dart';
import 'window_gone.dart';
import 'window_model.dart';

/// The start page of wxoffice. It looks like the backstage (File) of the
/// programs: a sidebar with Start (the welcome text, [WxWelcomePanel]),
/// New (a document of every program of [woAppKinds]), Open (the file
/// chooser of the system, or other places) and the licence.
///
/// It is a [WxAdaptiveFrame] with a standalone [WxRibbonBackstage]: on the
/// desktop the sidebar is always there; in touch mode (a phone, a tablet, a
/// window narrower than 700 pixels) the page takes the whole window and the
/// sidebar is in the drawer, opened with the button of the app bar.
///
/// On the desktop a file can be dropped on a field at the bottom of the
/// sidebar to open it ([WxFileDropField]).
///
/// In wxDart Web with a browser tab per document
/// ([WoWindowModel.browserTabs]) the user has the choice: New and Open show
/// the document in this window, or in a new tab. Open in a new tab shows
/// the Open page there, where the file is chosen: the browser may block a
/// tab that does not follow a click at once, as after the file chooser. A
/// dropped file is shown in a new tab ([woOpenFileInNewTab]), or here if the
/// browser blocks it.
///
/// Where every document has a window of its own ([WoWindowModel.windows]) the
/// start page stays when a program has shown its window; the user can close
/// it. Elsewhere it is hidden. It is shown again with [showStart] when the
/// last document window has been closed (see `woDocumentWindowClosed`).
///
/// The app can add pages, see [woStartPages].
///
/// ```dart
/// WxStartFrame.showStart();
/// ```
class WxStartFrame extends WxAdaptiveFrame with WoWindowGone {
  WxStartFrame._() : super(null, -1, 'WxOffice', size: const WxSize(980, 700)) {
    woSetAppIcon(this);
    woSetMacMenuBar(this);
    // as large with a scaled display, but not larger than it
    final int screenWidth = wxGetSystemSettings().getMetric(wxSYS_SCREEN_X);
    final int screenHeight = wxGetSystemSettings().getMetric(wxSYS_SCREEN_Y);
    if (fromDIP(100) != 100 && screenWidth > 0 && screenHeight > 0) {
      setSize(WxSize(min(fromDIP(980), screenWidth * 9 ~/ 10), min(fromDIP(700), screenHeight * 8 ~/ 10)));
    }
    // the app bar with the button of the drawer, in touch mode (wxDart
    // Native would show it as a tool bar on the desktop)
    if (wxIsWeb() || wxUsesFlutter()) {
      createAppBar('WxOffice').realize();
    }
    // the art of the ribbons of the programs (see WxMainRibbon)
    _backstage = WxRibbonBackstage.standalone(this, art: _art);
    _backstage.setSidebarWidth(fromDIP(300));
    _build();
    _addDropField();
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.add(_backstage, proportion: 1, flag: wxEXPAND);
    setSizer(sizer);
    setDrawerFromWindow(_backstage.getSidebar());
    setDrawerTitle('WxOffice');
    bindSysColourChangedEvent(_onSysColourChanged);
    bindCloseWindowEvent(_onClose);
    centre();
  }

  static WxStartFrame? _instance;

  /// Destroys the start page, if there is one (the end of a quit: in
  /// wxDart Native the application ends with its last window).
  static void closeStart() {
    final WxStartFrame? frame = _instance;
    _instance = null;
    frame?.destroy();
  }

  /// Shows the start page with the welcome text, or its Open page; makes it
  /// the first time.
  static void showStart({bool openPage = false}) {
    final WxStartFrame frame = _instance ??= WxStartFrame._();
    frame._busy = false;
    // (a page that the user is looking at stays)
    if (openPage || !frame.isShown()) frame._backstage.selectItem(openPage ? _openItem : _startItem);
    frame.show();
    frame.raise();
    // documents of a run that ended without saving them
    unawaited(woOfferRecovered(frame, open: (WoRecovered document) async {
      await woAppKind(document.kind)!.openRecovered!(document);
      frame._programShown();
    }));
  }

  /// Opens [file] at the start of wxoffice; the start page is shown only if
  /// that fails.
  static void openAtStart(WxFileStoreFile file) => (_instance ??= WxStartFrame._())._openFile(file);

  /// The query `page=open` of a browser tab that starts with the Open page.
  static const String openPageQuery = 'open';

  /// Shows the Open page in a new browser tab, where the user chooses the
  /// file (wxDart Web). Call it at once after a click, otherwise the
  /// browser may block the tab.
  static void openInNewTab() =>
      wxLaunchDefaultBrowser(Uri.base.replace(queryParameters: <String, String>{'page': openPageQuery}).toString());

  static const int _startItem = 5960;
  static const int _newItem = 5961;
  static const int _openItem = 5962;
  static const int _licenceItem = 5963;
  static const int _newList = 5964;
  static const int _openList = 5965;
  static const int _recentItem = 5966;
  static const int _recentList = 5967;
  static const int _firstAddedItem = 5990;

  final WxRibbonArtProvider _art = WxRibbonMSOArtProvider();
  late final WxRibbonBackstage _backstage;
  WxFileDropField? _dropField;

  // the icons of the sidebar and the lists, made again for dark mode
  final List<void Function()> _iconMakers = <void Function()>[];
  String _iconForeground = '';

  // a program is starting: further clicks wait for it
  bool _busy = false;

  // ---- The backstage ----

  void _build() {
    final WxRibbonBackstage backstage = _backstage;
    void addItem(int id, String label, String icon, {WxWindow? page}) {
      final WxRibbonBackstageItem item = backstage.addItem(id, label, icon: wxArtBitmap(icon, 24), page: page);
      _iconMakers.add(() => item.icon = wxArtBitmap(icon, 24));
    }

    // Start: the welcome text
    addItem(_startItem, woTr('Start'), 'file.info', page: WxWelcomePanel(backstage));
    backstage.addSeparator();

    // New: a document of every program
    final WxRibbonBackstageList newList = WxRibbonBackstageList(backstage, id: _newList, title: woTr('New'));
    for (final WoAppKind kind in woAppKinds) {
      newList.addEntry(woTr(kind.title),
          subtitle: woTr(kind.subtitle), icon: wxArtBitmap(kind.icon, 32), data: (kind: kind, inTab: false));
      if (woOffersTabs) {
        newList.addEntry(woTr('{program} in a new tab', args: <String, String>{'program': woTr(kind.title)}),
            subtitle: woTr(kind.subtitle), icon: wxArtBitmap(kind.icon, 32), data: (kind: kind, inTab: true));
      }
      if (kind.newFromClipboard != null) {
        newList.addEntry(woTr('New from clipboard'),
            subtitle: woTr('The picture on the clipboard, in {program}',
                args: <String, String>{'program': woTr(kind.title)}),
            icon: wxArtBitmap('file.from_clipboard', 32),
            data: (clipboardOf: kind));
      }
    }
    // greyed if there is no picture: looked up when the page is shown, and when the user comes back from
    // another program
    void showClipboard() {
      final bool hasPicture = woClipboardMayHavePicture();
      for (final WxRibbonBackstageListEntry entry in newList.getEntries()) {
        if (entry.data case (clipboardOf: final WoAppKind _)) entry.enabled = hasPicture;
      }
      newList.refresh();
    }

    showClipboard();
    bindRibbonBackstageItemClickedEvent((_) => showClipboard(), _newItem);
    bindActivateEvent((WxActivateEvent event) {
      event.skip();
      if (event.getActive()) showClipboard();
    });
    _iconMakers.add(() {
      for (final WxRibbonBackstageListEntry entry in newList.getEntries()) {
        if (entry.data case (kind: final WoAppKind kind, inTab: _)) {
          entry.icon = wxArtBitmap(kind.icon, 32);
        } else {
          entry.icon = wxArtBitmap('file.from_clipboard', 32);
        }
      }
      newList.refresh();
    });
    newList.bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
      final int index = event.getIndex();
      final List<WxRibbonBackstageListEntry> entries = newList.getEntries();
      if (index < 0 || index >= entries.length) return;
      if (entries[index].data case (kind: final WoAppKind kind, inTab: final bool inTab)) {
        if (inTab) {
          wxLaunchDefaultBrowser(kind.newTabPage().toString());
        } else {
          _start(kind.newDocument);
        }
      } else if (entries[index].data case (clipboardOf: final WoAppKind kind)) {
        _start(() async {
          if (!await kind.newFromClipboard!()) throw const _EmptyClipboard();
        });
      }
    }, _newList);
    addItem(_newItem, woTr('New'), 'file.new', page: newList);

    // Open: the file chooser of the system, or other places
    final WxRibbonBackstageList openList = WxRibbonBackstageList(backstage, id: _openList, title: woTr('Open'));
    openList.addEntry(woTr('Browse'),
        subtitle: wxIsWeb() ? woTr('A file on this device') : woTr('A file on this computer'),
        icon: wxArtBitmap('file.open', 32));
    openList.addEntry(woTr('Open from other places'),
        subtitle: wxIsWeb()
            ? woTr('The storage of this browser, or a cloud service')
            : woTr('The documents folder, or a cloud service'),
        icon: wxArtBitmap('file.open', 32));
    if (woOffersTabs) {
      openList.addEntry(woTr('Open in a new tab'),
          subtitle: woTr('The file is chosen in the new tab'), icon: wxArtBitmap('file.open', 32));
    }
    _iconMakers.add(() {
      for (final WxRibbonBackstageListEntry entry in openList.getEntries()) {
        entry.icon = wxArtBitmap('file.open', 32);
      }
      openList.refresh();
    });
    openList.bindRibbonBackstageListClickedEvent(
        (WxRibbonBackstageEvent event) => switch (event.getIndex()) {
              0 => _open(otherPlaces: false),
              1 => _open(otherPlaces: true),
              2 => openInNewTab(),
              _ => null,
            },
        _openList);
    addItem(_openItem, woTr('Open'), 'file.open', page: openList);

    // Recent: read again when it is chosen, since other instances add to it
    final WxRecentList recent = WxRecentList(backstage, _recentList,
        extensions: <String>[for (final WoAppKind kind in woAppKinds) ...kind.extensions],
        onChosen: (String path) => unawaited(woOpenRecent(this, path, _openFile)));
    _iconMakers.add(recent.showFiles);
    woRecentFiles.addListener(() {
      if (!isBeingDeleted()) recent.showFiles();
    });
    addItem(_recentItem, woTr('Open recent'), 'file.recent', page: recent);
    bindRibbonBackstageItemClickedEvent((_) => unawaited(woRecentFiles.load()), _recentItem);

    // what the app adds
    if (woStartPages.isNotEmpty) backstage.addSeparator();
    for (final (int i, WoStartPage added) in woStartPages.indexed) {
      final WxWindow page = added.build(backstage);
      addItem(_firstAddedItem + i, woTr(added.title), added.icon, page: page);
      bindRibbonBackstageItemClickedEvent((_) => added.onChosen?.call(page), _firstAddedItem + i);
    }

    backstage.addSeparator();
    addItem(_licenceItem, woTr('Licence and contributors'), 'file.info');
    bindRibbonBackstageItemClickedEvent((_) => woShowLicence(this), _licenceItem);
    _iconForeground = wxArtForeground();
  }

  // The field for dropped files, at the bottom of the sidebar.
  void _addDropField() {
    if (!WxFileDropField.isSupported) {
      return;
    }
    final WxWindow sidebar = _backstage.getSidebar();
    _dropField = WxFileDropField(sidebar, art: _art, onFile: _openDropped);
    sidebar.bindSizeEvent((WxSizeEvent event) {
      _placeDropField();
      event.skip();
    });
    _placeDropField();
  }

  // Not in touch mode, where no file can be dragged and the sidebar is in
  // the drawer, nor where it would cover the items in a low window.
  void _placeDropField() {
    final WxWindow sidebar = _backstage.getSidebar();
    final WxSize size = sidebar.getClientSize();
    final int margin = fromDIP(14);
    // (in a browser the text above the field has more lines)
    final int height = fromDIP(wxIsWeb() ? 200 : 150);
    final int itemsEnd = fromDIP(250 + (woStartPages.isEmpty ? 0 : 14 + 40 * woStartPages.length));
    final int y = size.height - height - margin;
    final bool shown = !wxTheApp.isTouch() && y >= itemsEnd && size.width > 2 * margin;
    _dropField?.show(show: shown);
    if (shown) {
      _dropField?.setPositionAndSize(margin, y, size.width - 2 * margin, height);
    }
  }

  void _onSysColourChanged(WxSysColourChangedEvent event) {
    event.skip();
    // (also sent when the touch mode changes)
    _placeDropField();
    _dropField?.refresh();
    final String foreground = wxArtForeground();
    if (foreground == _iconForeground) {
      return;
    }
    _iconForeground = foreground;
    for (final void Function() make in _iconMakers) {
      make();
    }
    _backstage.getSidebar().refresh();
  }

  // ---- Starting a program ----

  Future<void> _start(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    _busy = true;
    // wxDart Native goes on after an await only with the next event, and there
    // may be none: this is one
    Timer.run(() {});
    try {
      await action();
    } on _EmptyClipboard {
      _busy = false;
      WxMessageDialog(this, woTr('The clipboard has no picture.'), caption: 'WxOffice', style: wxOK | wxICON_INFORMATION)
          .showModal((int ret, Object? _) {});
      return;
    } on Object catch (e) {
      _busy = false;
      show(); // hidden after openAtStart
      final WxMessageDialog dialog =
          WxMessageDialog(this, woTr('The file could not be opened.'), caption: 'WxOffice', style: wxOK | wxICON_ERROR);
      dialog.setExtendedMessage('$e');
      dialog.showModal((int ret, Object? _) {});
      return;
    }
    _programShown();
  }

  /// Tells the start page that a program has shown its window by itself, not
  /// started from here.
  static void programShown() => _instance?._programShown();

  // A program has shown its window: the start page stays behind it, or goes
  // where there is only one window.
  void _programShown() {
    _busy = false;
    if (woWindowModel != WoWindowModel.windows) hide();
  }

  void _open({required bool otherPlaces}) {
    if (_busy) {
      return;
    }
    final List<String> patterns = <String>[
      for (final WoAppKind kind in woAppKinds)
        for (final String extension in kind.extensions) '*.$extension',
    ];
    final String all = patterns.join(';');
    final StringBuffer wildcard = StringBuffer('${woTr('All documents')} ($all)|$all');
    for (final WoAppKind kind in woAppKinds) {
      final String own = <String>[for (final String extension in kind.extensions) '*.$extension'].join(';');
      wildcard.write('|${woTr(kind.fileTypes)} ($own)|$own');
    }
    if (otherPlaces) {
      final WxFileStoreDialog dialog = WxFileStoreDialog(this, woTr('Open'), wildcard: wildcard.toString());
      dialog.showModal((int ret, Object? _) {
        final WxFileStoreFile? file = dialog.getFile();
        if (ret == wxID_OK && file != null) {
          _openFile(file);
        }
      });
      return;
    }
    final WxFileDialog dialog = WxFileDialog(this, woTr('Open'),
        defaultWildCard: wildcard.toString(), style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      // taken in the callback: wxDart Native destroys the dialog after it
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file != null) {
        _openFile(file);
      }
    });
  }

  // In a browser in a new tab, if it opens one.
  Future<void> _openDropped(WxFileStoreFile file) async {
    if (woOffersTabs && woAppKinds.any((WoAppKind kind) => kind.opens(file.name)) && await woOpenFileInNewTab(file)) {
      return;
    }
    _openFile(file);
  }

  void _openFile(WxFileStoreFile file) {
    if (_busy) {
      return;
    }
    for (final WoAppKind kind in woAppKinds) {
      if (kind.opens(file.name)) {
        _start(() => kind.openFile(file));
        return;
      }
    }
    final WxMessageDialog error = WxMessageDialog(
        this, woTr('{name} is not a file of WxOffice.', args: <String, String>{'name': file.name}),
        caption: 'WxOffice', style: wxOK | wxICON_ERROR);
    error.showModal((int ret, Object? _) {});
  }

  /// Whether the start page was closed while documents are open, and nothing
  /// else has happened since (see [woIsQuitting]).
  static bool get wasJustClosed => _justClosed;
  static bool _justClosed = false;

  // Closing the start page ends the application when no document is open;
  // otherwise it is only hidden.
  void _onClose(WxCloseEvent event) {
    if (event.canVeto() && woHasDocumentWindows) {
      if (isShown()) {
        // no veto: it would stop Quit on macOS here, see woIsQuitting
        hide();
        _justClosed = true;
        Timer.run(() => _justClosed = false);
        return;
      }
      event.veto(true);
      // Hidden, so not the close button: Quit (wxDart Native on macOS
      // closes all windows one after the other and stops at the first
      // veto, this one). The document windows close now (with changes
      // they ask); the application ends after the last of them.
      woQuitPending = true;
      woCloseDocumentWindows();
      return;
    }
    _instance = null;
    destroy();
  }
}

// There is nothing on the clipboard that the program could show.
class _EmptyClipboard implements Exception {
  const _EmptyClipboard();
}
