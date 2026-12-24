// What the user lets agents (AI programs) do in wxoffice.

import 'dart:async';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';

import 'agent_server.dart';

/// The link between agents and the windows that the user has allowed.
///
/// An agent starts the program [helper], which speaks MCP with it and connects
/// to wxoffice while there is an allowed window. A window is allowed until it
/// is closed, never from the start; the level and the folders are for
/// all windows and remembered.
///
/// ```dart
/// await woAgentLink.setAccess(WoAccess.read);
/// await woAgentLink.allow(frame);
/// woAgentLink.disallow(frame);
/// ```
class WoAgentLink {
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
  WoGrant get grant => WoGrant(_access, folders: <WoFolder>[
        if (_access == WoAccess.files)
          for (final String folder in folders) (place: 'computer', path: folder),
      ]);

  /// Reads what the user has chosen in an earlier run.
  Future<void> load() async {
    if (_loaded || _folder != null) return;
    final Object? access = await woReadSetting('agentAccess');
    final Object? folders = await woReadSetting('agentFolders');
    if (_loaded) return;
    _loaded = true;
    _access = WoAccess.values.asNameMap()[access] ?? WoAccess.edit;
    if (folders is String && folders.isNotEmpty) _folders = folders.split('\n');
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

  late final WoMcpTools _tools = WoMcpTools(windows: () => _windows, grant: () => grant);

  /// Whether agents may work in [window].
  bool isAllowed(WoAgentWindow window) => _windows.contains(window);

  /// Lets agents work in [window]. Throws if no connection is possible.
  Future<void> allow(WoAgentWindow window) async {
    if (!isPossible || isAllowed(window)) return;
    _windows.add(window);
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
      if (!identical(_server, server)) return;
    }
    _changed(tools: true);
  }

  /// Ends the work of agents in [window]; to be called, too, when it closes.
  void disallow(WoAgentWindow window) {
    if (!_windows.remove(window)) return;
    if (_windows.isEmpty) {
      _server?.stop();
      _server = null;
    }
    _changed();
  }

  /// The number of agents connected.
  int get connections => _server?.connections ?? 0;

  // ---- Changes ----

  final List<void Function()> _listeners = <void Function()>[];

  /// Calls [listener] when what is allowed or [connections] has changed.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener added with [addListener].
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

/// The link of this program.
final WoAgentLink woAgentLink = WoAgentLink();
