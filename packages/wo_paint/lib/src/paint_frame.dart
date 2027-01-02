// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The main window of the paint program: one image at a time.

import 'dart:async';
import 'dart:typed_data';

import 'package:wo_automation/image.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'filters.dart';
import 'image_files.dart';
import 'paint_commands.dart';
import 'paint_state.dart';
import 'paint_view.dart';
import 'program_commands.dart';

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

  /// A new image that is not empty: it counts as not saved.
  WoImageSession.created(WoImage image) : this._(_nextNumber++, image, null, isSaved: false);

  /// The image of a document: it is saved into it.
  WoImageSession.embedded(WoImage image, WoEmbeddedImage embedded) : this._(null, image, null, embedded: embedded);

  WoImageSession._(this.number, WoImage image, this.file, {this.recoveredName, this.embedded, bool isSaved = true})
      : history = WoImageHistory(image) {
    // (no state of the history is saved)
    if (recoveredName != null || !isSaved) history.markSaved(-1);
  }

  /// Where the image is if it is in a document, else null.
  final WoEmbeddedImage? embedded;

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
  String get name =>
      embedded?.name ??
      file?.name ??
      recoveredName ??
      woTr('Image {number}', args: <String, String>{'number': '$number'});

  /// The name proposed when the image is saved under a new name.
  String get fileName => embedded != null
      ? '${woTr('Picture')}.png'
      : file?.name ?? (name.toLowerCase().endsWith('.png') ? name : '$name.png');

  /// Whether it has changes that are not saved.
  bool get isModified => history.isModified;

  /// Whether this is a new image that was neither saved nor changed.
  bool get isUntouchedNew => file == null && embedded == null && !isModified;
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
///
/// With an image of a document ([openEmbedded]) Save puts it back there, Save
/// as writes a copy, and New and Open are missing. On top of the window with
/// the document where only one can be seen.
class WxPaintFrame extends WxFrame
    with WoWindowGone
    implements WoPaintCommandHost, WoImageEditor, WoImageHost, WoImageFileHost, WoAgentImageWindow {
  /// Creates a window with a new image of [width] × [height] pixels.
  WxPaintFrame({int width = defaultWidth, int height = defaultHeight})
      : this.withSession(WoImageSession.blank(width, height));

  /// Creates a window showing [session].
  WxPaintFrame.withSession(WoImageSession session)
      : _session = session,
        super(null, -1, '', size: const WxSize(1200, 800)) {
    woSetAppIcon(this);
    woSetMacMenuBar(this, commands);
    commands
      ..addAll(woCreatePaintCommands(this))
      ..addAll(woImageCommands(this))
      ..addAll(woImageFileCommands(this));
    _view = WxPaintView(this, state, onPosition: _showPosition, onSelection: _onSelection);
    // the ribbon after the view, so that the backstage is above it
    _ribbon = WxMainRibbon(this, commands, woPaintRibbonTabs(state, isEmbedded: isEmbedded),
        onError: showMessage, onClicked: (String command) => _view.setFocus());
    _buildBackstage();
    final WxPanel status = WxPanel(this, -1);
    // where agents are possible: what they may do, a click changes it
    _agents = WxButton(status, _agentsId, '', style: wxBORDER_NONE | wxBU_EXACTFIT);
    _agents.setToolTip(woTr('AI agents'));
    _agents.bindButtonEvent((_) => _showAgentMenu(status), _agentsId);
    _agents.show(show: woAgentGate != null);
    _message = WxStaticText(status, -1, '');
    _position = WxStaticText(status, -1, '');
    _size = WxStaticText(status, -1, '');
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(_agents, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    row.add(_message, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    row.add(_position, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 16);
    row.add(_size, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 16);
    final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
    column.addSizer(row, flag: wxEXPAND | wxTOP | wxBOTTOM, border: 4);
    status.setSizer(column);

    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    sizer.add(_ribbon.bar, flag: wxEXPAND);
    sizer.add(_view, proportion: 1, flag: wxEXPAND);
    for (final WoFilterKind kind in woFilterKinds) {
      late final WxFilterPanel panel;
      panel = WxFilterPanel(this, kind,
          onChanged: () => _view.showFilter(panel.filter), onDone: (bool ok) => _endFilter(apply: ok));
      _filterPanels[kind] = panel;
      sizer.add(panel, flag: wxEXPAND);
    }
    sizer.add(status, flag: wxEXPAND);
    setSizer(sizer);

    bindSizeEvent((WxSizeEvent event) {
      if (_openFilter?.arrangeFor(getClientSize().x) ?? false) layout();
      event.skip();
    });
    _ribbon.realize();
    // Web: no bar with a back arrow above the ribbon, File has Close
    enableBackHeader(enable: false);
    _showSession();
    bindCharHookEvent(_onCharHook);
    _openFrames.add(this);
    woDocumentWindowOpened(this, file: () => _session.file);
    bindCloseWindowEvent(_onClose);
    woAgentGate?.addListener(_showAgentState);
    _showAgentState();
    layout();
    _view.setFocus();
  }

  /// The size of a new image.
  static const int defaultWidth = 1024;
  static const int defaultHeight = 768;

  /// The commands of this window, also for agents.
  @override
  final WoCommandRegistry commands = WoCommandRegistry();

  @override
  final WoPaintState state = WoPaintState();

  WoImageSession _session;
  late final WxMainRibbon _ribbon;
  late final WxPaintView _view;
  late final WxButton _agents;
  late final WxStaticText _message;
  late final WxStaticText _position;
  late final WxStaticText _size;

  @override
  WoImageHistory get history => _session.history;

  @override
  bool get isEmbedded => _session.embedded != null;

  // ---- The image shown ----

  void _setSession(WoImageSession session) {
    _endFilter(apply: false);
    _session.history.removeListener(_onImageChanged);
    _session.backup.end();
    _session = session;
    _showSession();
  }

  void _showSession() {
    _session.history.addListener(_onImageChanged);
    _view.setHistory(_session.history);
    // (an image with transparent places: more of them)
    state.background = _session.history.image.hasTransparency ? WoPaintState.transparent : '#ffffff';
    _showSize();
    _showTitle();
    _ribbon.update();
    getSizer()?.layout();
  }

  // the size of the selected part, else that of the image
  void _showSize() {
    final WoImage image = _session.history.image;
    final WoImageRect shown = _view.selection ?? image.bounds;
    final Map<String, String> size = <String, String>{'width': '${shown.width}', 'height': '${shown.height}'};
    final String text = _view.selection == null
        ? woTr('{width} × {height} px', args: size)
        : woTr('Selected: {width} × {height} px', args: size);
    if (text == _size.getLabel()) return;
    _size.setLabel(text);
    getSizer()?.layout();
  }

  void _onSelection() {
    _showSize();
    _ribbon.update();
  }

  void _showTitle() => woShowDocumentTitle(this, _session.name, isModified: _session.isModified);

  void _onImageChanged(WoImageRect changed) {
    // (while a line is drawn by hand: the rest when it is done)
    if (_session.history.isPreview) return;
    _session.backup.changed();
    _showSize();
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
  void stateChanged() {
    _view.updateTolerance();
    _ribbon.update();
    _view.refresh();
  }

  @override
  void chooseColour({required bool background}) {
    final WoColour old = background ? state.woBackground : state.woColour;
    // (the dialog knows no transparent colour: white instead)
    final WxColour shown = old.alpha == 0 ? WxColour(255, 255, 255) : WxColour(old.red, old.green, old.blue);
    final WxColourDialog dialog =
        WxColourDialog(this, title: background ? woTr('Background colour') : woTr('Colour'), colour: shown);
    dialog.showModal((int ret, Object? _) {
      if (ret != wxID_OK || isBeingDeleted()) return;
      final String colour = dialog.getColour().getAsString(flags: wxC2S_HTML_SYNTAX);
      commands.executeById(background ? 'paint.background' : 'paint.colour', <String, Object?>{'colour': colour});
      _view.setFocus();
    });
  }

  // ---- Agents ----

  static const int _agentsId = 5790;
  static const int _agentMenuId = 5791;

  @override
  final int agentNumber = woNextAgentNumber();

  @override
  String get agentTitle => _session.name;

  @override
  Uint8List get agentImage => history.image.writePng();

  @override
  Map<String, Object?> get imageInfo => <String, Object?>{
        'name': _session.name,
        if (_session.file case final WxFileStoreFile file) 'location': '${file.store.getName()}${file.path}',
        if (isEmbedded) 'inDocument': true,
      };

  @override
  Future<Uint8List> readPictureFile(WoParamReader p) => woReadFileFor(p);

  @override
  Future<WoImage> decode(Uint8List bytes) => woReadImage(bytes);

  @override
  WxFileStoreFile? get currentFile => _session.file;

  @override
  Future<void> saveForProgram(WxFileStoreFile file) async {
    await _writeFile(_session, file, newFile: true);
    if (!isBeingDeleted()) showMessage(woTr('Saved {name}', args: <String, String>{'name': file.name}));
  }

  /// Shows a new image in a window for an agent. Throws a
  /// [WoCommandException] where only one document can be shown and there is one.
  static WxPaintFrame createForAgent(int width, int height) {
    if (woWindowModel != WoWindowModel.windows && woHasDocumentWindows) {
      throw const WoCommandException(
          'WxOffice shows one document at a time here, and one is open: ask the user to close it', WoCommandError.failed);
    }
    final WxPaintFrame frame = WxPaintFrame(width: width, height: height)..show();
    WxStartFrame.programShown();
    return frame;
  }

  @override
  WoAccess? get agentAccess => woAgentGate?.accessOf(this);

  @override
  void setAgentAccess(WoAccess? access) => unawaited(_setAgentAccess(access));

  Future<void> _setAgentAccess(WoAccess? access) async {
    try {
      await woAgentGate?.setAccessOf(this, access);
    } on Object catch (e) {
      if (!isBeingDeleted()) showMessage(woTr('AI agents cannot connect: {error}', args: <String, String>{'error': '$e'}));
    }
  }

  void _showAgentState() {
    _agents.setLabel(switch (agentAccess) {
      null => woTr('AI agents: off'),
      WoAccess.read => woTr('AI agents: read'),
      WoAccess.edit => woTr('AI agents: read and change'),
      WoAccess.files => woTr('AI agents: documents and files'),
    });
    _agents.invalidateBestSize();
    _agents.getParent()?.layout();
  }

  void _showAgentMenu(WxWindow status) {
    final WxMenu menu = WxMenu();
    int id = _agentMenuId;
    for (final String name in <String>['file.agents_off', 'file.agents_read', 'file.agents_edit']) {
      final WoCommand<Object> command = commands.find(name)!;
      final int item = id++;
      menu.appendCheckItem(item, woTr(command.label)).check(command.isChecked);
      menu.bindMenuEvent((_) => commands.executeById(name), item);
    }
    final WxPoint place = _agents.getPosition();
    status.popupMenu(menu, pos: WxPoint(place.x, place.y + _agents.getSize().y));
  }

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

    final WxRibbonBackstageListEntry fromClipboard = WxRibbonBackstageListEntry(woTr('From clipboard'),
        subtitle: woTr('The picture on the clipboard'), icon: wxArtBitmap('file.from_clipboard', 32));
    newList.setEntries(<WxRibbonBackstageListEntry>[fromClipboard]);
    // greyed if there is no picture
    void showClipboard() {
      fromClipboard.enabled = woClipboardMayHavePicture();
      newList.refresh();
    }

    bindActivateEvent((WxActivateEvent event) {
      event.skip();
      if (event.getActive() && backstage.isShown()) showClipboard();
    });
    actions.add(() => commands.executeById('file.new_from_clipboard'));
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
        entry.icon = wxArtBitmap(identical(entry, fromClipboard) ? 'file.from_clipboard' : 'paint.image', 32);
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
    backstage.bindRibbonBackstageOpenedEvent((_) {
      showClipboard();
      unawaited(woRecentFiles.load());
    }, backstage.getId());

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
    final List<String> shown = isEmbedded ? _embeddedCommands : _backstageCommands;
    for (final String command in shown) {
      if (command == 'file.save' && !isEmbedded || command == 'file.close') backstage.addSeparator();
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
      for (int item = backId + 1; item < id; item++) (item, commands.find(shown[item - backId - 1])?.icon ?? ''),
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
  static const List<String> _embeddedCommands = <String>['file.save', 'file.save_as', 'file.close'];

  // ---- New, open, close ----

  @override
  void newImage() => _newImage(defaultWidth, defaultHeight);

  @override
  void newFromClipboard() => _takeClipboard((WoImage image) => _showOpened(WoImageSession.created(image)));

  // Shows [session] here if nothing would be lost, else in a new window, or
  // where there is only one after asking whether to save.
  void _showOpened(WoImageSession session) {
    if (_session.isUntouchedNew) {
      _setSession(session);
      return;
    }
    switch (woWindowModel) {
      case WoWindowModel.windows:
        WxPaintFrame.withSession(session).show();
      case WoWindowModel.browserTabs:
      case WoWindowModel.single:
        _closeCurrentImage(() => _setSession(session));
    }
  }

  // ---- Selection and clipboard ----

  @override
  bool get hasSelection => _view.selection != null;

  @override
  void selectAll() {
    state.tool = WoPaintTool.select;
    _view.select(_session.history.image.bounds);
    stateChanged();
  }

  @override
  void deselect() => _view.select(null);

  @override
  void deleteSelection() => _view.deleteSelection();

  @override
  void crop() => _view.crop();

  // ---- Filters ----

  final Map<WoFilterKind, WxFilterPanel> _filterPanels = <WoFilterKind, WxFilterPanel>{};
  WxFilterPanel? _openFilter;

  @override
  bool isChoosingFilter(WoFilterKind kind) => _openFilter?.kind == kind;

  @override
  void applyFilter(WoImageFilter filter) => _view.applyFilter(filter);

  // (the button of the filter that is set now closes its panel)
  @override
  void chooseFilter(WoFilterKind kind) {
    final bool isOpen = isChoosingFilter(kind);
    _endFilter(apply: false);
    if (isOpen) return;
    final WxFilterPanel panel = _openFilter = _filterPanels[kind]!;
    panel.arrangeFor(getClientSize().x);
    panel.open();
    layout();
    _view.showFilter(panel.filter);
    _ribbon.update();
  }

  // Closes the panel of the filter that is set, with [apply] after applying it.
  void _endFilter({required bool apply}) {
    final WxFilterPanel? panel = _openFilter;
    if (panel == null) return;
    _openFilter = null;
    panel.hidePanel();
    _view.showFilter(null);
    layout();
    if (apply) {
      commands.executeById('filter.${panel.kind.name}', WoFilterCodec(panel.kind).encode(panel.values));
    }
    _ribbon.update();
    _view.setFocus();
  }

  @override
  void copy() => _copyImage(_view.selectedImage ?? history.image);

  @override
  void cut() {
    final WoImage? part = _view.selectedImage;
    if (part != null && _copyImage(part)) _view.deleteSelection();
  }

  bool _copyImage(WoImage part) {
    final WxBitmap bitmap = WxBitmap.fromImage(WxImage.fromRGBA(part.width, part.height, part.pixels));
    // at once where that is possible: browsers allow it only in the event of
    // the key or the click
    if (bitmap.isOk()) return _putOnClipboard(part, bitmap);
    // wxDart Flutter: a little later
    bitmap.waitUntilOk().then((_) => _putOnClipboard(part, bitmap));
    return true;
  }

  bool _putOnClipboard(WoImage part, WxBitmap bitmap) {
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return false;
    final bool ok = clipboard.setData(woImageDataObject(part, bitmap));
    clipboard.close();
    if (!ok && !isBeingDeleted()) showMessage(woTr('The picture could not be copied.'));
    return ok;
  }

  @override
  void paste() => _takeClipboard((WoImage image) {
        state.tool = WoPaintTool.select;
        _view.place(image);
        stateChanged();
      });

  // The clipboard is open until it has been read (all windows): a second
  // paste meanwhile is left out.
  static bool _isPasting = false;

  Future<void> _takeClipboard(void Function(WoImage image) use) async {
    if (_isPasting) return;
    final WoImageSession session = _session;
    final WoImage? image = await _readClipboard();
    if (isBeingDeleted() || !identical(session, _session)) return;
    if (image == null) {
      showMessage(woTr('The clipboard has no picture.'));
      return;
    }
    showMessage('');
    use(image);
  }

  // The image on the clipboard, null if there is none.
  static Future<WoImage?> _readClipboard() async {
    if (_isPasting) return null;
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return null;
    _isPasting = true;
    try {
      return await woClipboardImage(clipboard);
    } on WoImageException {
      return null;
    } finally {
      clipboard.close();
      _isPasting = false;
    }
  }

  /// Shows the image on the clipboard as a new one in a new window (for the
  /// start page); completes with false if there is none.
  static Future<bool> showClipboard() async {
    final WoImage? image = await _readClipboard();
    if (image == null) return false;
    WxPaintFrame.withSession(WoImageSession.created(image)).show();
    return true;
  }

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
    if (await woShowOpenFile(file) || isBeingDeleted()) return;
    showMessage(woTr('Opening {name} ...', args: <String, String>{'name': file.name}));
    final WoImage image;
    try {
      image = WoImage.readPng(await file.read());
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
    _showOpened(WoImageSession.opened(image, file));
    unawaited(woRecentFiles.add(file));
    showMessage(woTr('Opened {name}', args: <String, String>{'name': file.name}));
  }

  /// Reads the PNG image [file] and shows it in a new window (for the start
  /// page); completes with an error if it cannot be read.
  static Future<void> openFile(WxFileStoreFile file) async {
    if (await woShowOpenFile(file)) return;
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

  /// Shows the image of a document in a new window; completes with an error if
  /// it cannot be read.
  static Future<WoImageEditor> openEmbedded(WoEmbeddedImage embedded) async {
    final ({int quarterTurns, bool flipHorizontal, bool flipVertical}) shown = embedded.shown;
    WoImage image = await woReadImage(embedded.bytes);
    if (shown.flipHorizontal || shown.flipVertical) {
      image = image.mirrored(horizontal: shown.flipHorizontal, vertical: shown.flipVertical);
    }
    if (shown.quarterTurns != 0) image = image.turned(shown.quarterTurns);
    return WxPaintFrame.withSession(WoImageSession.embedded(image, embedded))..show();
  }

  @override
  void closeImage() => close();

  @override
  void saveAndClose() {
    _save().then((bool saved) {
      if (saved && !isBeingDeleted()) close();
    });
  }

  // ---- WoImageEditor ----

  @override
  void showEditor() {
    raise();
    _view.setFocus();
  }

  // to be called when the window goes
  final List<void Function()> _whenClosed = <void Function()>[];

  @override
  void finish(void Function() then) {
    // (asked again while the question whether to save is shown)
    if (_whenClosed.isEmpty) _whenClosed.add(then);
    showEditor();
    close();
  }

  // The user cancelled the question whether to save, or saving failed.
  void _staysOpen() {
    _whenClosed.clear();
    woQuitCancelled();
  }

  // ---- Saving ----

  @override
  void saveImage() => _save();

  @override
  void saveImageAs() => _save(askForFile: true);

  /// Saves the image into its file, or into one the user chooses; true
  /// once it is written.
  Future<bool> _save({bool askForFile = false}) async {
    final WoImageSession session = _session;
    final WoEmbeddedImage? embedded = session.embedded;
    if (embedded != null && !askForFile) return _writeEmbedded(session, embedded);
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

  // Puts the image into its document: a JPEG image as JPEG (as PNG a photo
  // would be many times as large), all others as PNG.
  Future<bool> _writeEmbedded(WoImageSession session, WoEmbeddedImage embedded) async {
    if (!session.isModified) return true;
    final int savePoint = session.history.savePoint;
    final ({int quarterTurns, bool flipHorizontal, bool flipVertical}) shown = embedded.shown;
    try {
      WoImage image = session.history.image;
      if (shown.quarterTurns != 0) image = image.turned(-shown.quarterTurns);
      if (shown.flipHorizontal || shown.flipVertical) {
        image = image.mirrored(horizontal: shown.flipHorizontal, vertical: shown.flipVertical);
      }
      final bool isJpeg = embedded.bytes[0] == 0xFF && embedded.bytes[1] == 0xD8;
      await embedded.replace(isJpeg ? image.writeJpeg() : image.writePng());
    } on WoImageGoneException {
      _showError(woTr('The picture is not in the document any more.'),
          woTr('With Save as you can keep the image in a file.'));
      return false;
    } on Object catch (e) {
      _showError(woTr('{name} could not be saved.', args: <String, String>{'name': session.name}), e);
      return false;
    }
    session.history.markSaved(savePoint);
    _showTitle();
    showMessage(woTr('The picture in the document has been changed.'));
    return true;
  }

  Future<bool> _write(WoImageSession session, WxFileStoreFile file, {bool newFile = false}) async {
    showMessage(woTr('Saving {name} ...', args: <String, String>{'name': file.name}));
    try {
      await _writeFile(session, file, newFile: newFile);
    } on Object catch (e) {
      showMessage('');
      _showError(woTr('{name} could not be saved.', args: <String, String>{'name': file.name}), e);
      return false;
    }
    showMessage(woTr('Saved {name}', args: <String, String>{'name': file.name}));
    await woNoticeBrowserStorage(this, file.store);
    return true;
  }

  Future<void> _writeFile(WoImageSession session, WxFileStoreFile file, {required bool newFile}) async {
    final int savePoint = session.history.savePoint;
    await file.write(session.history.image.writePng());
    if (newFile) unawaited(woRecentFiles.add(file));
    // (of an image in a document the file is a copy)
    if (session.embedded != null) return;
    if (newFile) session.file = file;
    session.history.markSaved(savePoint);
  }

  void _showError(String message, Object error) {
    final WxMessageDialog dialog = WxMessageDialog(this, message, caption: 'WxOffice', style: wxOK | wxICON_ERROR);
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
        caption: 'WxOffice', style: wxYES_NO | wxCANCEL | wxICON_WARNING);
    dialog.setExtendedMessage(woTr("Your changes will be lost if you don't save them."));
    dialog.setYesNoCancelLabels(woTr('Save'), woTr("Don't save"), woTr('Cancel'));
    dialog.showModal((int ret, Object? _) {
      _askingToSave = false;
      if (ret == wxID_YES) {
        _save().then((bool saved) {
          if (saved) {
            then();
          } else {
            _staysOpen();
          }
        });
      } else if (ret == wxID_NO) {
        then();
      } else {
        _staysOpen();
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
    // (at the end of the session it may be asked to close twice)
    if (!_openFrames.contains(this)) return;
    _session.backup.end();
    _session.history.removeListener(_onImageChanged);
    _openFrames.remove(this);
    woRecentFiles.removeListener(_showRecent);
    woAgentGate
      ?..removeListener(_showAgentState)
      ..disallow(this);
    woDocumentWindowClosed(this);
    destroy();
    _session.embedded?.editorClosed();
    // after the events of this window
    for (final void Function() then in _whenClosed) {
      Timer.run(then);
    }
  }

  // ---- Keyboard ----

  void _onCharHook(WxKeyEvent event) {
    final int code = event.getKeyCode();
    final Object? target = event.getEventObject();
    if (_openFilter != null) {
      // (the arrow keys are for the sliders; Enter on a button presses it)
      if (code == WXK_ESCAPE) {
        _endFilter(apply: false);
        return;
      }
      if (code == WXK_RETURN && target is! WxButton && target is! WxComboBox) {
        _endFilter(apply: true);
        return;
      }
      if (!event.cmdDown()) {
        event.skip();
        return;
      }
    }
    if (target is! WxComboBox && target is! WxTextCtrl && _nudge(event)) return;
    final String? key = switch (code) {
      WXK_DELETE || WXK_NUMPAD_DELETE || WXK_BACK => 'Delete',
      WXK_ESCAPE => 'Escape',
      >= 65 && <= 90 || >= 48 && <= 57 => String.fromCharCode(code),
      _ => null,
    };
    if (key == null) {
      event.skip();
      return;
    }
    final WoShortcut shortcut =
        WoShortcut(key, primary: event.cmdDown(), shift: event.shiftDown(), alt: event.altDown());
    final WoCommand<Object>? command = commands.findByShortcut(shortcut);
    if (command == null || !command.isEnabled && shortcut.key.length > 1 || target is WxComboBox || target is WxTextCtrl) {
      event.skip();
      return;
    }
    commands.executeById(command.id);
  }

  // The arrow keys move the selected part by one pixel, with Shift by ten.
  bool _nudge(WxKeyEvent event) {
    final WoImageRect? part = _view.selection;
    if (part == null || !state.isSelecting || event.cmdDown() || event.altDown()) return false;
    final int step = event.shiftDown() ? 10 : 1;
    final (int, int)? by = switch (event.getKeyCode()) {
      WXK_LEFT => (-step, 0),
      WXK_RIGHT => (step, 0),
      WXK_UP => (0, -step),
      WXK_DOWN => (0, step),
      _ => null,
    };
    if (by == null) return false;
    _view.moveSelection(part.left + by.$1, part.top + by.$2);
    return true;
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
