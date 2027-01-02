// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The main window of the drawing program: one drawing at a time.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:wo_automation/drawing.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'draw_commands.dart';
import 'draw_dialogs.dart';
import 'draw_state.dart';
import 'draw_view.dart';
import 'gradient_dialog.dart';
import 'pdf_export.dart';
import 'program_commands.dart';

/// One open drawing: its history (with the drawing) and the file it was read
/// from or last saved to.
class WoDrawingSession {
  /// A new drawing of [width] × [height] units ("Drawing 1", ...).
  WoDrawingSession.blank(double width, double height) : this._(_nextNumber++, WoDrawing(width, height), null);

  /// A drawing read from [file].
  WoDrawingSession.opened(WoDrawing drawing, WxFileStoreFile file) : this._(null, drawing, file);

  /// A drawing recovered from a backup: not saved, under the new name
  /// [recoveredName].
  WoDrawingSession.recovered(WoDrawing drawing, String recoveredName)
      : this._(null, drawing, null, recoveredName: recoveredName);

  /// The drawing of a document, which is saved into that.
  WoDrawingSession.embedded(WoDrawing drawing, WoEmbeddedImage embedded)
      : this._(null, drawing, null, embedded: embedded);

  WoDrawingSession._(this.number, WoDrawing drawing, this.file, {this.recoveredName, this.embedded})
      : history = WoDrawingHistory(drawing) {
    // (no state of the history is saved)
    if (recoveredName != null) history.markSaved(-1);
  }

  /// The place in a document that the drawing is for, else null.
  final WoEmbeddedImage? embedded;

  /// The name of a recovered drawing until it is saved, else null.
  final String? recoveredName;

  /// The backup of the changes that are not saved.
  late final WoBackup backup =
      WoBackup(kind: 'draw', name: () => name, save: () => history.drawing.writeBytes(), isModified: () => isModified);

  static int _nextNumber = 1;

  /// The number of a new drawing, in its name; null for an opened one.
  final int? number;

  /// The drawing and its undo history.
  final WoDrawingHistory history;

  /// The file the drawing was read from or last saved to; null if not saved.
  WxFileStoreFile? file;

  /// The file name, or "Drawing 1" for a new drawing.
  String get name =>
      embedded?.name ?? file?.name ?? recoveredName ?? woTr('Drawing {number}', args: <String, String>{'number': '$number'});

  /// The name proposed when the drawing is saved under a new name.
  String get fileName =>
      embedded != null ? '${woTr('Drawing')}.svg' : file?.name ?? (name.toLowerCase().endsWith('.svg') ? name : '$name.svg');

  /// Whether it has changes that are not saved.
  bool get isModified => history.isModified;

  /// Whether this is a new drawing that was neither saved nor changed.
  bool get isUntouchedNew => file == null && embedded == null && !isModified;
}

