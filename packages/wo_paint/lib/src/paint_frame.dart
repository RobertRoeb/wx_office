// The main window of the paint program: one image at a time.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'paint_commands.dart';
import 'paint_state.dart';
import 'paint_view.dart';

/// One open image: its history (with the image) and the file it was read
/// from or last saved to.
class WoImageSession {
  /// A new image of [width] × [height] white pixels ("Image 1", ...).
  WoImageSession.blank(int width, int height) : this._(_nextNumber++, WoImage(width, height), null);

  /// An image read from [file].
  WoImageSession.opened(WoImage image, WxFileStoreFile file) : this._(null, image, file);

  /// An image recovered from a backup: not saved, under the new name
  /// [recoveredName].
  WoImageSession.recovered(WoImage image, String recoveredName) : this._(null, image, null, recoveredName: recoveredName);

  WoImageSession._(this.number, WoImage image, this.file, {this.recoveredName}) : history = WoImageHistory(image) {
    // (no state of the history is saved)
    if (recoveredName != null) history.markSaved(-1);
  }

  /// The name of a recovered image until it is saved, else null.
  final String? recoveredName;

  /// The backup of the changes that are not saved.
  late final WoBackup backup =
      WoBackup(kind: 'paint', name: () => name, save: () => history.image.writePng(), isModified: () => isModified);

  static int _nextNumber = 1;

  /// The number of a new image, in its name; null for an opened one.
  final int? number;

  /// The image and its undo history.
  final WoImageHistory history;

  /// The file the image was read from or last saved to; null if not saved.
  WxFileStoreFile? file;

  /// The file name, or "Image 1" for a new image.
  String get name => file?.name ?? recoveredName ?? woTr('Image {number}', args: <String, String>{'number': '$number'});

  /// The name proposed when the image is saved under a new name.
  String get fileName => file?.name ?? (name.toLowerCase().endsWith('.png') ? name : '$name.png');

  /// Whether it has changes that are not saved.
  bool get isModified => history.isModified;

  /// Whether this is a new image that was neither saved nor changed.
  bool get isUntouchedNew => file == null && !isModified;
}

/// The window of the paint program: ribbon (File opens the backstage with
/// New, Open, Save, Save as and Close), the image, and a status line with
/// messages, the pixel under the mouse and the size of the image.
///
/// New and Open follow the [woWindowModel] like the word processor: a new
/// window on the desktop, this window or a new browser tab in wxDart Web
/// (the query `app=paint` makes the app start with an image), in place of
/// the image in wxDart Flutter. When the last document window is closed, the start
/// page comes back.
class WxPaintFrame extends WxFrame with WoWindowGone implements WoPaintCommandHost {
  /// Creates a window with a new image of [width] × [height] pixels.
  WxPaintFrame({int width = defaultWidth, int height = defaultHeight})
      : this.withSession(WoImageSession.blank(width, height));

