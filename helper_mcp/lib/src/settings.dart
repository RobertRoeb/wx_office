// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The settings of agents as text: finding, adding and removing the entry of
// wxoffice. All other characters stay as they are, and what is not understood
// for certain is refused.

import 'dart:convert';

/// Why something was not done; [code] is for programs.
class SetupError implements Exception {
  /// Creates the error.
  const SetupError(this.code, this.message);

  /// The settings are in a form that is not understood.
  const SetupError.notUnderstood([String message = 'the settings are not understood'])
    : this('not_understood', message);

  /// There is an entry, but not one of this program.
  const SetupError.otherEntry() : this('other_entry', 'the settings have another server with the name wxoffice');

  /// For programs.
  final String code;

  /// For people.
  final String message;
}

const String _name = 'wxoffice';

/// One kind of settings. All methods throw a [SetupError].
abstract class Settings {
  /// For subclasses.
  const Settings();

  /// The program that the entry of wxoffice starts, null if there is no entry,
  /// empty if it is not understood.
  String? program(String text);

  /// The settings with an entry for [program]; in one that is there already
  /// only the program is changed.
  String withEntry(String text, String program);

  /// The settings without the entry.
  String withoutEntry(String text);
}

String _lineEnd(String text) => text.contains('\r\n') ? '\r\n' : '\n';

// The string that a value of TOML or YAML starts with: "…" or '…', in YAML
// also as it is up to a comment. Empty if it is something else.
String _scalar(String value, {bool plain = false}) {
  if (RegExp(r'^"(?:\\.|[^"\\])*"').stringMatch(value) case final String quoted) {
    try {
      return jsonDecode(quoted) as String;
    } on FormatException {
      return '';
    }
  }
  // ('' is one ' in YAML; not looked at)
  if (RegExp(r"^'([^']+)'(?!')").firstMatch(value) case final Match quoted) return quoted[1]!;
  if (!plain || RegExp(r'''^(["'|>&*!{\[%@`]|$)''').hasMatch(value)) return '';
  return value.split(' #').first.trim();
}

// ---- JSON: {"mcpServers": {"wxoffice": {"command": …}}} ----

/// The value of [name] in the outermost object of JSON if it is a string.
String? jsonString(String text, String name) {
  final Object? root = _JsonText(text).root;
  final Object? value = root is Map<String, Object?> ? root[name] : null;
  return value is String ? value : null;
}

// Where a member of an object is in the text: its name, its value, its end.
typedef _Member = ({String name, int start, int value, int end});

// JSON that is read by the Dart library, and where its members are.
class _JsonText {
  _JsonText(this.text) {
    try {
      final String json = text.startsWith('\ufeff') ? text.substring(1) : text;
      root = json.trim().isEmpty ? null : jsonDecode(json);
    } on FormatException {
      throw const SetupError.notUnderstood('the settings are not plain JSON');
    }
  }

  static final RegExp _token = RegExp(r'"[^"\\]*(?:\\.[^"\\]*)*"|[{}\[\],:]|[^\s{}\[\],:"\ufeff]+');

  final String text;
  late final Object? root; // null if the text is empty

  int get start => _token.firstMatch(text)!.start;

  // The members of the object at [position].
  List<_Member> members(int position) {
    if (text[position] != '{') throw const SetupError.notUnderstood();
    final List<_Member> result = <_Member>[];
    int depth = 0, end = position;
    Match? name;
    int? value;
    for (final Match match in _token.allMatches(text, position)) {
      final String token = match[0]!;
      if (depth == 1) {
        if (token == ',' || token == '}') {
          if (name != null) {
            result.add((name: jsonDecode(name[0]!) as String, start: name.start, value: value!, end: end));
          }
          if (token == '}') break;
          name = value = null;
        } else if (name == null) {
          name = match;
        } else if (token != ':') {
          value ??= match.start;
        }
      }
      if (token == '{' || token == '[') depth++;
      if (token == '}' || token == ']') depth--;
      end = match.end;
    }
    return result;
  }

