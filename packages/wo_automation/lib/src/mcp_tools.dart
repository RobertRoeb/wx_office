// The commands as tools of the Model Context Protocol (MCP).

part of '../wo_automation.dart';

/// A window that the user lets agents work in.
abstract interface class WoAgentWindow {
  /// The number an agent names the window with; it stays the same while the
  /// window is open.
  int get agentNumber;

  /// The commands of the window.
  WoCommandRegistry get commands;

  /// The name of the document.
  String get agentTitle;
}

/// Lets agents make new documents, also while no window is open to them.
abstract interface class WoAgentDocuments {
  /// Whether the user allows it now.
  bool get mayCreate;

  /// The commands that the window of a new document will have. They are never
  /// run, only listed: an agent may know the tools before it makes a document.
  WoCommandRegistry get commands;

  /// Shows a new empty document in a window that is open to agents. Throws a
  /// [WoCommandException] if that is not possible now.
  Future<WoAgentWindow> create();
}

/// Answers the requests `tools/list` and `tools/call` of an agent.
///
/// The commands `doc.…` and `file.…` that return data are tools of their own
/// (`doc.find` is `doc_find`: names of tools have no dots). All others are
/// reached with `find_command` and `run_command`, so that the list stays short;
/// these two are left out if the level allows no other command (reading only).
/// With several windows a tool needs the parameter `window`, see
/// `list_windows`; it is never guessed.
///
/// The rest of the protocol (`initialize`, `ping`) is answered by the helper
/// program that the agent starts, see `helper_mcp/README.md`, because it runs also
/// while wxoffice does not.
///
/// ```dart
/// final WoMcpTools tools = WoMcpTools(windows: () => frames, grant: () => WoGrant.edit);
/// final Map<String, Object?>? answer = await tools.handle(<String, Object?>{'id': 1, 'method': 'tools/list'});
/// ```
class WoMcpTools {
  /// Creates the tools for the windows that [windows] returns at the time of a
  /// call, with what [grant] allows then; [grantOf] tells where a window has
  /// another one. With [documents] agents can make new documents.
  WoMcpTools(
      {required List<WoAgentWindow> Function() windows,
      required WoGrant Function() grant,
      WoGrant Function(WoAgentWindow window)? grantOf,
      WoAgentDocuments? documents})
      : _windows = windows,
        _grant = grant,
        _grantOf = grantOf ?? ((_) => grant()),
        _documents = documents;

  final List<WoAgentWindow> Function() _windows;
  final WoGrant Function() _grant;
  final WoGrant Function(WoAgentWindow window) _grantOf;
  final WoAgentDocuments? _documents;

  bool get _mayCreate => _documents?.mayCreate ?? false;

  // ---- Protocol ----

  /// Answers [message], a request of JSON-RPC 2.0; null for a notification.
  Future<Map<String, Object?>?> handle(Map<String, Object?> message) async {
    final Object? id = message['id'];
    if (id == null) return null;
    Map<String, Object?> failed(int code, String text) => <String, Object?>{
          'jsonrpc': '2.0',
          'id': id,
          'error': <String, Object?>{'code': code, 'message': text},
        };
    final Object params = message['params'] ?? const <String, Object?>{};
    if (params is! Map<String, Object?>) return failed(-32602, 'params must be an object');
    final Map<String, Object?> result;
    switch (message['method']) {
      case 'tools/list':
        result = <String, Object?>{'tools': tools};
      case 'tools/call':
        final Object? name = params['name'];
        final Object arguments = params['arguments'] ?? const <String, Object?>{};
        if (name is! String || arguments is! Map<String, Object?>) {
          return failed(-32602, 'tools/call needs "name" (a string) and "arguments" (an object)');
        }
        result = await _call(name, arguments);
      default:
        return failed(-32601, 'unknown method "${message['method']}"');
    }
    return <String, Object?>{'jsonrpc': '2.0', 'id': id, 'result': result};
  }

  // ---- The tools ----

