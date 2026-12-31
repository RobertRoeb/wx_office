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

/// An [WoAgentWindow] of the paint program.
abstract interface class WoAgentImageWindow implements WoAgentWindow {
  /// The image as it is now, as a PNG file.
  Uint8List get agentImage;
}

/// An [WoAgentWindow] of the drawing program.
abstract interface class WoAgentDrawingWindow implements WoAgentWindow {
  /// The drawing as it is now, as an SVG file.
  Uint8List get agentDrawing;
}

int _lastAgentNumber = 0;

/// A number for [WoAgentWindow.agentNumber], for the windows of all programs.
int woNextAgentNumber() => ++_lastAgentNumber;

/// What the user lets agents do, for the windows of programs that do not know
/// the link to the agents: it sets [woAgentGate].
abstract interface class WoAgentGate {
  /// The level in [window], null if agents may not work there.
  WoAccess? accessOf(WoAgentWindow window);

  /// Lets agents do what [access] says in [window]; null ends it. That is for
  /// the user to choose, never for an agent. Throws if agents cannot connect.
  Future<void> setAccessOf(WoAgentWindow window, WoAccess? access);

  /// To be called when [window] closes.
  void disallow(WoAgentWindow window);

  /// Calls [listener] when what is allowed has changed.
  void addListener(void Function() listener);

  /// Removes a listener added with [addListener].
  void removeListener(void Function() listener);
}

/// The link to the agents; null where they cannot connect (in a browser, on a
/// phone).
WoAgentGate? woAgentGate;

/// Lets agents make new documents, images and drawings, also while no window is open to them.
abstract interface class WoAgentDocuments {
  /// Whether the user allows it now.
  bool get mayCreate;

  /// The commands that the window of a new document will have. They are never
  /// run, only listed: an agent may know the tools before it makes a document.
  WoCommandRegistry get commands;

  /// Shows a new empty document in a window that is open to agents. Throws a
  /// [WoCommandException] if that is not possible now.
  Future<WoAgentWindow> create();

  /// The commands that the window of a new image will have, as [commands];
  /// null if there is no paint program.
  WoCommandRegistry? get imageCommands;

  /// Shows a new white image of [width] × [height] pixels, as [create].
  Future<WoAgentWindow> createImage(int width, int height);

  /// The commands that the window of a new drawing will have, as [commands];
  /// null if there is no drawing program.
  WoCommandRegistry? get drawingCommands;

  /// Shows a new empty drawing of [width] × [height] units, as [create].
  Future<WoAgentWindow> createDrawing(int width, int height);
}

