// The chat of the user with an agent inside of wxoffice.

part of '../wo_automation.dart';

/// An agent for the chat pane: something that gets what the user asks for and
/// works in the document with the tools of MCP.
///
/// [WoDemoAgent] is the only one so far. One with a language model would send
/// [WoAgentChat.tools] and the request to the model, and do its tool calls with
/// [WoAgentChat.call]; the pane stays the same.
abstract interface class WoAgent {
  /// What the user sees as its name.
  String get name;

  /// The first words in the chat.
  String get greeting;

  /// Requests that are offered as buttons; a click sends the text.
  List<String> get suggestions;

  /// Does what [request] asks for. It ends with an exception when the user
  /// stops it: every [WoAgentChat.call] throws [WoAgentStopped] then.
  Future<void> run(String request, WoAgentChat chat);
}

/// Thrown in [WoAgent.run] when the user has stopped the agent.
class WoAgentStopped implements Exception {
  /// Creates the exception.
  const WoAgentStopped();
}

/// Who or what a [WoAgentMessage] comes from.
enum WoAgentMessageKind {
  /// A request of the user.
  user,

  /// Words of the agent.
  agent,

  /// A tool that the agent has called, with its [WoAgentMessage.result].
  tool,

  /// What has gone wrong.
  error,
}

/// An entry of a [WoAgentChat].
class WoAgentMessage {
  WoAgentMessage._(this.kind, this.text, {this.isChange = false});

  /// Who it is from.
  final WoAgentMessageKind kind;

  /// The words, or the name of the tool with its arguments.
  final String text;

  /// Whether this is a tool that may change something.
  final bool isChange;

  /// What a tool has returned, shortened; null while it runs.
  String? get result => _result;
  String? _result;

  /// Whether the tool has refused or failed.
  bool get isFailed => _failed;
  bool _failed = false;
}

/// What the user and an agent have said, and the calls of the agent, which go
/// the same way as those of a program outside: as messages of MCP to
/// [WoMcpTools].
///
/// ```dart
/// final WoAgentChat chat = WoAgentChat(WoMcpTools(windows: () => <WoAgentWindow>[window], grant: () => WoGrant.edit),
///     onChanged: pane.showMessages);
/// await chat.send(WoDemoAgent(), 'Insert a table');
/// ```
class WoAgentChat {
  /// Creates an empty chat. [onChanged] is called after every change. The agent
  /// waits [pause] before each call, so that the user can follow.
  WoAgentChat(this._tools, {void Function()? onChanged, this.pause = Duration.zero}) : _onChanged = onChanged;

  final WoMcpTools _tools;
  void Function()? _onChanged;

  /// How long the agent waits before each call.
  final Duration pause;

  final List<WoAgentMessage> _messages = <WoAgentMessage>[];
  int _lastId = 0;
  bool _running = false;
  bool _stopped = false;

  /// The messages, the oldest one first.
  List<WoAgentMessage> get messages => List<WoAgentMessage>.unmodifiable(_messages);

  /// Whether the agent works.
  bool get isRunning => _running;

  /// The tools with their descriptions, as `tools/list` returns them.
  List<Map<String, Object?>> get tools => _tools.tools;

  /// Sends [request] to [agent] and waits until it is done; does nothing while
  /// it still works. Never throws.
  Future<void> send(WoAgent agent, String request) async {
    if (_running) return;
    _running = true;
    _stopped = false;
    _add(WoAgentMessageKind.user, request);
    try {
      await agent.run(request, this);
    } on WoAgentStopped {
      _add(WoAgentMessageKind.agent, woTr('Stopped.'));
    } on WoCommandException catch (e) {
      _add(WoAgentMessageKind.error, e.message);
    } on Object catch (e) {
      _add(WoAgentMessageKind.error, '$e');
    } finally {
      _running = false;
      _onChanged?.call();
    }
  }

  /// Stops the agent before its next call; what it has done stays.
  void stop() => _stopped = true;

  /// Stops the agent; nothing is told any more, for when the pane goes.
  void close() {
    stop();
    _onChanged = null;
  }

  // ---- For the agent ----

  /// Shows [text] as words of the agent.
  void say(String text) => _add(WoAgentMessageKind.agent, text);

  /// Calls the tool [name] and returns the result of `tools/call`: `content`,
  /// and `isError` if it was refused or has failed.
  Future<Map<String, Object?>> call(String name, [Map<String, Object?> arguments = const <String, Object?>{}]) async {
    void check() {
      if (_stopped) throw const WoAgentStopped();
    }

    check();
    final WoAgentMessage message =
        _add(WoAgentMessageKind.tool, arguments.isEmpty ? name : '$name ${jsonEncode(arguments)}', isChange: _changes(name));
    if (pause > Duration.zero) await Future<void>.delayed(pause);
    if (_stopped) {
      message._result = '-';
      throw const WoAgentStopped();
    }
    final Map<String, Object?>? answer = await _tools.handle(<String, Object?>{
      'jsonrpc': '2.0',
      'id': ++_lastId,
      'method': 'tools/call',
      'params': <String, Object?>{'name': name, 'arguments': arguments},
    });
    final Object? result = answer?['result'];
    if (result is! Map<String, Object?>) throw WoCommandException('$name: no answer', WoCommandError.failed);
    message
      .._failed = result['isError'] == true
      .._result = _shortened(result);
    _onChanged?.call();
    return result;
  }

  bool _changes(String name) => tools.any((Map<String, Object?> tool) {
        final Object? hints = tool['annotations'];
        return tool['name'] == name && hints is Map<String, Object?> && hints['readOnlyHint'] != true;
      });

  static const int _resultLength = 160;

  static String _shortened(Map<String, Object?> result) {
    final Object? content = result['content'];
    if (content is! List<Object?>) return '';
    final String text = <String>[
      for (final Object? part in content)
        if (part is Map<String, Object?>)
          part['type'] == 'image' ? woTr('(a picture)') : '${part['text'] ?? ''}',
    ].join(' ');
    // (runes: no half characters)
    return text.runes.length <= _resultLength ? text : '${String.fromCharCodes(text.runes.take(_resultLength))} …';
  }

  WoAgentMessage _add(WoAgentMessageKind kind, String text, {bool isChange = false}) {
    final WoAgentMessage message = WoAgentMessage._(kind, text, isChange: isChange);
    _messages.add(message);
    _onChanged?.call();
    return message;
  }
}