  /// The tools that the user allows now, as `tools/list` returns them; none
  /// without a window, unless agents may make new documents. Where windows have
  /// different levels it is the list of the highest one.
  List<Map<String, Object?>> get tools {
    final List<WoAgentWindow> windows = _windows();
    if (windows.isEmpty && !_mayCreate) return const <Map<String, Object?>>[];
    final WoCommandRegistry commands = windows.isEmpty ? _documents!.commands : windows.first.commands;
    // (a new document can be changed)
    WoAccess access = _mayCreate ? WoAccess.edit : WoAccess.read;
    for (final WoGrant grant in <WoGrant>[_grant(), ...windows.map(_grantOf)]) {
      if (grant.access.includes(access)) access = grant.access;
    }
    return <Map<String, Object?>>[
      _tool('list_windows', 'The windows of wxoffice that the user has allowed, with their documents', readOnly: true),
      if (_mayCreate) _tool(_createTool, _createDescription),
      for (final WoCommand<Object> command in commands.commandsFor(access).where(_isOwn))
        if (!_mayCreate || _toolName(command) != _createTool)
          _tool(_toolName(command), command.description.isEmpty ? command.label : command.description,
              schema: command.codec.jsonSchema, readOnly: command.isReadOnly, own: commands),
      // (the commands of a window that is not there yet are not known)
      if (windows.isEmpty ||
          commands.commandsFor(access).any((WoCommand<Object> command) => !_isOwn(command))) ...<Map<String, Object?>>[
        _tool('find_command', 'Finds commands of the ribbon and the keyboard by a part of their id or description, e.g. "bold", "table"',
            schema: _schemaOf(const <WoParamSpec>[WoParamSpec('text', WoParamType.string, description: 'Empty for all commands')]),
            readOnly: true),
        _tool(
            'run_command',
            'Runs a command from find_command. Most work on the selection: use doc_select before, or better '
                'one of the doc_ tools, which leave the selection of the user alone',
            schema: <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'command': <String, Object?>{'type': 'string', 'description': 'The id, e.g. "format.bold"'},
                'parameters': <String, Object?>{'type': 'object', 'description': 'As find_command describes them'},
              },
              'required': <String>['command'],
              'additionalProperties': false,
            }),
      ],
    ];
  }

  Map<String, Object?> _schemaOf(List<WoParamSpec> specs) => _WoSpecsCodec(specs).jsonSchema;

  Map<String, Object?> _tool(String name, String description, {Map<String, Object?>? schema, bool readOnly = false, WoCommandRegistry? own}) {
    final Map<String, Object?> all = schema ?? _schemaOf(const <WoParamSpec>[]);
    final Object? properties = all['properties'];
    return <String, Object?>{
      'name': name,
      'description': own == null ? description : _named(own, description),
      'inputSchema': <String, Object?>{
        ...all,
        'properties': <String, Object?>{
          if (properties is Map<String, Object?>)
            for (final MapEntry<String, Object?>(key: String key, value: Object? value) in properties.entries)
              key: own != null && value is Map<String, Object?> && value['description'] is String
                  ? <String, Object?>{...value, 'description': _named(own, value['description']! as String)}
                  : value,
          if (name != 'list_windows' && !(_mayCreate && name == _createTool))
            'window': <String, Object?>{
              'type': 'integer',
              'description': 'Number of the window (list_windows); needed if there are several',
            },
        },
      },
      'annotations': <String, Object?>{'readOnlyHint': readOnly, 'openWorldHint': false},
    };
  }

  // [text] of a command, which speaks of others by their ids (doc.info), with
  // the names of the tools.
  static String _named(WoCommandRegistry commands, String text) => text.replaceAllMapped(RegExp(r'\b(doc|file)\.[a-z_]+'), (Match m) {
        final WoCommand<Object>? command = commands.find(m[0]!);
        return command != null && _isOwn(command) ? _toolName(command) : m[0]!;
      });

  static String _toolName(WoCommand<Object> command) => command.id.replaceAll('.', '_');

  static bool _isOwn(WoCommand<Object> command) =>
      command is WoDataCommand && (command.id.startsWith('doc.') || command.id.startsWith('file.'));

  static const String _createTool = 'file_create';
  static const String _createDescription =
      'Makes a new empty document in a window of its own, which the other tools can read and change; '
      'the result has the number of the "window". The user decides whether it is saved';

  // ---- Calls ----

  Future<Map<String, Object?>> _call(String name, Map<String, Object?> arguments) async {
    final List<WoAgentWindow> windows = _windows();
    if (windows.isEmpty && !_mayCreate) {
      return _failed('not_allowed', 'the user lets agents work in no window of wxoffice');
    }
    if (_mayCreate && name == _createTool) return _create();
    if (name == 'list_windows') {
      return _ok(<String, Object?>{
        'access': _grant().access.name,
        'windows': <Object?>[
          for (final WoAgentWindow w in windows)
            <String, Object?>{
              'window': w.agentNumber,
              'document': w.agentTitle,
              if (_grantOf(w).access != _grant().access) 'access': _grantOf(w).access.name,
            },
        ],
      });
    }
    if (windows.isEmpty) {
      return _failed('not_found', 'no document is open to agents: $_createTool makes a new one, or the user opens one '
          'and lets agents work in it');
    }
    final Map<String, Object?> json = Map<String, Object?>.of(arguments);
    final Object? number = json.remove('window');
    if (number == null && windows.length > 1) {
      return _failed('invalid_parameters', 'there are ${windows.length} windows: give "window", see list_windows');
    }
    final WoAgentWindow? window =
        number == null ? windows.single : windows.where((WoAgentWindow w) => w.agentNumber == number).firstOrNull;
    if (window == null) return _failed('not_found', 'there is no window $number, see list_windows');

    switch (name) {
      case 'find_command':
        final Object text = json['text'] ?? '';
        if (text is! String) return _failed('invalid_parameters', '"text" must be a string');
        return _ok(<String, Object?>{'commands': _find(window, text)});
      case 'run_command':
        final Object? id = json['command'];
        final Object parameters = json['parameters'] ?? const <String, Object?>{};
        if (id is! String || parameters is! Map<String, Object?>) {
          return _failed('invalid_parameters', 'run_command needs "command" (a string) and "parameters" (an object)');
        }
        return _run(window, id, parameters);
    }
    // (also those above the level: the error tells what is missing)
    for (final WoCommand<Object> command in window.commands.commands) {
      if (_isOwn(command) && _toolName(command) == name) return _run(window, command.id, json);
    }
    return _failed('unknown_command', 'there is no tool "$name"');
  }

  Future<Map<String, Object?>> _create() async {
    try {
      final WoAgentWindow window = await _documents!.create();
      return _ok(<String, Object?>{'window': window.agentNumber, 'document': window.agentTitle});
    } on WoCommandException catch (e) {
      return _failed(e.error.code, e.message);
    }
  }

  List<Object?> _find(WoAgentWindow window, String text) {
    final List<String> words = text.toLowerCase().split(RegExp(r'\s+'));
    return <Object?>[
      for (final WoCommand<Object> command in window.commands.commandsFor(_grantOf(window).access))
        if (!_isOwn(command) &&
            words.every(_searchText(command).contains))
          command.toJson(),
    ];
  }

  // (with the parameters: "landscape" is a value of layout.orientation)
  static String _searchText(WoCommand<Object> command) => <String>[
        command.id,
        command.label,
        command.description,
        for (final WoParamSpec s in command.codec.specs) ...<String>[s.name, s.description, ...?s.values],
      ].join(' ').toLowerCase();

  Future<Map<String, Object?>> _run(WoAgentWindow window, String id, Map<String, Object?> json) async {
    final WoCommandResult result = await window.commands.call(id, json, grant: _grantOf(window));
    final WoCommandError? error = result.error;
    return error == null ? _ok(result.data) : _failed(error.code, _named(window.commands, result.message));
  }

  // A picture ("png", base64) is content of its own.
  Map<String, Object?> _ok(Map<String, Object?> data) {
    final Object? png = data['png'];
    return <String, Object?>{
      'content': <Object?>[
        if (png is String) <String, Object?>{'type': 'image', 'data': png, 'mimeType': 'image/png'},
        <String, Object?>{
          'type': 'text',
          'text': jsonEncode(<String, Object?>{...data}..remove(png is String ? 'png' : '')),
        },
      ],
    };
  }

  Map<String, Object?> _failed(String code, String message) => <String, Object?>{
        'content': <Object?>[
          <String, Object?>{'type': 'text', 'text': '$code: $message'},
        ],
        'isError': true,
      };
}

// The schema of parameters without a command.
class _WoSpecsCodec extends WoParamCodec<WoNoParams> {
  const _WoSpecsCodec(this.specs);

  @override
  final List<WoParamSpec> specs;

  @override
  WoNoParams decode(WoParamReader reader) => WoNoParams.instance;

  @override
  Map<String, Object?> encode(WoNoParams params) => const <String, Object?>{};
}