/// The window of the drawing program: ribbon (File opens the backstage with
/// New, Open, Save, Save as and Close), the drawing, and a status line with
/// messages, the place of the mouse and the size.
///
/// New and Open follow the [woWindowModel] like the word processor: a new
/// window on the desktop, this window or a new browser tab in wxDart Web
/// (the query `app=draw` makes the app start with a drawing), in place of
/// the drawing in wxDart Flutter. When the last document window is closed, the start
/// page comes back.
///
/// With a drawing of a document ([openEmbedded]) Save puts it there, Save as writes a copy, and
/// New and Open are missing.
class WxDrawFrame extends WxFrame
    with WoWindowGone
    implements WoDrawCommandHost, WoImageEditor, WoDrawingHost, WoDrawingFileHost, WoAgentDrawingWindow {
  /// Creates a window with a new drawing of [width] × [height] units, which are pixels at 100 %.
  WxDrawFrame({int width = defaultWidth, int height = defaultHeight})
      : this.withSession(WoDrawingSession.blank(width.toDouble(), height.toDouble()));

  /// Creates a window showing [session].
  WxDrawFrame.withSession(WoDrawingSession session)
      : _session = session,
        super(null, -1, '', size: const WxSize(1200, 800)) {
    woSetAppIcon(this);
    woSetMacMenuBar(this, commands);
    commands
      ..addAll(woCreateDrawCommands(this))
      ..addAll(woDrawingCommands(this))
      ..addAll(woDrawingFileCommands(this));
    _view = WxDrawView(this, state, onPosition: _showPosition, onSelection: _onSelection, onText: _askForText);
    // the ribbon after the view, so that the backstage is above it
    _ribbon = WxMainRibbon(this, commands, woDrawRibbonTabs(state, isEmbedded: isEmbedded),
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
    _zoom = WxStaticText(status, -1, '');
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(_agents, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    row.add(_message, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    row.add(_position, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 16);
    row.add(_size, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 16);
    row.add(_zoom, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 16);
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
    woDocumentWindowOpened(this, file: () => _session.file);
    bindCloseWindowEvent(_onClose);
    woAgentGate?.addListener(_showAgentState);
    _showAgentState();
    layout();
    _view.setFocus();
  }

  /// The size of a new drawing.
  static const int defaultWidth = 800;
  static const int defaultHeight = 600;

  /// The commands of this window, also for agents.
  @override
  final WoCommandRegistry commands = WoCommandRegistry();

  @override
  final WoDrawState state = WoDrawState();

  WoDrawingSession _session;
  late final WxMainRibbon _ribbon;
  late final WxDrawView _view;
  late final WxButton _agents;
  late final WxStaticText _message;
  late final WxStaticText _position;
  late final WxStaticText _size;
  late final WxStaticText _zoom;

  @override
  WoDrawingHistory get history => _session.history;

  @override
  bool get isEmbedded => _session.embedded != null;

  @override
  List<WoDrawingElement> get selection => _view.selection;

  // ---- The drawing shown ----

  void _setSession(WoDrawingSession session) {
    _session.history.removeListener(_onDrawingChanged);
    _session.backup.end();
    _session = session;
    _showSession();
  }

  void _showSession() {
    _view.setHistory(_session.history);
    // (after the view, which leaves out what is gone)
    _session.history.addListener(_onDrawingChanged);
    _showSize();
    _showTitle();
    _ribbon.update();
    getSizer()?.layout();
  }

  // the size of what is selected, else that of the drawing
  void _showSize() {
    WoDrawingRect? shown;
    for (final WoDrawingElement e in _view.selection) {
      final WoDrawingRect? r = history.drawing.boundsOf(e);
      if (r != null) shown = shown?.union(r) ?? r;
    }
    final Map<String, String> size = <String, String>{
      'width': '${(shown?.width ?? history.drawing.width).round()}',
      'height': '${(shown?.height ?? history.drawing.height).round()}',
    };
    final String text = shown == null
        ? woTr('{width} × {height}', args: size)
        : woTr('Selected: {width} × {height}', args: size);
    final String zoom = '${state.zoom} %';
    if (text == _size.getLabel() && zoom == _zoom.getLabel()) return;
    _size.setLabel(text);
    _zoom.setLabel(zoom);
    getSizer()?.layout();
  }

  void _onSelection() {
    final List<WoDrawingElement> selected = _view.selection;
    if (selected.isNotEmpty) {
      final WoDrawing drawing = history.drawing;
      final WoDrawingItem? item = drawing.itemsOf(selected.last).firstOrNull;
      if (item != null) state.follow(item);
      state.opacity = (drawing.styleOf(selected.last).opacity * 100).round();
    } else {
      state.followNothing();
    }
    _showSize();
    _ribbon.update();
  }

  void _showTitle() => woShowDocumentTitle(this, _session.name, isModified: _session.isModified);

  void _onDrawingChanged() {
    // (while something is drawn or moved: the rest when it is done)
    if (_session.history.isPreview || _view.isDrawing) return;
    _session.backup.changed();
    _showSize();
    _showTitle();
    _ribbon.update();
  }

  void _showPosition(WoDrawingPoint? at) {
    _position.setLabel(at == null ? '' : '${at.x.round()}, ${at.y.round()}');
    getSizer()?.layout();
  }

  /// Shows [text] in the status line.
  void showMessage(String text) {
    _message.setLabel(text);
  }

  // ---- Tool, style, zoom ----

  @override
  void toolChanged() {
    _view.toolChanged();
    if (selection.isEmpty) state.followNothing();
    _ribbon.update();
    showMessage(switch (state.tool) {
      WoDrawTool.path => woTr('Click for corners, drag for curves; Enter ends the path'),
      WoDrawTool.text => woTr('Click where the text begins'),
      _ => '',
    });
  }

  // [edit] for what is selected; the view shows [state] for what is drawn next
  void _change(WoDrawingEdit edit) {
    if (_view.selection.isNotEmpty) history.apply(edit);
    _ribbon.update();
    _view.refresh();
  }

  @override
  void setStyle(Map<String, String?> properties) => _change(WoSetStyle(selection, properties));

  @override
  void setLine() => _change(WoSetStyle(<WoDrawingElement>[
        // (a text has no line, and an outline would hide it)
        for (final WoDrawingElement e in selection)
          if (e.kind != WoDrawingKind.text) e,
      ], <String, String?>{
        'stroke-width': woSvgNumber(state.lineWidth),
        'stroke-dasharray': woDashesFor(state.dashes, state.lineWidth),
        // (round ends would close the gaps)
        if (state.dashes != 'solid') 'stroke-linecap': null,
      }));

  @override
  void setTextFont() {
    final List<WoDrawingElement> texts = <WoDrawingElement>[
      for (final WoDrawingElement e in selection)
        if (e.kind == WoDrawingKind.text) e,
    ];
    _change(WoDrawingEditGroup(<WoDrawingEdit>[
      WoSetStyle(texts, <String, String?>{
        'font-family': state.fontName,
        'font-size': woSvgNumber(state.fontSize),
        'font-weight': state.bold ? 'bold' : null,
        'font-style': state.italic ? 'italic' : null,
      }),
      // (the distance of the lines)
      for (final WoDrawingElement e in texts)
        if (e.text.contains('\n')) WoSetText(e, e.text),
    ]));
  }

  @override
  void chooseColour({required bool line}) {
    final String old = line ? state.stroke : state.fill;
    final WxColourDialog dialog = WxColourDialog(this,
        title: line ? woTr('Line colour') : woTr('Fill'),
        colour: WxColour.tryParse(old == WoDrawState.none ? '#ffffff' : old));
    dialog.showModal((int ret, Object? _) {
      if (ret != wxID_OK || isBeingDeleted()) return;
      final String colour = dialog.getColour().getAsString(flags: wxC2S_HTML_SYNTAX);
      commands.executeById(line ? 'draw.stroke' : 'draw.fill', <String, Object?>{'colour': colour});
      _view.setFocus();
    });
  }

  @override
  void setGradient(WoDrawingGradient gradient) => _change(WoSetGradient(selection, gradient));

  @override
  void chooseGradient() {
    _view.finish();
    WoGradientPaint? present;
    WoColour? filled;
    for (final WoDrawingElement e in selection) {
      for (final WoDrawingItem item in history.drawing.itemsOf(e)) {
        if (item.runs.isNotEmpty) continue;
        if (item.style.fill case final WoGradientPaint paint when paint.stops.length > 1) present ??= paint;
        if (item.style.fill case final WoColourPaint paint) filled ??= paint.colour;
      }
    }
    final WoColour colour = filled ?? const WoColour(0x9d, 0xc3, 0xe6);
    final WxGradientDialog dialog = WxGradientDialog(
        this,
        present == null
            ? WoDrawingGradient(<(WoColour, double)>[
                // (from white to white nothing would be seen)
                (colour == WoColour.white ? const WoColour(0x9d, 0xc3, 0xe6) : WoColour.white, 0),
                (colour, 1),
              ], angle: 90)
            : WoDrawingGradient.of(present));
    dialog.showModal((int ret, Object? _) {
      if (ret != wxID_OK || isBeingDeleted()) return;
      commands.executeById('draw.gradient', const WoGradientParamCodec().encode(dialog.gradient));
      _view.setFocus();
    });
  }

  @override
  void groupSelection() {
    final WoGroupElements edit = WoGroupElements(selection);
    history.apply(edit);
    _view.select(<WoDrawingElement>[edit.group]);
  }

  @override
  bool get canUngroup => selection.any(history.drawing.canUngroup);

  @override
  void ungroupSelection() {
    final List<WoDrawingElement> after = <WoDrawingElement>[
      for (final WoDrawingElement e in selection)
        if (history.drawing.canUngroup(e)) ...e.elements else e,
    ];
    history.apply(WoUngroupElements(selection));
    _view.select(<WoDrawingElement>[
      for (final WoDrawingElement e in after)
        if (e.kind != WoDrawingKind.definition) e,
    ]);
  }

  @override
  void turn(double degrees) {
    final WoDrawingPoint? c = _view.middle;
    if (c == null) return;
    history.apply(WoTransformElements(selection, WoDrawingMatrix.rotation(degrees, cx: c.x, cy: c.y)));
  }

  @override
  void chooseSize() {
    _view.finish();
    woShowSizeDialog(this, width: history.drawing.width, height: history.drawing.height,
        onDone: (double width, double height) {
      if (isBeingDeleted()) return;
      commands.executeById('draw.resize', <String, Object?>{'width': width, 'height': height});
      _view.setFocus();
    });
  }

  @override
  void setZoom(int? percent) {
    final int zoom = (percent ?? _view.fitZoom).clamp(woDrawZoomSteps.first, woDrawZoomSteps.last);
    if (zoom != state.zoom) {
      state.zoom = zoom;
      _view.updateZoom();
    }
    _showSize();
    _ribbon.update();
  }

  // ---- Texts ----

  @override
  bool get hasText => selection.length == 1 && selection.single.kind == WoDrawingKind.text;

  @override
  void editText() => _askForText(selection.single, const WoDrawingPoint(0, 0));

  void _askForText(WoDrawingElement? text, WoDrawingPoint at) {
    final WoDrawingSession session = _session;
    final String old = text?.text ?? '';
    woShowTextDialog(this, text: old, onDone: (String written) {
      if (isBeingDeleted() || !identical(session, _session)) return;
      if (state.tool == WoDrawTool.text) {
        state.tool = WoDrawTool.select;
        toolChanged();
      }
      if (text == null) {
        if (written.trim().isNotEmpty) _insertText(written, at);
      } else if (written.trim().isEmpty) {
        history.apply(WoDeleteElements(<WoDrawingElement>[text]));
      } else if (written != old) {
        history.apply(WoSetText(text, written));
      }
      _view.setFocus();
    });
  }

  void _insertText(String text, WoDrawingPoint at) => _view.insert(<WoDrawingElement>[
        WoDrawingElement.text(at.x, at.y, text, fontSize: state.fontSize, style: state.textStyle),
      ]);

  // ---- Selection and clipboard ----

  @override
  void undo() => _view.isDrawing ? _view.cancel() : history.undo();

  @override
  void selectAll() {
    if (state.tool != WoDrawTool.select) {
      state.tool = WoDrawTool.select;
      toolChanged();
    }
    _view.selectAll();
  }

  @override
  bool get canCancel => _view.canCancel;

  @override
  void cancel() => _view.cancel();

  @override
  void deleteSelection() => history.apply(WoDeleteElements(selection));

  // how often the same was pasted or duplicated: each copy is a little further
  int _copies = 0;
  static const double _copyDistance = 10;

  @override
  void duplicate() => _view.duplicate(_copyDistance);

  @override
  void copy() => _copySelection();

  @override
  void cut() {
    if (!_copySelection()) return;
    _copies = 0;
    deleteSelection();
  }

  bool _copySelection() {
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return false;
    final bool ok = clipboard.setData(WxTextDataObject(woCopyElements(history.drawing, selection)));
    clipboard.close();
    if (!ok) showMessage(woTr('The selection could not be copied.'));
    _copies = 1;
    return ok;
  }

  // The clipboard is open until it has been read (all windows): a second
  // paste meanwhile is left out.
  static bool _isPasting = false;

  @override
  void paste() => unawaited(_paste());

  Future<void> _paste() async {
    if (_isPasting) return;
    final WoDrawingSession session = _session;
    final WxClipboard clipboard = wxGetClipboard();
    if (!clipboard.open()) return;
    _isPasting = true;
    final WxTextDataObject data = WxTextDataObject('');
    bool ok = false;
    try {
      ok = await clipboard.getDataAsync(data);
    } finally {
      clipboard.close();
      _isPasting = false;
    }
    if (isBeingDeleted() || !identical(session, _session)) return;
    final String text = ok ? data.getText() : '';
    final List<WoDrawingElement> elements = woPasteElements(text);
    if (elements.isEmpty && (text.trim().isEmpty || text.contains('<svg'))) {
      showMessage(woTr('The clipboard has no drawing and no text.'));
      return;
    }
    showMessage('');
    if (state.tool != WoDrawTool.select) {
      state.tool = WoDrawTool.select;
      toolChanged();
    }
    if (elements.isEmpty) {
      final WoDrawingRect box = history.drawing.viewBox;
      _insertText(text.trimRight(), WoDrawingPoint(box.left + box.width / 10, box.top + box.height / 10 + state.fontSize));
      return;
    }
    final double by = _copies++ * _copyDistance;
    _view.insert(elements, moved: WoDrawingMatrix.translation(by, by));
  }

  // ---- Agents ----

  static const int _agentsId = 5890;
  static const int _agentMenuId = 5891;

  @override
  final int agentNumber = woNextAgentNumber();

  @override
  String get agentTitle => _session.name;

  @override
  Uint8List get agentDrawing => history.drawing.writeBytes();

  @override
  Map<String, Object?> get drawingInfo => <String, Object?>{
        'name': _session.name,
        if (_session.file case final WxFileStoreFile file) 'location': '${file.store.getName()}${file.path}',
        if (isEmbedded) 'inDocument': true,
      };

  @override
  Future<Uint8List> renderDrawing(double zoom) async {
    final WxImage image = await _imageOf(zoom);
    // (what is drawn on white is opaque, but wxDart Native leaves the alpha of the bitmap at 0)
    final Uint8List rgba = Uint8List.fromList(image.getRGBA());
    for (int i = 3; i < rgba.length; i += 4) {
      rgba[i] = 255;
    }
    return WoImage.fromRgba(image.getWidth(), image.getHeight(), rgba).writePng();
  }

  Future<WxImage> _imageOf(double zoom, {WxColour? background, WoDrawing? drawing}) async =>
      await (await _view.picture(zoom, background: background, of: drawing)).convertToImage() ??
      (throw const WoCommandException('the drawing cannot be shown', WoCommandError.failed));

  // The drawing in the SVG [file] as a PNG for a document: transparent where nothing is drawn, sharp when printed
  // but not huge.
  Future<Uint8List> _transparentPng(Uint8List file) async {
    // (the one shown may be changed meanwhile)
    final WoDrawing drawing = WoDrawing.read(file)!;
    final double zoom = math.min(4, 2000 / math.max(drawing.width, drawing.height));
    // (not all ports have transparent bitmaps to draw on: what differs between white and black
    // tells how much is seen through)
    final WxImage white = await _imageOf(zoom, drawing: drawing);
    final WxImage black = await _imageOf(zoom, background: wxBLACK, drawing: drawing);
    return WoImage.fromTwoGrounds(white.getWidth(), white.getHeight(), white.getRGBA(), black.getRGBA())
        .writePng();
  }

  @override
  WxFileStoreFile? get currentFile => _session.file;

  @override
  Future<void> saveForProgram(WxFileStoreFile file) async {
    await _writeFile(_session, file, newFile: true);
    if (!isBeingDeleted()) showMessage(woTr('Saved {name}', args: <String, String>{'name': file.name}));
  }

  @override
  Future<void> exportForProgram(WxFileStoreFile file) => _writePdf(file);

  /// Shows a new drawing in a window for an agent. Throws a
  /// [WoCommandException] where only one document can be shown and there is one.
  static WxDrawFrame createForAgent(int width, int height) {
    if (woWindowModel != WoWindowModel.windows && woHasDocumentWindows) {
      throw const WoCommandException(
          'WxOffice shows one document at a time here, and one is open: ask the user to close it', WoCommandError.failed);
    }
    final WxDrawFrame frame = WxDrawFrame(width: width, height: height)..show();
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

  static const List<(int, int)> _sizes = <(int, int)>[(800, 600), (1920, 1080), (794, 1123), (1123, 794), (512, 512)];

  late final void Function() _showRecent;

  void _buildBackstage() {
    final WxRibbonBackstage backstage = WxRibbonBackstage(_ribbon.bar);
    int id = 5900;

    final int newListId = id++;
    final WxRibbonBackstageList newList = WxRibbonBackstageList(backstage, id: newListId, title: woTr('New drawing'));
    final List<void Function()> actions = <void Function()>[];
    void addNew(String title, int width, void Function() action) {
      newList.addEntry(title,
          subtitle: switch (width) {
            794 => woTr('A4, upright'),
            1123 => woTr('A4, across'),
            512 => woTr('A square'),
            _ => woTr('An empty drawing'),
          }, icon: wxArtBitmap('draw.drawing', 32));
      actions.add(action);
    }

    for (final (int width, int height) in _sizes) {
      final String size =
          woTr('{width} × {height}', args: <String, String>{'width': '$width', 'height': '$height'});
      if (woOffersTabs) {
        addNew(size, width, () => _replaceByNew(width, height));
        addNew(woTr('{program} in a new tab', args: <String, String>{'program': size}), width,
            () => wxLaunchDefaultBrowser(woDrawPage(width, height).toString()));
      } else {
        addNew(size, width, () => _newDrawing(width, height));
      }
    }
    _ribbon.addIconMaker(() {
      for (final WxRibbonBackstageListEntry entry in newList.getEntries()) {
        entry.icon = wxArtBitmap('draw.drawing', 32);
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
        extensions: const <String>['svg'],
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
    'file.export_pdf',
    'file.close',
  ];
  static const List<String> _embeddedCommands = <String>['file.save', 'file.save_as', 'file.export_pdf', 'file.close'];

  // ---- New, open, close ----

  @override
  void newDrawing() => _newDrawing(defaultWidth, defaultHeight);

  // Shows [session] here if nothing would be lost, else in a new window, or
  // where there is only one after asking whether to save.
  void _showOpened(WoDrawingSession session) {
    if (_session.isUntouchedNew) {
      _setSession(session);
      return;
    }
    switch (woWindowModel) {
      case WoWindowModel.windows:
        WxDrawFrame.withSession(session).show();
      case WoWindowModel.browserTabs:
      case WoWindowModel.single:
        _closeCurrentDrawing(() => _setSession(session));
    }
  }

  void _replaceByNew(int width, int height) =>
      _closeCurrentDrawing(() => _setSession(WoDrawingSession.blank(width.toDouble(), height.toDouble())));

  void _newDrawing(int width, int height) {
    switch (woWindowModel) {
      case WoWindowModel.browserTabs:
        if (_session.isUntouchedNew) {
          _setSession(WoDrawingSession.blank(width.toDouble(), height.toDouble()));
          return;
        }
        wxLaunchDefaultBrowser(woDrawPage(width, height).toString());
      case WoWindowModel.single:
        _replaceByNew(width, height);
      case WoWindowModel.windows:
        WxDrawFrame(width: width, height: height).show();
    }
  }

  static const String _wildcard = 'SVG drawings (*.svg)|*.svg';

  static Future<WoDrawing> _read(WxFileStoreFile file) async =>
      WoDrawing.read(await file.read()) ?? (throw FormatException(woTr('This is not an SVG drawing.')));

  @override
  void openDrawing() {
    final WxFileDialog dialog =
        WxFileDialog(this, woTr('Open drawing'), defaultWildCard: _wildcard, style: wxFD_OPEN | wxFD_FILE_MUST_EXIST);
    dialog.showModal((int ret, Object? _) {
      // taken in the callback: wxDart Native destroys the dialog after it
      final WxFileStoreFile? file = ret == wxID_OK ? dialog.getStoreFile() : null;
      if (file != null) {
        _readDrawing(file);
      }
    });
  }

  @override
  void openRecent(String path) => unawaited(woOpenRecent(this, path, _readDrawing));

  @override
  void openInNewTab() => woOffersTabs ? WxStartFrame.openInNewTab() : openDrawing();

  Future<void> _readDrawing(WxFileStoreFile file) async {
    if (await woShowOpenFile(file) || isBeingDeleted()) return;
    showMessage(woTr('Opening {name} ...', args: <String, String>{'name': file.name}));
    final WoDrawing drawing;
    try {
      drawing = await _read(file);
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
    _showOpened(WoDrawingSession.opened(drawing, file));
    unawaited(woRecentFiles.add(file));
    showMessage(woTr('Opened {name}', args: <String, String>{'name': file.name}));
  }

  /// Reads the SVG drawing [file] and shows it in a new window (for the start
  /// page); completes with an error if it cannot be read.
  static Future<void> openFile(WxFileStoreFile file) async {
    if (await woShowOpenFile(file)) return;
    final WoDrawing drawing = await _read(file);
    WxDrawFrame.withSession(WoDrawingSession.opened(drawing, file)).show();
    unawaited(woRecentFiles.add(file));
  }

  /// Shows a drawing recovered after a crash in a new window; completes with an
  /// error if it cannot be read.
  static Future<void> openRecovered(WoRecovered recovered) async {
    final WoDrawingSession session =
        WoDrawingSession.recovered(WoDrawing.read(await recovered.read()) ?? (throw const FormatException('not a drawing')), recovered.newName);
    WxDrawFrame.withSession(session).show();
    await session.backup.takeOver(recovered);
  }

  /// Shows the drawing of a document in a new window; completes with an error if
  /// it cannot be read.
  static Future<WoImageEditor> openEmbedded(WoEmbeddedImage embedded) async {
    final WoDrawing drawing =
        WoDrawing.read(embedded.bytes) ?? (throw FormatException(woTr('This is not an SVG drawing.')));
    return WxDrawFrame.withSession(WoDrawingSession.embedded(drawing, embedded))..show();
  }

  @override
  void closeDrawing() => close();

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
  void saveDrawing() => _save();

  @override
  void saveDrawingAs() => _save(askForFile: true);

  /// Saves the drawing into its file, or into one the user chooses; true
  /// once it is written.
  Future<bool> _save({bool askForFile = false}) async {
    final WoDrawingSession session = _session;
    _view.finish();
    final WoEmbeddedImage? embedded = session.embedded;
    if (embedded != null && !askForFile) return _writeEmbedded(session, embedded);
    final WxFileStoreFile? known = askForFile ? null : session.file;
    if (known != null) {
      return _write(session, known);
    }
    final WxFileStoreFile? file =
        await _chooseFile(woTr('Save drawing'), name: session.fileName, wildcard: _wildcard, extension: '.svg');
    return file != null && await _write(session, file, newFile: true);
  }

  // Puts the drawing into its document, one time after the other: it takes a moment, and a new
  // drawing must not get there twice.
  Future<bool> _writeEmbedded(WoDrawingSession session, WoEmbeddedImage embedded) =>
      _writing = _writing.then((_) => _putIntoDocument(session, embedded));

  Future<bool> _writing = Future<bool>.value(true);

  Future<bool> _putIntoDocument(WoDrawingSession session, WoEmbeddedImage embedded) async {
    if (!session.isModified) return true;
    final int savePoint = session.history.savePoint;
    try {
      final Uint8List file = session.history.drawing.writeBytes();
      await embedded.replace(file, picture: () => _transparentPng(file));
    } on WoImageGoneException {
      if (isBeingDeleted()) return false;
      _showError(woTr('The drawing is not in the document any more.'),
          woTr('With Save as you can keep the drawing in a file.'));
      return false;
    } on Object catch (e) {
      if (isBeingDeleted()) return false;
      _showError(woTr('{name} could not be saved.', args: <String, String>{'name': session.name}), e);
      return false;
    }
    session.history.markSaved(savePoint);
    if (isBeingDeleted()) return true;
    _showTitle();
    showMessage(woTr('The drawing in the document has been changed.'));
    return true;
  }

  // The file to be written, with [extension]; null if the user chooses none.
  Future<WxFileStoreFile?> _chooseFile(String title,
      {required String name, required String wildcard, required String extension}) async {
    final Completer<WxFileStoreFile?> chosen = Completer<WxFileStoreFile?>();
    final WxFileDialog dialog = WxFileDialog(this, title,
        defaultFile: name, defaultWildCard: wildcard, style: wxFD_SAVE | wxFD_OVERWRITE_PROMPT);
    dialog.showModal((int ret, Object? _) {
      chosen.complete(ret == wxID_OK ? dialog.getStoreFile() : null);
    });
    final WxFileStoreFile? file = await chosen.future;
    return file == null || file.name.toLowerCase().endsWith(extension)
        ? file
        : WxFileStoreFile(file.store, '${file.path}$extension');
  }

  // ---- PDF ----

  @override
  void exportPdf() => unawaited(_exportPdf());

  String get _title => _session.fileName.replaceFirst(RegExp(r'\.svg$', caseSensitive: false), '');

  Future<void> _exportPdf() async {
    _view.finish();
    final WoDrawingSession session = _session;
    final WxFileStoreFile? file = await _chooseFile(woTr('Export as PDF'),
        name: '$_title.pdf', wildcard: 'PDF (*.pdf)|*.pdf', extension: '.pdf');
    // (the file dialog may have outlived the window or the drawing)
    if (file == null || isBeingDeleted() || !identical(session, _session)) return;
    showMessage(woTr('Exporting {name} ...', args: <String, String>{'name': file.name}));
    try {
      await _writePdf(file);
    } on Object catch (e) {
      if (isBeingDeleted()) return;
      showMessage('');
      _showError(woTr('{name} could not be exported.', args: <String, String>{'name': file.name}), e);
      return;
    }
    if (isBeingDeleted()) return;
    showMessage(woTr('Exported {name}', args: <String, String>{'name': file.name}));
    await woNoticeBrowserStorage(this, file.store);
  }

  Future<void> _writePdf(WxFileStoreFile file) async {
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    await woExportDrawingPdf(this, history.drawing, output, title: _title);
    await file.write(await output.result);
  }

  Future<bool> _write(WoDrawingSession session, WxFileStoreFile file, {bool newFile = false}) async {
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

  Future<void> _writeFile(WoDrawingSession session, WxFileStoreFile file, {required bool newFile}) async {
    final int savePoint = session.history.savePoint;
    await file.write(session.history.drawing.writeBytes());
    if (newFile) unawaited(woRecentFiles.add(file));
    // (of a drawing in a document the file is a copy)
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

  /// Ends the work with the drawing, then calls [then]: at once if it has no
  /// unsaved changes, otherwise after Save or Don't save.
  void _closeCurrentDrawing(void Function() then) {
    _view.finish();
    final WoDrawingSession session = _session;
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

  /// The drawing windows that are open.
  static final List<WxDrawFrame> _openFrames = <WxDrawFrame>[];

  /// The end of the session (see `WxMainFrame.onQueryEndSession`): vetoed
  /// while a drawing has unsaved changes; its window then asks.
  static void onQueryEndSession(WxCloseEvent event) {
    final List<WxDrawFrame> modified = <WxDrawFrame>[
      for (final WxDrawFrame frame in _openFrames)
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
    for (final WxDrawFrame frame in List<WxDrawFrame>.of(_openFrames)) {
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
    _closeCurrentDrawing(_destroyFrame);
  }

  // (the start page comes back after the last document window, before
  // this one goes)
  void _destroyFrame() {
    // (at the end of the session it may be asked to close twice)
    if (!_openFrames.contains(this)) return;
    _session.backup.end();
    _session.history.removeListener(_onDrawingChanged);
    _openFrames.remove(this);
    woRecentFiles.removeListener(_showRecent);
    woAgentGate?.disallow(this);
    woAgentGate?.removeListener(_showAgentState);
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
    if (target is WxComboBox || target is WxTextCtrl) {
      event.skip();
      return;
    }
    if (_nudge(event)) return;
    if (code == WXK_RETURN && !event.cmdDown() && !event.altDown()) {
      if (_view.isDrawing) {
        _view.finish();
        return;
      }
      if (hasText && identical(target, _view)) {
        commands.executeById('draw.edit_text');
        return;
      }
    }
    final String? key = switch (code) {
      WXK_DELETE || WXK_NUMPAD_DELETE || WXK_BACK => 'Delete',
      WXK_ESCAPE => 'Escape',
      0x2B || 0x3D || WXK_NUMPAD_ADD => 'Plus',
      0x2D || WXK_NUMPAD_SUBTRACT => 'Minus',
      >= 65 && <= 90 || >= 48 && <= 57 => String.fromCharCode(code),
      _ => null,
    };
    // (Shift is needed for + on some keyboards)
    final WoCommand<Object>? command = key == null
        ? null
        : commands.findByShortcut(WoShortcut(key,
            primary: event.cmdDown(), shift: event.shiftDown() && key != 'Plus', alt: event.altDown()));
    if (command == null || !command.isEnabled && key!.length > 1) {
      event.skip();
      return;
    }
    commands.executeById(command.id);
  }

  // The arrow keys move what is selected by one unit, with Shift by ten.
  bool _nudge(WxKeyEvent event) {
    if (selection.isEmpty || _view.isDrawing || event.cmdDown() || event.altDown()) return false;
    final double step = event.shiftDown() ? 10 : 1;
    final (double, double)? by = switch (event.getKeyCode()) {
      WXK_LEFT => (-step, 0),
      WXK_RIGHT => (step, 0),
      WXK_UP => (0, -step),
      WXK_DOWN => (0, step),
      _ => null,
    };
    if (by == null) return false;
    history.apply(WoTransformElements(selection, WoDrawingMatrix.translation(by.$1, by.$2)));
    return true;
  }
}

/// The address of a browser tab that starts with a new drawing of [width] ×
/// [height] units (wxDart Web).
Uri woDrawPage(int width, int height) => Uri.base.replace(queryParameters: <String, String>{
      'app': 'draw',
      'size': '${width}x$height',
    });

/// The size that the address of this browser tab asks for (see
/// [woDrawPage]), or null.
(int, int)? woDrawPageSize() {
  final RegExpMatch? match = RegExp(r'^(\d{1,5})x(\d{1,5})$').firstMatch(Uri.base.queryParameters['size'] ?? '');
  if (match == null) return null;
  final int width = int.parse(match.group(1)!), height = int.parse(match.group(2)!);
  return width > 0 && height > 0 ? (width, height) : null;
}