  /// Creates a window showing [session].
  WxPaintFrame.withSession(WoImageSession session)
      : _session = session,
        super(null, -1, '', size: const WxSize(1200, 800)) {
    woSetAppIcon(this);
    commands.addAll(woCreatePaintCommands(this));
    _view = WxPaintView(this, state, onPosition: _showPosition);
    // the ribbon after the view, so that the backstage is above it
    _ribbon = WxMainRibbon(this, commands, woPaintRibbonTabs(state),
        onError: showMessage, onClicked: (String command) => _view.setFocus());
    _buildBackstage();
    final WxPanel status = WxPanel(this, -1);
    _message = WxStaticText(status, -1, '');
    _position = WxStaticText(status, -1, '');
    _size = WxStaticText(status, -1, '');
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(_message, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    row.add(_position, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 16);
    row.add(_size, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 16);
    final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
    column.addSizer(row, flag: wxEXPAND | wxTOP | wxBOTTOM, border: 4);
    status.setSizer(column);

    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.add(_ribbon.bar, flag: wxEXPAND);
    sizer.add(_view, proportion: 1, flag: wxEXPAND);
    sizer.add(status, flag: wxEXPAND);
    setSizer(sizer);

    _ribbon.realize();
    // Web: no bar with a back arrow above the ribbon, File has Close
    enableBackHeader(enable: false);
    _showSession();
    bindCharHookEvent(_onCharHook);
    _openFrames.add(this);
    woDocumentWindowOpened(this);
    bindCloseWindowEvent(_onClose);
    layout();
    _view.setFocus();
  }

  /// The size of a new image.
  static const int defaultWidth = 1024;
  static const int defaultHeight = 768;

  /// The commands of this window.
  final WoCommandRegistry commands = WoCommandRegistry();

  @override
  final WoPaintState state = WoPaintState();

  WoImageSession _session;
  late final WxMainRibbon _ribbon;
  late final WxPaintView _view;
  late final WxStaticText _message;
  late final WxStaticText _position;
  late final WxStaticText _size;

  @override
  WoImageHistory get history => _session.history;

  // ---- The image shown ----

  void _setSession(WoImageSession session) {
    _session.history.removeListener(_onImageChanged);
    _session.backup.end();
    _session = session;
    _showSession();
  }

  void _showSession() {
    _session.history.addListener(_onImageChanged);
    _view.setHistory(_session.history);
    final WoImage image = _session.history.image;
    _size.setLabel(woTr('{width} × {height} px',
        args: <String, String>{'width': '${image.width}', 'height': '${image.height}'}));
    _showTitle();
    _ribbon.update();
    getSizer()?.layout();
  }

  // a dot shows changes that are not saved: on macOS in the close button
  void _showTitle() {
    final bool dot = _session.isModified && !(wxUsesNative() && wxIsMac());
    setTitle('${dot ? '• ' : ''}${_session.name} – wxoffice');
    indicateModified(_session.isModified);
  }

  void _onImageChanged(WoImageRect changed) {
    _session.backup.changed();
    _showTitle();
    _ribbon.update();
  }

  void _showPosition(WxPoint? pixel) {
    _position.setLabel(pixel == null ? '' : '${pixel.x}, ${pixel.y} px');
    getSizer()?.layout();
  }

  /// Shows [text] in the status line.
  void showMessage(String text) {
    _message.setLabel(text);
  }

  @override
  void stateChanged() => _ribbon.update();

  // ---- Backstage (File tab) ----

  static const List<(int, int)> _sizes = <(int, int)>[(1024, 768), (800, 600), (1920, 1080), (1240, 1754)];

  late final void Function() _showRecent;

  void _buildBackstage() {
    final WxRibbonBackstage backstage = WxRibbonBackstage(_ribbon.bar);
    int id = 5800;

    final int newListId = id++;
    final WxRibbonBackstageList newList = WxRibbonBackstageList(backstage, id: newListId, title: woTr('New image'));
    final List<void Function()> actions = <void Function()>[];
    void addNew(String title, int width, void Function() action) {
      newList.addEntry(title,
          subtitle: width == 1240 ? woTr('A4 at 150 dpi') : woTr('A white image'), icon: wxArtBitmap('paint.image', 32));
      actions.add(action);
    }

    for (final (int width, int height) in _sizes) {
      final String size =
          woTr('{width} × {height} pixels', args: <String, String>{'width': '$width', 'height': '$height'});
      if (woOffersTabs) {
        addNew(size, width, () => _replaceByNew(width, height));
        addNew(woTr('{program} in a new tab', args: <String, String>{'program': size}), width,
            () => wxLaunchDefaultBrowser(woPaintPage(width, height).toString()));
      } else {
        addNew(size, width, () => _newImage(width, height));
      }
    }
    _ribbon.addIconMaker(() {
      for (final WxRibbonBackstageListEntry entry in newList.getEntries()) {
        entry.icon = wxArtBitmap('paint.image', 32);
      }
      newList.refresh();
    });
    newList.bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
      final int index = event.getIndex();
      backstage.hideBackstage();
      if (index >= 0 && index < actions.length) actions[index]();
    }, newListId);

