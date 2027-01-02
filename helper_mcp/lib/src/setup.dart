// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Entering wxoffice-mcp in the settings of the agents, see README.md.
//
// The settings belong to other programs and may hold other servers, passwords
// and whatever else. So nothing but the entry "wxoffice" is touched: the file
// is not written anew from what was understood of it, all other characters stay
// as they are. A file that is not understood is left alone.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'settings.dart';
import 'system.dart';

// ---- Files ----

String _join(List<String> parts) => parts.join(Platform.pathSeparator);

bool _exists(String path) => FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

String _read(String path) {
  if (!_exists(path)) return '';
  try {
    final List<int> bytes = File(path).readAsBytesSync();
    // (the decoder drops a byte order mark)
    final bool hasMark = bytes.length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf;
    return (hasMark ? '\ufeff' : '') + utf8.decode(bytes);
  } on FileSystemException {
    throw const SetupError('not_readable', 'the settings cannot be read');
  } on FormatException {
    throw const SetupError.notUnderstood('the settings are not UTF-8');
  }
}

// Replaces the settings at once, not in steps; the old ones stay beside them.
void _write(String path, String before, String after) {
  if (before == after) return;
  File(path).parent.createSync(recursive: true);
  // (a link, e.g. to a folder with all settings of the user, stays one)
  final bool isThere = _exists(path);
  final File file = File(isThere ? File(path).resolveSymbolicLinksSync() : path);
  final File copy = File('${file.path}.before-wxoffice'), next = File('${file.path}.wxoffice-new');
  if (next.existsSync()) next.deleteSync();
  try {
    // a copy has the rights of the settings, which may hold passwords
    if (isThere) {
      if (before.isNotEmpty) {
        if (copy.existsSync()) copy.deleteSync();
        file.copySync(copy.path);
      }
      file.copySync(next.path);
    } else {
      withPrivateFiles(next.createSync);
    }
    next.writeAsStringSync(after, flush: true);
    if (_read(file.path) != before) {
      throw const SetupError('changed', 'the settings have just been changed by another program');
    }
    next.renameSync(file.path);
  } on Object {
    if (next.existsSync()) next.deleteSync();
    rethrow;
  }
}

// ---- The agents ----

String _variable(String name) => Platform.environment[name] ?? '';

// The folder in a variable, else the other one.
String _folderIn(String name, String other) => _variable(name).isEmpty ? other : _variable(name);

String get _home {
  final String home = _variable(Platform.isWindows ? 'USERPROFILE' : 'HOME');
  if (home.isEmpty) throw const SetupError('no_home', 'the folder of the user is not known');
  return home;
}

String _linuxFolder(String variable, List<String> other) =>
    _variable(variable).startsWith('/') ? _variable(variable) : _join(<String>[_home, ...other]);

// Where programs keep their data for the user.
String get _dataHome => Platform.isWindows
    ? _variable('APPDATA')
    : Platform.isMacOS
    ? _join(<String>[_home, 'Library', 'Application Support'])
    : _linuxFolder('XDG_DATA_HOME', <String>['.local', 'share']);

// Where programs keep their settings, on Linux.
String get _configHome => _linuxFolder('XDG_CONFIG_HOME', <String>['.config']);

// The folders in [folder] whose names begin with [start], in any case.
Iterable<String> _foldersIn(String folder, String start) {
  try {
    return <String>[
      for (final FileSystemEntity entry in Directory(folder).listSync())
        if (entry is Directory && entry.path.substring(folder.length + 1).toLowerCase().startsWith(start)) entry.path,
    ]..sort();
  } on FileSystemException {
    return const <String>[];
  }
}

// Where Claude Desktop keeps its settings. On Windows that depends on how it was
// installed: as a package (MSIX) it has a folder of its own, in older versions
// the private one that Windows gives a package in place of %APPDATA%. Folders of
// an earlier installation may be left, so the one used last counts.
String get _claudeDesktopFolder {
  if (Platform.isLinux) return _join(<String>[_configHome, 'Claude']);
  final String usual = _join(<String>[_dataHome, 'Claude']);
  final String local = _variable('LOCALAPPDATA');
  if (!Platform.isWindows || local.isEmpty) return usual;
  final List<String> folders = <String>[
    ..._foldersIn(_join(<String>[local, 'Claude-Data']), 'claude'),
    for (final String package in _foldersIn(_join(<String>[local, 'Packages']), 'claude_'))
      _join(<String>[package, 'LocalCache', 'Roaming', 'Claude']),
    usual,
  ];
  String? found;
  DateTime? last;
  for (final String folder in folders) {
    if (!_exists(folder)) continue;
    // written each time Claude Desktop runs
    final FileStat state = FileStat.statSync(_join(<String>[folder, 'Local State']));
    final DateTime? used = state.type == FileSystemEntityType.notFound ? null : state.modified;
    if (found == null || used != null && (last == null || used.isAfter(last))) {
      found = folder;
      last = used;
    }
  }
  return found ?? usual;
}

