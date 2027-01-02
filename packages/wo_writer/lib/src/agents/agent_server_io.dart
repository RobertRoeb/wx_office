// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// See agent_server.dart: files and a socket.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Whether agents can connect here.
bool get woAgentsPossible => Platform.isMacOS || Platform.isLinux || Platform.isWindows;

/// The program that an agent starts as its MCP server: beside this one.
String get woAgentHelper {
  final File program = File(Platform.resolvedExecutable);
  return '${program.parent.path}${Platform.pathSeparator}wxoffice-mcp${Platform.isWindows ? '.exe' : ''}';
}

/// Runs the helper program with [arguments] and returns what it prints, null if
/// it is not there.
///
/// It is waited for: in wxDart Native nothing asynchronous goes on while a
/// modal dialog is shown. It takes some milliseconds and ends by itself after 20
/// seconds at the latest.
String? woRunAgentHelper(List<String> arguments) {
  try {
    return Process.runSync(woAgentHelper, arguments, stdoutEncoding: utf8).stdout as String;
  } on ProcessException {
    return null;
  }
}

/// The folder for the files of agents if the user has chosen none:
/// `Documents/wxoffice/Agents`.
String? woDefaultAgentFolder() {
  final String? home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (home == null || home.isEmpty) return null;
  final String s = Platform.pathSeparator;
  return '$home${s}Documents${s}wxoffice${s}Agents';
}

/// Makes [path] a folder if there is none.
void woMakeFolder(String path) {
  try {
    Directory(path).createSync(recursive: true);
  } on FileSystemException {
    // files there are refused or fail, with a message
  }
}

/// Takes connections of the helper program from this computer and answers the
/// messages of agents, JSON in lines.
///
/// Port and a new token are written into `agent-connection.json` in the folder
/// of wxoffice, which only the user can read. A helper sends the token first;
/// whoever has another one, or sends something else, is cut off.
class WoAgentServer {
  /// Creates the server, whose files are in [folder]. [handle] answers one
  /// message after the other; [onChanged] is called when [connections] has
  /// changed.
  WoAgentServer(
      {required this.folder,
      required Future<Map<String, Object?>?> Function(Map<String, Object?> message) handle,
      required void Function() onChanged})
      : _handle = handle,
        _onChanged = onChanged;

  /// Where the files are.
  final String folder;

  final Future<Map<String, Object?>?> Function(Map<String, Object?> message) _handle;
  final void Function() _onChanged;

  /// Whether another wxoffice that runs has written the files in [folder].
  static Future<bool> isRunning(String folder) async {
    try {
      final Object? file = jsonDecode(File('$folder${Platform.pathSeparator}agent-connection.json').readAsStringSync());
      if (file case {'port': final int port}) {
        final Socket socket =
            await Socket.connect(InternetAddress.loopbackIPv4, port, timeout: const Duration(seconds: 1));
        socket.destroy();
        return true;
      }
    } on FileSystemException {
      // none
    } on FormatException {
      // not finished
    } on SocketException {
      // of one that has crashed
    }
    return false;
  }

  ServerSocket? _server;
  String _token = '';
  bool _stopped = false;
  final Set<Socket> _agents = <Socket>{};
  // all calls, of all agents, one after the other
  Future<void> _queue = Future<void>.value();

  // a call with a large picture or a chapter of text, not more
  static const int _maxLine = 32 * 1024 * 1024;

  /// The number of agents connected.
  int get connections => _agents.length;

  File get _connectionFile => File('$folder${Platform.pathSeparator}agent-connection.json');
  File get _toolsFile => File('$folder${Platform.pathSeparator}agent-tools.json');

