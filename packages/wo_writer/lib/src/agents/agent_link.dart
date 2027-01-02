// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// What the user lets agents (AI programs) do in wxoffice.

import 'dart:async';
import 'dart:typed_data';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';

import '../commands/program_commands.dart';
import 'agent_server.dart';

/// The link between agents and the windows that the user has allowed.
///
/// An agent starts the program [helper], which speaks MCP with it and connects
/// to wxoffice while there is an allowed window. A window is allowed until it
/// is closed, never from the start; the level and the folders are for
/// all windows and remembered.
///
/// If the user has chosen that agents may make new documents ([mayCreate], also
/// remembered), they can connect as long as wxoffice runs. A document that an
/// agent has made it can change, whatever the level for the others is.
///
/// ```dart
/// await woAgentLink.setAccess(WoAccess.read);
/// await woAgentLink.allow(frame);
/// woAgentLink.disallow(frame);
/// ```
class WoAgentLink implements WoAgentGate {
  /// Creates a link whose files are in [folder], by default that of wxoffice.
  /// With another folder (for tests) the level is not remembered.
  WoAgentLink({String? folder}) : _folder = folder;

  final String? _folder;

  /// Whether agents can work here: not in a browser or on a phone.
  bool get isPossible => woAgentsPossible && (_folder ?? woDataFolder()) != null;

  /// The program that an agent starts as its MCP server.
  String get helper => woAgentHelper;

  // ---- What is allowed ----

  WoAccess _access = WoAccess.edit;
  List<String> _folders = <String>[];
  bool _loaded = false;
  bool _mayCreate = false;

  /// Shows a new empty document in a window; the app sets it. Without it agents
  /// can make no documents.
  WoAgentWindow Function()? createDocument;

  /// Shows a new image of so many pixels in a window of the paint program; the
  /// app sets it, together with [imageCommands].
  WoAgentWindow Function(int width, int height)? createImage;

  /// The commands of the paint program for agents, for the list of tools while
  /// no image is open.
  List<WoCommand<Object>> Function()? imageCommands;

  /// The same for the drawing program.
  WoAgentWindow Function(int width, int height)? createDrawing;
  List<WoCommand<Object>> Function()? drawingCommands;

  /// Whether the user lets agents make new documents, images and drawings.
  bool get mayCreate => _mayCreate && createDocument != null;

  /// The level the user has chosen.
  WoAccess get access => _access;

  /// The folders the user has chosen for the files of agents; if there are
  /// none, one in the documents folder.
  List<String> get folders {
    if (_folders.isNotEmpty) return List<String>.unmodifiable(_folders);
    final String? folder = woDefaultAgentFolder();
    return <String>[?folder];
  }

  /// What an agent may do now.
  WoGrant get grant => _grantFor(_access);

  @override
  WoAccess? accessOf(WoAgentWindow window) {
    if (!isAllowed(window)) return null;
    return _created.contains(window) && !_access.includes(WoAccess.edit) ? WoAccess.edit : _access;
  }

  /// Without [folders] those the user has chosen before stay.
  @override
  Future<void> setAccessOf(WoAgentWindow window, WoAccess? access, {List<String>? folders}) async {
    if (access == null) return disallow(window);
    _allowing.add(window);
    await load();
    await setAccess(access, folders: folders ?? _folders);
    // (the settings take a moment to be written: the user may have ended it)
    if (_allowing.remove(window)) await allow(window);
  }

  /// The image in the window [number] of the paint program as a PNG file, or the
  /// drawing in one of the drawing program as an SVG file.
  /// Throws a [WoCommandException] if agents may not work in such a window.
  Uint8List pictureOfWindow(int number) {
    for (final WoAgentWindow window in _windows) {
      if (window.agentNumber != number) continue;
      if (window is WoAgentImageWindow) return window.agentImage;
      if (window is WoAgentDrawingWindow) return window.agentDrawing;
      throw WoCommandException('window $number shows a document, not an image or a drawing');
    }
    throw WoCommandException('there is no window $number, see list_windows', WoCommandError.notFound);
  }

  WoGrant _grantFor(WoAccess access) => WoGrant(access, folders: <WoFolder>[
        if (_access == WoAccess.files)
          for (final String folder in folders) (place: 'computer', path: folder),
      ]);

  /// Reads what the user has chosen in an earlier run. If agents may make new
  /// documents they can connect from now on.
  Future<void> load() async {
    if (_loaded || _folder != null) return;
    final Object? access = await woReadSetting('agentAccess');
    final Object? folders = await woReadSetting('agentFolders');
    final Object? mayCreate = await woReadSetting('agentCreate');
    if (_loaded) return;
    _loaded = true;
    _access = WoAccess.values.asNameMap()[access] ?? WoAccess.edit;
    if (folders is String && folders.isNotEmpty) _folders = folders.split('\n');
    _mayCreate = mayCreate == true;
    if (!this.mayCreate || !isPossible || _server != null) return;
    try {
      // (another wxoffice that runs already keeps its connections)
      if (!await WoAgentServer.isRunning(woDataFolder()!) && _server == null) await _serve();
    } on Object {
      // no connection: agents say so, and the user can choose it again
    }
  }