String get _ownProgram => Platform.resolvedExecutable;

// The program with this name, null if it is not found. A program started from
// the desktop has not the PATH of the terminal, so usual places are looked at, too.
String? _findProgram(String name) {
  final List<String> folders = <String>[
    ..._variable('PATH').split(Platform.isWindows ? ';' : ':'),
    _join(<String>[_home, '.local', 'bin']),
    if (Platform.isWindows)
      _join(<String>[_variable('APPDATA'), 'npm'])
    else ...<String>['$_home/.claude/local', '$_home/.npm-global/bin', '/opt/homebrew/bin', '/usr/local/bin'],
  ];
  for (final String ending in Platform.isWindows ? <String>['.exe', '.cmd'] : <String>['']) {
    for (final String folder in folders) {
      if (folder.isEmpty) continue;
      final String path = _join(<String>[folder, '$name$ending']);
      final FileStat stat = FileStat.statSync(path);
      if (stat.type == FileSystemEntityType.file && (Platform.isWindows || stat.mode & 0x49 != 0)) return path;
    }
  }
  return null;
}

class _Agent {
  const _Agent(
    this.id,
    this.name,
    this.settings,
    this.path, {
    this.program,
    this.places = const <String>[],
    this.needsStart = false,
  });

  final String id, name;
  final Settings settings;
  final String Function() path; // of its settings
  final String? program; // to look for
  final List<String> places; // it is there if one of these is, ~ is the home folder
  final bool needsStart; // makes its settings at its first start, which must not miss them

  bool get isFound =>
      _exists(id == 'claude-code' ? path() : File(path()).parent.path) ||
      places.any((String place) => _exists(place.replaceFirst('~', _home))) ||
      program != null && _findProgram(program!) != null;

  bool get isClaudeCode => id == 'claude-code';
}

final List<_Agent> _agents = <_Agent>[
  _Agent(
    'claude-desktop',
    'Claude Desktop',
    const JsonSettings(),
    () => _join(<String>[_claudeDesktopFolder, 'claude_desktop_config.json']),
  ),
  _Agent(
    'claude-code',
    'Claude Code',
    const JsonSettings(),
    () => _join(<String>[_home, '.claude.json']),
    program: 'claude',
  ),
  // the program ChatGPT for the desktop shares them with Codex
  _Agent(
    'chatgpt',
    'ChatGPT',
    const TomlSettings(),
    () => _join(<String>[
      _folderIn('CODEX_HOME', _join(<String>[_home, '.codex'])),
      'config.toml',
    ]),
    program: 'codex',
    places: <String>['/Applications/ChatGPT.app'],
  ),
  // for its program in the terminal and for VS Code
  _Agent(
    'copilot',
    'GitHub Copilot',
    const JsonSettings(
      before: <String, Object?>{'type': 'stdio'},
      after: <String, Object?>{
        'args': <String>[],
        'tools': <String>['*'],
      },
    ),
    () => _join(<String>[
      _folderIn('COPILOT_HOME', _join(<String>[_home, '.copilot'])),
      'mcp-config.json',
    ]),
    program: 'copilot',
    places: <String>['~/.vscode'],
  ),
  _Agent(
    'goose',
    'Goose',
    const GooseSettings(),
    () => Platform.isWindows
        ? _join(<String>[_dataHome, 'Block', 'goose', 'config', 'config.yaml'])
        : _join(<String>[_configHome, 'goose', 'config.yaml']),
    program: 'goose',
    places: <String>['/Applications/Goose.app'],
    needsStart: true,
  ),
  _Agent(
    'jan',
    'Jan',
    const JsonSettings(after: <String, Object?>{'args': <String>[], 'env': <String, String>{}, 'active': true}),
    () {
      // (the user can have moved the folder)
      final String jan = _join(<String>[_dataHome, 'Jan']);
      final String moved = jsonString(_read(_join(<String>[jan, 'settings.json'])), 'data_folder') ?? '';
      final String data = moved.isEmpty ? _join(<String>[jan, 'data']) : moved;
      return _join(<String>[_folderIn('JAN_DATA_FOLDER', data), 'mcp_config.json']);
    },
    places: <String>['/Applications/Jan.app'],
    needsStart: true,
  ),
];