    // Open: a page only where there is a choice
    WxRibbonBackstageList? openList;
    if (woOffersTabs) {
      final int openListId = id++;
      final WxRibbonBackstageList list =
          openList = WxRibbonBackstageList(backstage, id: openListId, title: woTr('Open'));
      list.addEntry(woTr('Browse'), subtitle: woTr('A file on this device'), icon: wxArtBitmap('file.open', 32));
      list.addEntry(woTr('Open in a new tab'),
          subtitle: woTr('The file is chosen in the new tab'), icon: wxArtBitmap('file.open', 32));
      _ribbon.addIconMaker(() {
        for (final WxRibbonBackstageListEntry entry in list.getEntries()) {
          entry.icon = wxArtBitmap('file.open', 32);
        }
        list.refresh();
      });
      list.bindRibbonBackstageListClickedEvent((WxRibbonBackstageEvent event) {
        backstage.hideBackstage();
        commands.executeById(event.getIndex() == 1 ? 'file.open_in_tab' : 'file.open');
      }, openListId);
    }

    final WxRecentList recent = WxRecentList(backstage, id++,
        extensions: const <String>['png'],
        onChosen: (String path) => commands.executeById('file.open_recent', <String, Object?>{'path': path}));
    _ribbon.addIconMaker(recent.showFiles);
    woRecentFiles.addListener(_showRecent = recent.showFiles);
    backstage.bindRibbonBackstageOpenedEvent((_) => unawaited(woRecentFiles.load()), backstage.getId());

    void addCommand(String commandId, {WxWindow? page}) {
      final WoCommand<Object> command = commands.find(commandId)!;
      final int item = id++;
      backstage.addItem(item, woTr(command.label), icon: wxArtBitmap(command.icon ?? '', 24), page: page);
      if (page == null) {
        bindRibbonBackstageItemClickedEvent((_) => commands.executeById(commandId), item);
      }
    }