  /// Listens from now on.
  Future<void> start() async {
    final ServerSocket server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    if (_stopped) {
      await server.close();
      return;
    }
    _server = server;
    final Random random = Random.secure();
    _token = base64Url.encode(<int>[for (int i = 0; i < 32; i++) random.nextInt(256)]);
    server.listen(_connected);
    Directory(folder).createSync(recursive: true);
    // readable for the user alone before anything is in it (on Windows the
    // folder is)
    final File file = _connectionFile;
    if (file.existsSync()) file.deleteSync();
    file.createSync(exclusive: true);
    if (!Platform.isWindows) {
      final ProcessResult chmod = await Process.run('chmod', <String>['600', file.path]);
      if (chmod.exitCode != 0) throw FileSystemException('cannot be protected', file.path);
    }
    if (_stopped) {
      _deleteFile();
      return;
    }
    file.writeAsStringSync(jsonEncode(<String, Object?>{'port': server.port, 'pid': pid, 'token': _token}));
  }

  /// Tells the agents that [tools] are there now, and keeps them for agents
  /// that start while wxoffice does not run.
  void toolsChanged(List<Map<String, Object?>> tools) {
    try {
      Directory(folder).createSync(recursive: true);
      _toolsFile.writeAsStringSync(jsonEncode(<String, Object?>{'tools': tools}));
    } on FileSystemException {
      // only for agents that start later
    }
    for (final Socket agent in _agents) {
      _send(agent, const <String, Object?>{'jsonrpc': '2.0', 'method': 'notifications/tools/list_changed'});
    }
  }

  /// Ends all connections and listens no more.
  void stop() {
    if (_stopped) return;
    _stopped = true;
    if (_server != null) _deleteFile();
    unawaited(_server?.close());
    for (final Socket agent in _agents.toList()) {
      agent.destroy();
    }
    _agents.clear();
  }

  // (unless another wxoffice that runs has written it since)
  void _deleteFile() {
    try {
      final String text = _connectionFile.readAsStringSync();
      if (text.isEmpty || text.contains(_token)) _connectionFile.deleteSync();
    } on FileSystemException {
      // gone already
    }
  }

  void _connected(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    bool known = false;
    final BytesBuilder line = BytesBuilder(copy: false);
    final Timer patience = Timer(const Duration(seconds: 5), () {
      if (!known) socket.destroy();
    });
    void ended() {
      patience.cancel();
      socket.destroy();
      if (_agents.remove(socket)) _onChanged();
    }

    void received(Uint8List bytes) {
      int start = 0;
      while (true) {
        final int end = bytes.indexOf(10, start);
        final int length = line.length + (end < 0 ? bytes.length : end) - start;
        if (length > (known ? _maxLine : 200)) {
          ended();
          return;
        }
        line.add(Uint8List.sublistView(bytes, start, end < 0 ? bytes.length : end));
        if (end < 0) return;
        start = end + 1;
        final Map<String, Object?>? message = _decode(line.takeBytes());
        if (!known) {
          if (_stopped || message == null || message['token'] != _token) {
            ended();
            return;
          }
          known = true;
          _agents.add(socket);
          socket.write('ok\n');
          _onChanged();
        } else if (message != null) {
          _queue = _queue.then((_) => _answer(socket, message));
        }
      }
    }

    // (errors of writing are told by done)
    socket.done.then((_) {}, onError: (Object _) => ended());
    socket.listen(received, onError: (Object _) => ended(), onDone: ended, cancelOnError: true);
  }

  Map<String, Object?>? _decode(Uint8List line) {
    try {
      final Object? message = jsonDecode(utf8.decode(line));
      return message is Map<String, Object?> ? message : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _answer(Socket socket, Map<String, Object?> message) async {
    // what an agent has left behind is not done any more
    if (!_agents.contains(socket)) return;
    Map<String, Object?>? answer;
    try {
      answer = await _handle(message);
    } on Object catch (e) {
      answer = <String, Object?>{
        'jsonrpc': '2.0',
        'id': message['id'],
        'error': <String, Object?>{'code': -32603, 'message': '$e'},
      };
    }
    if (answer != null && _agents.contains(socket)) _send(socket, answer);
  }

  void _send(Socket socket, Map<String, Object?> message) => socket.add(utf8.encode('${jsonEncode(message)}\n'));
}