// Runs a command of Claude Code, which changes its settings all the time: they
// are not written here.
Future<void> _runClaude(String claude, List<String> command) async {
  final ProcessResult result = await Process.run(claude, <String>['mcp', ...command]);
  if (result.exitCode == 0) return;
  final String errors = '${result.stderr}'.trim();
  final String text = (errors.isEmpty ? '${result.stdout}'.trim() : errors).replaceAll(RegExp(r'\s*\n'), ' ');
  throw SetupError('claude_failed', 'Claude Code: ${text.length > 500 ? text.substring(0, 500) : text}');
}

// The state is "none", "ready", or "other" if another program is entered, e.g.
// since wxoffice was moved.
Map<String, Object?> _status(_Agent agent) {
  final Map<String, Object?> result = <String, Object?>{'id': agent.id, 'name': agent.name};
  try {
    final String path = agent.path();
    result['found'] = agent.isFound;
    result['settings'] = path;
    // what to type if it cannot be done from here
    if (agent.isClaudeCode && _findProgram('claude') == null) {
      result['command'] = 'claude mcp add --scope user wxoffice -- "$_ownProgram"';
    }
    final String? program = agent.settings.program(_read(path));
    result['state'] = program == null
        ? 'none'
        : program == _ownProgram
        ? 'ready'
        : 'other';
    if (program != null) result['program'] = program.isEmpty ? '?' : program;
  } on SetupError catch (error) {
    result.addAll(<String, Object?>{'error': error.code, 'message': error.message});
  }
  return result;
}

Future<void> _change(_Agent agent, {required bool install}) async {
  final Settings settings = agent.settings;
  final String program = _ownProgram;
  // a disk image, or where macOS runs a program that was not installed
  if (install && (program.startsWith('/Volumes/') || program.contains('/AppTranslocation/'))) {
    throw const SetupError('not_installed', 'wxoffice must be installed first, e.g. in the folder Applications');
  }

  final String path = agent.path();
  final String before = _read(path);
  final String? entered = settings.program(before);
  if (entered == (install ? program : null)) return;
  if (install && !agent.isFound) throw const SetupError('not_found', 'this agent is not on this computer');
  if (agent.isClaudeCode) {
    final String? claude = _findProgram('claude');
    if (claude == null) throw const SetupError('no_claude', 'the program claude was not found');
    if (entered == '') throw const SetupError.otherEntry();
    if (entered != null) await _runClaude(claude, <String>['remove', '--scope', 'user', 'wxoffice']);
    if (install) await _runClaude(claude, <String>['add', '--scope', 'user', 'wxoffice', '--', program]);
    return;
  }
  if (!install && entered == '') throw const SetupError.otherEntry();
  if (install && agent.needsStart && !_exists(path)) {
    throw const SetupError('not_started', 'start this agent once before');
  }
  final String after = install ? settings.withEntry(before, program) : settings.withoutEntry(before);
  if (settings.program(after) != (install ? program : null)) throw const SetupError.notUnderstood();
  _write(path, before, after);
}

// ---- The commands ----

// Prints what [command] returns, or its error, as JSON. Returns the exit code.
Future<int> _run(FutureOr<Map<String, Object?>> Function() command) async {
  // wxoffice waits for this program: it ends, even if Claude Code does not
  final Timer timer = Timer(const Duration(seconds: 20), () => exit(3));
  Map<String, Object?> result;
  int code = 0;
  try {
    result = await command();
  } on SetupError catch (error) {
    result = <String, Object?>{'error': error.code, 'message': error.message};
    code = 1;
  } on IOException catch (error) {
    result = <String, Object?>{'error': 'not_writable', 'message': '$error'};
    code = 1;
  }
  timer.cancel();
  stdout.writeln(jsonEncode(result));
  return code;
}

/// Prints which agents are on this computer and know wxoffice, as JSON.
/// Returns the exit code.
Future<int> showStatus() => _run(() => <String, Object?>{'agents': _agents.map(_status).toList()});

/// Lets the agent [id] know wxoffice, or takes that back, and prints its state
/// as JSON. Returns the exit code.
Future<int> changeAgent(String id, {required bool install}) => _run(() async {
  final _Agent? agent = _agents.where((_Agent a) => a.id == id).firstOrNull;
  if (agent == null) {
    throw SetupError('unknown', 'known agents: ${_agents.map((_Agent a) => a.id).join(', ')}');
  }
  await _change(agent, install: install);
  return _status(agent);
});