  /// Sets [mayCreate], also for later runs. Throws if no connection is possible.
  Future<void> setMayCreate({required bool allowed}) async {
    _loaded = true;
    _mayCreate = allowed;
    if (_folder == null) await woWriteSetting('agentCreate', allowed);
    if (mayCreate && isPossible) {
      await _serve();
    } else {
      _stopIfUnused();
    }
    _changed(tools: true);
  }

  /// Sets the level and the folders, also for later runs.
  Future<void> setAccess(WoAccess access, {List<String> folders = const <String>[]}) async {
    _loaded = true;
    _access = access;
    _folders = List<String>.of(folders);
    _changed(tools: true);
    if (_folder != null) return;
    await woWriteSetting('agentAccess', access.name);
    await woWriteSetting('agentFolders', folders.join('\n'));
  }

  // ---- The windows ----

  final List<WoAgentWindow> _windows = <WoAgentWindow>[];
  WoAgentServer? _server;

  // those made by agents, until the user chooses a level there
  final Set<WoAgentWindow> _created = <WoAgentWindow>{};

  // those that [setAccessOf] is about to allow
  final Set<WoAgentWindow> _allowing = <WoAgentWindow>{};

  late final WoMcpTools _tools = WoMcpTools(
      windows: () => _windows,
      grant: () => grant,
      grantOf: (WoAgentWindow window) => _grantFor(accessOf(window) ?? _access),
      documents: _NewDocuments(this));

  /// Whether agents may work in [window].
  bool isAllowed(WoAgentWindow window) => _windows.contains(window);

  /// Lets agents work in [window]. Throws if no connection is possible.
  Future<void> allow(WoAgentWindow window) async {
    if (!isPossible) return;
    // (chosen by the user: the level is that of all windows)
    if (_created.remove(window)) _changed(tools: true);
    if (isAllowed(window)) return;
    _windows.add(window);
    await _serve();
    _changed(tools: true);
  }

  Future<void> _serve() async {
    if (_server == null) {
      final WoAgentServer server =
          _server = WoAgentServer(folder: (_folder ?? woDataFolder())!, handle: _tools.handle, onChanged: _changed);
      try {
        await server.start();
      } on Object {
        server.stop();
        if (identical(_server, server)) {
          _server = null;
          _windows.clear();
          _changed();
        }
        rethrow;
      }
    }
  }

  void _stopIfUnused() {
    if (_windows.isNotEmpty || mayCreate) return;
    _server?.stop();
    _server = null;
  }

  /// Ends the work of agents in [window]; to be called, too, when it closes.
  @override
  void disallow(WoAgentWindow window) {
    _allowing.remove(window);
    if (!_windows.remove(window)) return;
    _created.remove(window);
    _stopIfUnused();
    _changed(tools: true);
  }

  /// The number of agents connected.
  int get connections => _server?.connections ?? 0;

  // ---- Changes ----

  final List<void Function()> _listeners = <void Function()>[];

  /// Calls [listener] when what is allowed or [connections] has changed.
  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener added with [addListener].
  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed({bool tools = false}) {
    if (tools && _server != null) {
      if (_access == WoAccess.files) folders.forEach(woMakeFolder);
      _server!.toolsChanged(_tools.tools);
    }
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}

// The new documents of agents.
class _NewDocuments implements WoAgentDocuments {
  _NewDocuments(this._link);

  final WoAgentLink _link;

  @override
  bool get mayCreate => _link.mayCreate;

  @override
  late final WoCommandRegistry commands = _commandsOf(_NoWindow());

  static WoCommandRegistry _commandsOf(_NoWindow host) => WoCommandRegistry()
    ..addAll(woDocumentCommands(host))
    ..add(woPictureCommand((int page, double zoom) async => null))
    ..addAll(woFileCommands(host));

  static WoCommandRegistry? _registryOf(List<WoCommand<Object>> Function()? commands, {required bool canCreate}) =>
      commands == null || !canCreate ? null : (WoCommandRegistry()..addAll(commands()));

  @override
  late final WoCommandRegistry? imageCommands =
      _registryOf(_link.imageCommands, canCreate: _link.createImage != null);

  @override
  late final WoCommandRegistry? drawingCommands =
      _registryOf(_link.drawingCommands, canCreate: _link.createDrawing != null);

  @override
  Future<WoAgentWindow> create() async => _opened(_link.createDocument!());

  @override
  Future<WoAgentWindow> createImage(int width, int height) async => _opened(_link.createImage!(width, height));

  @override
  Future<WoAgentWindow> createDrawing(int width, int height) async => _opened(_link.createDrawing!(width, height));

  WoAgentWindow _opened(WoAgentWindow window) {
    _link._windows.add(window);
    _link._created.add(window);
    _link._changed(tools: true);
    return window;
  }
}

// The window of a document that is not there yet: only for the list of tools.
class _NoWindow extends WoHistoryHost implements WoSelectionHost, WoPictureHost, WoProgramFileHost {
  _NoWindow() : super(WoHistory(WoDocument.blank()));

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The link of this program.
final WoAgentLink woAgentLink = WoAgentLink();