/// Answers the requests `tools/list` and `tools/call` of an agent.
///
/// The commands `doc.…`, `image.…`, `drawing.…` and `file.…` that return data are tools of their own
/// (`doc.find` is `doc_find`: names of tools have no dots). All others are
/// reached with `find_command` and `run_command`, so that the list stays short;
/// these two are left out if the level allows no other command (reading only).
/// The list has the tools of all windows; `doc_` tools work in those with a
/// document, `image_` tools in those with an image ([WoAgentImageWindow]),
/// `drawing_` tools in those with a drawing ([WoAgentDrawingWindow]).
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

  // (who may create files may make images as well as documents)
  bool get _mayCreateImages => _documents?.imageCommands != null && _mayCreateOthers;
  bool get _mayCreateDrawings => _documents?.drawingCommands != null && _mayCreateOthers;
  bool get _mayCreateOthers => _mayCreate || _windows().isNotEmpty && _grant().access.includes(WoAccess.files);

  // What [window] shows, as `list_windows` calls it.
  static String _kindOf(WoAgentWindow window) => switch (window) {
        WoAgentImageWindow() => 'image',
        WoAgentDrawingWindow() => 'drawing',
        _ => 'document',
      };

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
    // the commands of new windows first: the list is the same before and after
    final List<WoCommandRegistry> registries = <WoCommandRegistry>[
      if (_mayCreate) _documents!.commands,
      if (_mayCreateImages) _documents!.imageCommands!,
      if (_mayCreateDrawings) _documents!.drawingCommands!,
      for (final WoAgentWindow window in windows) window.commands,
    ];
    // (a new document can be changed)
    WoAccess access = _mayCreate ? WoAccess.edit : WoAccess.read;
    for (final WoGrant grant in <WoGrant>[_grant(), ...windows.map(_grantOf)]) {
      if (grant.access.includes(access)) access = grant.access;
    }
    // those of all windows, each once
    final Map<String, (WoCommand<Object>, WoCommandRegistry)> own = <String, (WoCommand<Object>, WoCommandRegistry)>{};
    for (final WoCommandRegistry registry in registries) {
      for (final WoCommand<Object> command in registry.commandsFor(access).where(_isOwn)) {
        own.putIfAbsent(_toolName(command), () => (command, registry));
      }
    }
    if (_mayCreate) own.remove(_createTool);
    return <Map<String, Object?>>[
      _tool('list_windows', 'The windows of WxOffice that the user has allowed, with their documents, images and drawings', readOnly: true),
      if (_mayCreate) _tool(_createTool, _createDescription),
      if (_mayCreateImages) _tool(_createImageTool, _createImageDescription, schema: _schemaOf(_createImageSpecs)),
      if (_mayCreateDrawings)
        _tool(_createDrawingTool, _createDrawingDescription, schema: _schemaOf(_createDrawingSpecs)),
      for (final MapEntry<String, (WoCommand<Object>, WoCommandRegistry)>(key: String name, value: (WoCommand<Object> command, WoCommandRegistry registry))
          in own.entries)
        _tool(name, command.description.isEmpty ? command.label : command.description,
            schema: command.codec.jsonSchema, readOnly: command.isReadOnly, own: registry),
      // (the commands of a window that is not there yet are not known)
      if (windows.isEmpty ||
          windows.any((WoAgentWindow w) =>
              w.commands.commandsFor(access).any((WoCommand<Object> command) => !_isOwn(command)))) ...<Map<String, Object?>>[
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
          if (name != 'list_windows' && name != _createImageTool && name != _createDrawingTool && !(_mayCreate && name == _createTool))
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
  static String _named(WoCommandRegistry commands, String text) => text.replaceAllMapped(RegExp(r'\b(doc|image|drawing|file)\.[a-z_]+'), (Match m) {
        final WoCommand<Object>? command = commands.find(m[0]!);
        return command != null && _isOwn(command) ? _toolName(command) : m[0]!;
      });

  static String _toolName(WoCommand<Object> command) => command.id.replaceAll('.', '_');

  static bool _isOwn(WoCommand<Object> command) =>
      command is WoDataCommand && const <String>{'doc', 'image', 'drawing', 'file'}.contains(command.id.split('.').first);

  static const String _createTool = 'file_create';
  static const String _createDescription =
      'Makes a new empty document in a window of its own, which the other tools can read and change; '
      'the result has the number of the "window". The user decides whether it is saved';

  static const String _createImageTool = 'image_create';
  static const String _createImageDescription =
      'Makes a new white image in a window of the paint program, which the image_ tools can read and draw on; '
      'the result has the number of the "window". doc_insert_picture puts the image into a document. The user decides '
      'whether it is saved';
  static const List<WoParamSpec> _createImageSpecs = <WoParamSpec>[
    WoParamSpec('width', WoParamType.integer, required: false, minimum: 1, maximum: 8000, description: 'In pixels; 1024 if left out'),
    WoParamSpec('height', WoParamType.integer, required: false, minimum: 1, maximum: 8000, description: 'In pixels; 768 if left out'),
  ];

  static const String _createDrawingTool = 'drawing_create';
  static const String _createDrawingDescription =
      'Makes a new empty drawing (SVG) in a window of the drawing program, which the drawing_ tools can read and '
      'change; the result has the number of the "window". For diagrams, charts, icons and logos: shapes and texts stay '
      'elements that the user can change. doc_insert_picture puts the drawing into a document. The user decides whether '
      'it is saved';
  static const List<WoParamSpec> _createDrawingSpecs = <WoParamSpec>[
    WoParamSpec('width', WoParamType.integer, required: false, minimum: 1, maximum: 20000, description: 'In units, pixels at 100 %; 800 if left out'),
    WoParamSpec('height', WoParamType.integer, required: false, minimum: 1, maximum: 20000, description: 'In units; 600 if left out'),
  ];

  // ---- Calls ----

  Future<Map<String, Object?>> _call(String name, Map<String, Object?> arguments) async {
    final List<WoAgentWindow> windows = _windows();
    if (windows.isEmpty && !_mayCreate) {
      return _failed('not_allowed', 'the user lets agents work in no window of WxOffice');
    }
    if (_mayCreate && name == _createTool) return _created(() => _documents!.create());
    if (_mayCreateImages && name == _createImageTool) {
      return _created(() {
        final WoParamReader p = WoParamReader(_createImageTool, arguments);
        const _WoSpecsCodec(_createImageSpecs).check(p);
        return _documents!.createImage(p.optionalInteger('width') ?? 1024, p.optionalInteger('height') ?? 768);
      });
    }
    if (_mayCreateDrawings && name == _createDrawingTool) {
      return _created(() {
        final WoParamReader p = WoParamReader(_createDrawingTool, arguments);
        const _WoSpecsCodec(_createDrawingSpecs).check(p);
        return _documents!.createDrawing(p.optionalInteger('width') ?? 800, p.optionalInteger('height') ?? 600);
      });
    }
    if (name == 'list_windows') {
      return _ok(<String, Object?>{
        'access': _grant().access.name,
        'windows': <Object?>[
          for (final WoAgentWindow w in windows)
            <String, Object?>{
              'window': w.agentNumber,
              _kindOf(w): w.agentTitle,
              if (_grantOf(w).access != _grant().access) 'access': _grantOf(w).access.name,
            },
        ],
      });
    }
    if (windows.isEmpty) {
      return _failed('not_found', 'no document is open to agents: $_createTool makes a new one'
          '${_mayCreateImages ? ' ($_createImageTool an image)' : ''}'
          '${_mayCreateDrawings ? ' ($_createDrawingTool a drawing)' : ''}, or the user opens one '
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
    final String kind = _kindOf(window);
    final String? wanted =
        const <String, String>{'doc': 'document', 'image': 'image', 'drawing': 'drawing'}[name.split('_').first];
    if (wanted != null && wanted != kind) {
      return _failed('unknown_command', 'there is no tool "$name" for window ${window.agentNumber}, which shows '
          '${kind == 'image' ? 'an' : 'a'} $kind: see list_windows');
    }
    return _failed('unknown_command', 'there is no tool "$name"');
  }

  Future<Map<String, Object?>> _created(Future<WoAgentWindow> Function() create) async {
    try {
      final WoAgentWindow window = await create();
      return _ok(<String, Object?>{
        'window': window.agentNumber,
        _kindOf(window): window.agentTitle,
      });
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