  // The member [name] of the object at [position]. Which one of two counts is
  // not known.
  _Member? member(int position, String name) {
    final List<_Member> found = members(position).where((_Member m) => m.name == name).toList();
    if (found.length > 1) throw SetupError.notUnderstood('the settings have "$name" twice');
    return found.firstOrNull;
  }

  Object? valueOf(_Member member) => jsonDecode(text.substring(member.value, member.end));

  // The text with one more member at the end of the object at [position], laid
  // out like the member before it. The value is a list of lines.
  String withMember(int position, String name, List<String> value) {
    final List<_Member> before = members(position);
    String indentAt(int i) =>
        RegExp(r'[ \t]*').stringMatch(text.substring(i == 0 ? 0 : text.lastIndexOf('\n', i) + 1))!;
    final String outer = indentAt(position);
    final String own = before.isEmpty ? '' : indentAt(before.last.start);
    final String line = _lineEnd(text);
    final String indent = own.length > outer.length ? own : '$outer  ';
    final String added = '$line$indent${jsonEncode(name)}: ${value.join('$line$indent')}';
    if (before.isEmpty) {
      return '${text.substring(0, position + 1)}$added$line$outer${text.substring(text.indexOf('}', position))}';
    }
    final int last = before.last.end;
    // (the closing brace may be in the line of the last member)
    final int close = text.indexOf('}', last);
    final String rest = text.substring(last, close).contains('\n')
        ? text.substring(last)
        : '$line$outer${text.substring(close)}';
    return '${text.substring(0, last)},$added$rest';
  }
}

/// The settings of Claude, GitHub Copilot and Jan.
class JsonSettings extends Settings {
  /// Creates the settings; [before] and [after] are what an entry has beside
  /// its "command".
  const JsonSettings({this.before = const <String, Object?>{}, this.after = const <String, Object?>{}});

  /// Members before "command".
  final Map<String, Object?> before;

  /// Members after "command".
  final Map<String, Object?> after;

  static const String _servers = 'mcpServers';

  static _Member? _entry(_JsonText json) {
    if (json.root == null && json.text.replaceFirst('\ufeff', '').trim().isEmpty) return null;
    final _Member? servers = json.member(json.start, _servers);
    return servers == null ? null : json.member(servers.value, _name);
  }

  @override
  String? program(String text) {
    final _JsonText json = _JsonText(text);
    final _Member? entry = _entry(json);
    if (entry == null) return null;
    if (json.valueOf(entry) is! Map<String, Object?>) return '';
    final _Member? command = json.member(entry.value, 'command');
    final Object? program = command == null ? null : json.valueOf(command);
    return program is String ? program : '';
  }

  @override
  String withEntry(String text, String program) {
    _JsonText json = _JsonText(text.trim().isEmpty ? '{}\n' : text);
    if (_entry(json) case final _Member entry) {
      // what the user has added to the entry stays
      final bool isObject = json.valueOf(entry) is Map<String, Object?>;
      final _Member? command = isObject ? json.member(entry.value, 'command') : null;
      if (command == null) throw const SetupError.otherEntry();
      return json.text.replaceRange(command.value, command.end, jsonEncode(program));
    }
    final List<String> members = <String>[
      for (final MapEntry<String, Object?>(:String key, :Object? value) in <String, Object?>{
        ...before,
        'command': program,
        ...after,
      }.entries)
        '  ${jsonEncode(key)}: ${jsonEncode(value)}',
    ];
    if (json.member(json.start, _servers) == null) {
      json = _JsonText(json.withMember(json.start, _servers, <String>['{}']));
    }
    return json.withMember(json.member(json.start, _servers)!.value, _name, <String>[
      '{',
      for (final String member in members) member == members.last ? member : '$member,',
      '}',
    ]);
  }

  @override
  String withoutEntry(String text) {
    final _Member? entry = _entry(_JsonText(text));
    if (entry == null) return text;
    // with the comma before it, or if it is the first one that after it
    final String before = text.substring(0, entry.start).trimRight(), after = text.substring(entry.end);
    if (before.endsWith(',')) return before.substring(0, before.length - 1) + after;
    final String next = after.trimLeft();
    return next.startsWith(',') ? text.substring(0, entry.start) + next.substring(1).trimLeft() : before + next;
  }
}