    final int backId = id++;
    backstage.addItem(backId, woTr('Back'), icon: wxArtBitmap('file.back', 24));
    bindRibbonBackstageItemClickedEvent((_) {}, backId);
    backstage.addSeparator();
    for (final String command in _backstageCommands) {
      if (command == 'file.save' || command == 'file.close') backstage.addSeparator();
      addCommand(command,
          page: switch (command) {
            'file.new' => newList,
            'file.open' => openList,
            'file.open_recent' => recent,
            _ => null,
          });
    }
    final List<(int, String)> icons = <(int, String)>[
      (backId, 'file.back'),
      for (int item = backId + 1; item < id; item++) (item, commands.find(_backstageCommands[item - backId - 1])?.icon ?? ''),
    ];
    _ribbon.addIconMaker(() {
      for (final (int item, String icon) in icons) {
        backstage.getItem(item)?.icon = wxArtBitmap(icon, 24);
      }
      backstage.refresh();
    });
    _ribbon.bar.setBackstage(backstage, label: woTr('File'));
  }

  // the commands of the sidebar of the backstage, in order
  static const List<String> _backstageCommands = <String>[
    'file.new',
    'file.open',
    'file.open_recent',
    'file.save',
    'file.save_as',
    'file.close',
  ];

  // ---- New, open, close ----

  @override
  void newImage() => _newImage(defaultWidth, defaultHeight);

  void _replaceByNew(int width, int height) =>
      _closeCurrentImage(() => _setSession(WoImageSession.blank(width, height)));

  void _newImage(int width, int height) {
    switch (woWindowModel) {
      case WoWindowModel.browserTabs:
        if (_session.isUntouchedNew) {
          _setSession(WoImageSession.blank(width, height));
          return;
        }
        wxLaunchDefaultBrowser(woPaintPage(width, height).toString());
      case WoWindowModel.single:
        _replaceByNew(width, height);
      case WoWindowModel.windows:
        WxPaintFrame(width: width, height: height).show();
    }
  }

  static const String _wildcard = 'PNG images (*.png)|*.png';

  @override
  void openImage() {
    final WxFileDialog dialog =
        WxFileDialog(this, woTr('Open image'), defaultWildCard: _wildcard, style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      // taken in the callback: wxDart Native destroys the dialog after it
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file != null) {
        _readImage(file);
      }
    });
  }

  @override
  void openRecent(String path) => unawaited(woOpenRecent(this, path, _readImage));

  @override
  void openInNewTab() => woOffersTabs ? WxStartFrame.openInNewTab() : openImage();

  Future<void> _readImage(WxFileStoreFile file) async {
    showMessage(woTr('Opening {name} ...', args: <String, String>{'name': file.name}));
    final WoImage image;
    try {
      image = WoImage.readPng(await file.read());
    } on Object catch (e) {
      showMessage('');
      _showError(woTr('{name} could not be opened.', args: <String, String>{'name': file.name}), e);
      return;
    }
    final WoImageSession session = WoImageSession.opened(image, file);
    if (_session.isUntouchedNew) {
      _setSession(session);
    } else {
      switch (woWindowModel) {
        case WoWindowModel.windows:
          WxPaintFrame.withSession(session).show();
        case WoWindowModel.browserTabs:
        case WoWindowModel.single:
          _closeCurrentImage(() => _setSession(session));
      }
    }
    unawaited(woRecentFiles.add(file));
    showMessage(woTr('Opened {name}', args: <String, String>{'name': file.name}));
  }

  /// Reads the PNG image [file] and shows it in a new window (for the start
  /// page); completes with an error if it cannot be read.
  static Future<void> openFile(WxFileStoreFile file) async {
    final WoImage image = WoImage.readPng(await file.read());
    WxPaintFrame.withSession(WoImageSession.opened(image, file)).show();
    unawaited(woRecentFiles.add(file));
  }

  /// Shows an image recovered after a crash in a new window; completes with an
  /// error if it cannot be read.
  static Future<void> openRecovered(WoRecovered recovered) async {
    final WoImageSession session =
        WoImageSession.recovered(WoImage.readPng(await recovered.read()), recovered.newName);
    WxPaintFrame.withSession(session).show();
    await session.backup.takeOver(recovered);
  }

  @override
  void closeImage() => close();

  // ---- Saving ----

  @override
  void saveImage() => _save();

  @override
  void saveImageAs() => _save(askForFile: true);

  /// Saves the image into its file, or into one the user chooses; true
  /// once it is written.
  Future<bool> _save({bool askForFile = false}) async {
    final WoImageSession session = _session;
    final WxFileStoreFile? known = askForFile ? null : session.file;
    if (known != null) {
      return _write(session, known);
    }
    final Completer<WxFileStoreFile?> chosen = Completer<WxFileStoreFile?>();
    final WxFileDialog dialog = WxFileDialog(this, woTr('Save image'),
        defaultFile: session.fileName, defaultWildCard: _wildcard, style: wxFD_SAVE | wxFD_OVERWRITE_PROMPT);
    dialog.showModal((int ret, Object? _) {
      chosen.complete(ret == wxID_OK ? dialog.getStoreFile() : null);
    });
    final WxFileStoreFile? file = await chosen.future;
    if (file == null) {
      return false;
    }
    final WxFileStoreFile named =
        file.name.toLowerCase().endsWith('.png') ? file : WxFileStoreFile(file.store, '${file.path}.png');
    return _write(session, named, newFile: true);
  }

  Future<bool> _write(WoImageSession session, WxFileStoreFile file, {bool newFile = false}) async {
    showMessage(woTr('Saving {name} ...', args: <String, String>{'name': file.name}));
    final int savePoint = session.history.savePoint;
    try {
      await file.write(session.history.image.writePng());
    } on Object catch (e) {
      showMessage('');
      _showError(woTr('{name} could not be saved.', args: <String, String>{'name': file.name}), e);
      return false;
    }
    if (newFile) {
      session.file = file;
      unawaited(woRecentFiles.add(file));
    }
    session.history.markSaved(savePoint);
    showMessage(woTr('Saved {name}', args: <String, String>{'name': file.name}));
    await woNoticeBrowserStorage(this, file.store);
    return true;
  }

  void _showError(String message, Object error) {
    final WxMessageDialog dialog = WxMessageDialog(this, message, caption: 'wxoffice', style: wxOK | wxICON_ERROR);
    dialog.setExtendedMessage('$error');
    dialog.showModal((int ret, Object? _) {});
  }

  // ---- Closing ----

  /// Ends the work with the image, then calls [then]: at once if it has no
  /// unsaved changes, otherwise after Save or Don't save.
  void _closeCurrentImage(void Function() then) {
    final WoImageSession session = _session;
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
        caption: 'wxoffice', style: wxYES_NO | wxCANCEL | wxICON_WARNING);
    dialog.setExtendedMessage(woTr("Your changes will be lost if you don't save them."));
    dialog.setYesNoCancelLabels(woTr('Save'), woTr("Don't save"), woTr('Cancel'));
    dialog.showModal((int ret, Object? _) {
      _askingToSave = false;
      if (ret == wxID_YES) {
        _save().then((bool saved) {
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

  bool _askingToSave = false;

  /// The paint windows that are open.
  static final List<WxPaintFrame> _openFrames = <WxPaintFrame>[];

  /// The end of the session (see `WxMainFrame.onQueryEndSession`): vetoed
  /// while an image has unsaved changes; its window then asks.
  static void onQueryEndSession(WxCloseEvent event) {
    final List<WxPaintFrame> modified = <WxPaintFrame>[
      for (final WxPaintFrame frame in _openFrames)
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
    for (final WxPaintFrame frame in List<WxPaintFrame>.of(_openFrames)) {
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
    event.veto(true);
    if (woIsQuitting()) return;
    _closeCurrentImage(_destroyFrame);
  }

  // (the start page comes back after the last document window, before
  // this one goes)
  void _destroyFrame() {
    _session.backup.end();
    _session.history.removeListener(_onImageChanged);
    _openFrames.remove(this);
    woRecentFiles.removeListener(_showRecent);
    woDocumentWindowClosed(this);
    destroy();
  }

  // ---- Keyboard ----

  void _onCharHook(WxKeyEvent event) {
    final int code = event.getKeyCode();
    if (!((code >= 65 && code <= 90) || (code >= 48 && code <= 57))) {
      event.skip();
      return;
    }
    final WoShortcut shortcut =
        WoShortcut(String.fromCharCode(code), primary: event.cmdDown(), shift: event.shiftDown(), alt: event.altDown());
    final WoCommand<Object>? command = commands.findByShortcut(shortcut);
    final Object? target = event.getEventObject();
    if (command == null || target is WxComboBox || target is WxTextCtrl) {
      event.skip();
      return;
    }
    commands.executeById(command.id);
  }
}

/// The address of a browser tab that starts with a new image of [width] ×
/// [height] pixels (wxDart Web).
Uri woPaintPage(int width, int height) => Uri.base.replace(queryParameters: <String, String>{
      'app': 'paint',
      'size': '${width}x$height',
    });

/// The size that the address of this browser tab asks for (see
/// [woPaintPage]), or null.
(int, int)? woPaintPageSize() {
  final RegExpMatch? match = RegExp(r'^(\d{1,5})x(\d{1,5})$').firstMatch(Uri.base.queryParameters['size'] ?? '');
  if (match == null) {
    return null;
  }
  final int width = int.parse(match.group(1)!);
  final int height = int.parse(match.group(2)!);
  return width > 0 && height > 0 ? (width, height) : null;
}