// ---- TOML: [mcp_servers.wxoffice] ----

// A line, or several if a value goes on; in [code] the characters of all texts
// are x and those of comments spaces. [name] is that of a table that begins here.
class _TomlLine {
  _TomlLine(this.text, this.code) {
    final String line = code.trimRight();
    if (!line.trimLeft().startsWith('[')) return;
    isList = line.trimLeft().startsWith('[[');
    final int start = code.indexOf('[') + (isList ? 2 : 1), end = line.length - (isList ? 2 : 1);
    if (end > start && line.endsWith(isList ? ']]' : ']')) name = key(text.substring(start, end));
    if (name.isEmpty) throw const SetupError.notUnderstood('the settings have a table whose name is not understood');
  }

  final String text, code;
  List<String> name = const <String>[];
  bool isList = false;

  bool get isNothing => code.trim().isEmpty;
  bool get isTable => name.isNotEmpty;
  bool get isEntry => name.length >= 2 && name[0] == 'mcp_servers' && name[1] == _name;

  // The parts of a key, a."b.c"; empty if it is not understood.
  static List<String> key(String text) {
    const String part = r'''\s*("[^"\\]*"|'[^']*'|[^\s."']+)\s*''';
    if (!RegExp('^$part(?:\\.$part)*\$').hasMatch(text)) return const <String>[];
    return <String>[
      for (final Match match in RegExp(part).allMatches(text)) match[1]!.replaceAll(RegExp('^["\']|["\']\$'), ''),
    ];
  }

  // What is before "=" of a line that is no table.
  List<String> get assigned => key(text.substring(0, code.indexOf('=')));
}

/// The settings of ChatGPT and Codex.
class TomlSettings extends Settings {
  /// Creates the settings.
  const TomlSettings();

  static final RegExp _textOrComment = RegExp(
    r'"""(?:\\[^]|[^\\])*?"{3,5}'
    r"|'''[^]*?'{3,5}"
    r'|"(?:\\.|[^"\\\n])*"'
    r"|'[^'\n]*'"
    r'|#[^\n]*',
  );

  static List<_TomlLine> _lines(String text) {
    // quotes and brackets in texts and comments do not count
    final String code = text.replaceAllMapped(
      _textOrComment,
      (Match m) => (m[0]!.startsWith('#') ? ' ' : 'x') * m[0]!.length,
    );
    if (code.contains(RegExp('["\']'))) throw const SetupError.notUnderstood('the settings have a text without an end');
    final List<_TomlLine> result = <_TomlLine>[];
    int start = 0, depth = 0;
    for (int i = 0; i < code.length; i++) {
      if ('[{'.contains(code[i])) depth++;
      if (']}'.contains(code[i])) depth--;
      if (i < code.length - 1 && (code[i] != '\n' || depth > 0)) continue;
      result.add(_TomlLine(text.substring(start, i + 1), code.substring(start, i + 1)));
      start = i + 1;
    }
    if (depth != 0) throw const SetupError.notUnderstood('the settings are not complete');
    _check(result);
    return result;
  }

  static void _check(List<_TomlLine> lines) {
    List<String> table = const <String>[];
    for (final _TomlLine line in lines) {
      if (line.isTable) {
        table = line.name;
        if (line.isList && table[0] == 'mcp_servers') {
          throw const SetupError.notUnderstood('mcp_servers is a list in the settings');
        }
      } else if (!line.isNothing) {
        if (!line.code.contains('=')) throw const SetupError.notUnderstood();
        // the servers written in another way: mcp_servers = {…}, mcp_servers.x.y = …
        final String? first = line.assigned.firstOrNull;
        if (table.isEmpty && first == 'mcp_servers' ||
            table.length == 1 && table[0] == 'mcp_servers' && first == _name) {
          throw const SetupError.notUnderstood('the settings have the servers in a form that is not understood');
        }
      }
    }
    if (lines.where((_TomlLine l) => l.isEntry && l.name.length == 2).length > 1) {
      throw const SetupError.notUnderstood('the settings have wxoffice twice');
    }
  }

  // The end of the table that begins in line [i].
  static int _endOf(List<_TomlLine> lines, int i) {
    final int next = lines.indexWhere((_TomlLine l) => l.isTable, i + 1);
    return next < 0 ? lines.length : next;
  }

  // The index of the line with the command, -1 if there is none.
  static int _command(List<_TomlLine> lines) {
    final int start = lines.indexWhere((_TomlLine l) => l.isEntry && l.name.length == 2);
    if (start < 0) return -1;
    final int i = lines.indexWhere(
      (_TomlLine l) => !l.isNothing && !l.isTable && l.assigned.length == 1 && l.assigned[0] == 'command',
      start + 1,
    );
    return i < _endOf(lines, start) ? i : -1;
  }

  @override
  String? program(String text) {
    final List<_TomlLine> lines = _lines(text);
    if (!lines.any((_TomlLine l) => l.isEntry)) return null;
    final int i = _command(lines);
    return i < 0 ? '' : _scalar(lines[i].text.substring(lines[i].code.indexOf('=') + 1).trim());
  }

  @override
  String withEntry(String text, String program) {
    final List<_TomlLine> lines = _lines(text);
    final String end = _lineEnd(text), command = 'command = ${jsonEncode(program)}$end';
    if (lines.any((_TomlLine l) => l.isEntry)) {
      final int i = _command(lines);
      if (i < 0) throw const SetupError.otherEntry();
      return <String>[for (final (int k, _TomlLine line) in lines.indexed) k == i ? command : line.text].join();
    }
    final String before = text.isEmpty || text.endsWith('\n') ? text : '$text$end';
    return '$before${before.trim().isEmpty ? '' : end}[mcp_servers.$_name]$end$command';
  }

  @override
  String withoutEntry(String text) {
    final List<_TomlLine> lines = _lines(text);
    for (int i = lines.length - 1; i >= 0; i--) {
      if (!lines[i].isEntry) continue;
      final int next = _endOf(lines, i);
      int from = i, to = next;
      if (next == lines.length) {
        while (from > 0 && lines[from - 1].text.trim().isEmpty) {
          from--;
        }
      } else {
        // comments before the next table are for that one
        while (to > i + 1 && lines[to - 1].isNothing) {
          to--;
        }
        while (to < next && lines[to].text.trim().isEmpty) {
          to++;
        }
      }
      lines.removeRange(from, to);
      i = from;
    }
    return lines.map((_TomlLine l) => l.text).join();
  }
}

// ---- YAML: extensions: wxoffice:, as Goose writes it ----

/// The settings of Goose.
class GooseSettings extends Settings {
  /// Creates the settings.
  const GooseSettings();

  static List<String> _lines(String text) => <String>[
    for (final Match match in RegExp(r'[^\n]*\n|[^\n]+').allMatches(text)) match[0]!,
  ];

  static bool _isNothing(String line) => line.trim().isEmpty || line.trimLeft().startsWith('#');

  static int _indentOf(String line) => line.length - line.replaceFirst(RegExp('^ +'), '').length;

  // The name and the value of a line, without a comment.
  static (String, String) _split(String line) {
    final String text = line.trim().split(' #').first.trim();
    final int colon = text.indexOf(':');
    return colon < 0 ? (text, '') : (text.substring(0, colon).trim(), text.substring(colon + 1).trim());
  }

  // Where the extensions and wxoffice are: indexes of lines, -1 for none;
  // the entry ends before [end].
  static ({int extensions, int entry, int end, int indent, int count}) _look(List<String> lines) {
    int extensions = -1, entry = -1, end = -1, indent = 2, count = 0;
    bool inside = false, started = false;
    for (final (int n, String line) in lines.indexed) {
      if (_isNothing(line)) continue;
      final int own = _indentOf(line);
      if (line[own] == '\t') throw const SetupError.notUnderstood('the settings have tabs in front');
      final (String name, String value) = _split(line);
      if (own == 0) {
        inside = false;
        final bool isStart = name == '---' && !started;
        started = true;
        // (a list may be as far left as its name)
        if (isStart || line.startsWith('- ') || line.trim() == '-') continue;
        if (RegExp(r'^[{\[%?&*!|>.\-]').hasMatch(line) || !line.split(' #').first.contains(':')) {
          throw const SetupError.notUnderstood();
        }
        if (!RegExp('^["\']?extensions["\']?\$').hasMatch(name)) continue;
        if (name != 'extensions' || extensions >= 0 || !<String>['', '{}', 'null', '~'].contains(value)) {
          throw const SetupError.notUnderstood('the settings have the extensions in a form that is not understood');
        }
        extensions = n;
        inside = value.isEmpty;
      } else if (inside) {
        if (count == 0) indent = own;
        if (own < indent) throw const SetupError.notUnderstood('the settings have extensions that are not in line');
        if (own > indent) continue;
        count++;
        if (entry >= 0 && end < 0) end = n;
        if (!RegExp('^["\']?$_name["\']?\$').hasMatch(name)) continue;
        if (entry >= 0) throw const SetupError.notUnderstood('the settings have wxoffice twice');
        if (value.isNotEmpty) throw const SetupError.otherEntry();
        entry = n;
      }
    }
    if (entry >= 0 && end < 0) {
      // up to the next name at the left, without the comments before it
      end = entry + 1;
      for (int n = end; n < lines.length && (_isNothing(lines[n]) || lines[n].startsWith(' ')); n++) {
        if (!_isNothing(lines[n])) end = n + 1;
      }
    }
    return (extensions: extensions, entry: entry, end: end, indent: indent, count: count);
  }

  // The index of the line with the program in the entry, -1 if there is none.
  static int _command(List<String> lines, int entry, int end) {
    final int first = lines.indexWhere((String line) => !_isNothing(line), entry + 1);
    if (first < 0) return -1;
    final int i = lines.indexWhere((String l) => l.startsWith('${' ' * _indentOf(lines[first])}cmd:'), first);
    return i < end ? i : -1;
  }

  @override
  String? program(String text) {
    final List<String> lines = _lines(text);
    final (:int entry, :int end, extensions: _, indent: _, count: _) = _look(lines);
    if (entry < 0) return null;
    final int i = _command(lines, entry, end);
    return i < 0 ? '' : _scalar(lines[i].substring(lines[i].indexOf(':') + 1).trim(), plain: true);
  }

  @override
  String withEntry(String text, String program) {
    final List<String> lines = _lines(text);
    final String end = _lineEnd(text);
    final place = _look(lines);
    if (place.entry >= 0) {
      final int i = _command(lines, place.entry, place.end);
      if (i < 0) throw const SetupError.otherEntry();
      lines[i] = '${lines[i].substring(0, lines[i].indexOf(':'))}: ${jsonEncode(program)}$end';
      return lines.join();
    }
    final String indent = ' ' * place.indent;
    final String entry = <String>[
      '$indent$_name:',
      for (final String line in <String>[
        'enabled: true',
        'type: stdio',
        'name: $_name',
        'description: Work in the document that is open in wxoffice',
        'cmd: ${jsonEncode(program)}',
        'args: []',
        'timeout: 300',
      ])
        '$indent  $line',
      '',
    ].join(end);
    if (place.extensions >= 0) {
      // (as the first one; "extensions: {}" has none)
      lines[place.extensions] = 'extensions:$end$entry';
      return lines.join();
    }
    return '$text${text.isEmpty || text.endsWith('\n') ? '' : end}extensions:$end$entry';
  }

  @override
  String withoutEntry(String text) {
    final List<String> lines = _lines(text);
    final place = _look(lines);
    if (place.entry < 0) return text;
    lines.removeRange(place.entry, place.end);
    // (without a value it is not a list of extensions any more)
    if (place.count == 1) lines[place.extensions] = 'extensions: {}${_lineEnd(text)}';
    return lines.join();
  }
}
