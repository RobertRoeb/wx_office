// The registry of all commands of a window.

part of '../wo_core.dart';

/// Called after a command was executed, with its parameters as JSON.
typedef WoCommandListener = void Function(WoCommand<Object> command, Map<String, Object?> params);

/// Holds the commands of one window and executes them.
///
/// Each main window (one document) has its own registry, because the
/// commands act on its document. The UI asks the registry for a command's
/// state and is told by [addStateListener] when it may have changed.
///
/// ```dart
/// final WoCommandRegistry registry = WoCommandRegistry();
/// registry.add(bold);
/// registry.addStateListener(ribbon.updateStates);
/// registry.executeById('format.bold');
/// ```
class WoCommandRegistry {
  final Map<String, WoCommand<Object>> _commands = <String, WoCommand<Object>>{};
  final Map<WoShortcut, WoCommand<Object>> _shortcuts = <WoShortcut, WoCommand<Object>>{};
  final List<void Function()> _stateListeners = <void Function()>[];
  final List<WoCommandListener> _executeListeners = <WoCommandListener>[];

  // ---- Commands ----

  /// Adds [command]; throws a [WoCommandException] if its id or shortcut is
  /// already used.
  void add(WoCommand<Object> command) {
    if (_commands.containsKey(command.id)) {
      throw WoCommandException('duplicate command id "${command.id}"');
    }
    final WoShortcut? shortcut = command.shortcut;
    if (shortcut != null) {
      final WoCommand<Object>? other = _shortcuts[shortcut];
      if (other != null) {
        throw WoCommandException('${command.id}: shortcut $shortcut already used by ${other.id}');
      }
      _shortcuts[shortcut] = command;
    }
    _commands[command.id] = command;
  }

  /// Adds all [commands].
  void addAll(Iterable<WoCommand<Object>> commands) {
    for (final WoCommand<Object> command in commands) {
      add(command);
    }
  }

  /// The command [id], or null.
  WoCommand<Object>? find(String id) => _commands[id];

  /// The command with [shortcut], or null.
  WoCommand<Object>? findByShortcut(WoShortcut shortcut) => _shortcuts[shortcut];

  /// All commands, in the order they were added.
  Iterable<WoCommand<Object>> get commands => _commands.values;

  // ---- Executing ----

  /// Executes [command] with [params] if it is enabled; returns whether it
  /// was executed.
  bool execute<P extends Object>(WoCommand<P> command, P params) {
    if (!command.isEnabled) {
      return false;
    }
    command.execute(params);
    _executed(command, command.codec.encode(params));
    return true;
  }

  /// Executes [command], which has no parameters, if it is enabled.
  bool executeSimple(WoCommand<WoNoParams> command) => execute(command, WoNoParams.instance);

  /// Executes the command [id] with parameters from [json] (from the MCP
  /// server, scripts or tests) if it is enabled; returns whether it was
  /// executed.
  ///
  /// Throws a [WoCommandException] if there is no such command or the
  /// parameters are invalid.
  bool executeById(String id, [Map<String, Object?> json = const <String, Object?>{}]) {
    final WoCommand<Object>? command = _commands[id];
    if (command == null) {
      throw WoCommandException('unknown command "$id"', WoCommandError.unknownCommand);
    }
    if (!command.isEnabled) {
      return false;
    }
    _executed(command, command._executeJson(json));
    return true;
  }

  /// Executes the command [id] for a program, with parameters from [json], and
  /// returns its data or what went wrong; never throws.
  ///
  /// Other than [executeById] it refuses parameters the command does not know,
  /// and commands that ask the user or have no function yet
  /// ([WoCommand.use]), and those that [grant] does not allow.
  Future<WoCommandResult> call(String id, Map<String, Object?> json, {required WoGrant grant}) async {
    final WoCommand<Object>? command = _commands[id];
    if (command == null) return WoCommandResult.failed(WoCommandError.unknownCommand, 'there is no command "$id"');
    if (!grant.access.includes(command.access)) {
      return WoCommandResult.failed(WoCommandError.notAllowed,
          '$id needs the access "${command.access.name}", the user has allowed "${grant.access.name}"');
    }
    switch (command.use) {
      case WoCommandUse.automatic:
        break;
      case WoCommandUse.user:
        return WoCommandResult.failed(WoCommandError.needsUser, '$id asks the user in a dialog');
      case WoCommandUse.notImplemented:
        return WoCommandResult.failed(WoCommandError.notImplemented, '$id has no function yet');
    }
    if (!command.isEnabled) return WoCommandResult.failed(WoCommandError.notEnabled, '$id cannot be used now');
    try {
      final FutureOr<Map<String, Object?>> running;
      _calling = true;
      try {
        running = command._runJson(json, grant);
      } finally {
        _calling = false;
      }
      final Map<String, Object?> data = await running;
      _executed(command, json);
      return WoCommandResult.ok(data);
    } on WoCommandException catch (e) {
      return WoCommandResult.failed(e.error, e.message);
    } on Object catch (e) {
      return WoCommandResult.failed(WoCommandError.failed, '$id: $e');
    }
  }

  bool _calling = false;

  /// Whether a command runs now that was called with [call] (until its first
  /// `await`): what the user would be told in the window, it throws as a
  /// [WoCommandException].
  bool get isCalling => _calling;

  /// The commands that a program with [access] can use, for the MCP server.
  Iterable<WoCommand<Object>> commandsFor(WoAccess access) => _commands.values
      .where((WoCommand<Object> c) => c.use == WoCommandUse.automatic && access.includes(c.access));

  void _executed(WoCommand<Object> command, Map<String, Object?> params) {
    for (final WoCommandListener listener in List<WoCommandListener>.of(_executeListeners)) {
      listener(command, params);
    }
    notifyStateChanged();
  }

  // ---- Listeners ----

  /// Calls [listener] whenever the enabled or checked state of commands may
  /// have changed.
  void addStateListener(void Function() listener) => _stateListeners.add(listener);

  /// Removes a listener added with [addStateListener].
  void removeStateListener(void Function() listener) => _stateListeners.remove(listener);

  /// Tells the state listeners that the state of commands may have changed,
  /// e.g. after the selection moved. Called automatically after a command
  /// was executed.
  void notifyStateChanged() {
    for (final void Function() listener in List<void Function()>.of(_stateListeners)) {
      listener();
    }
  }

  /// Calls [listener] after every executed command (for macro recording,
  /// logging and tests).
  void addExecuteListener(WoCommandListener listener) => _executeListeners.add(listener);

  /// Removes a listener added with [addExecuteListener].
  void removeExecuteListener(WoCommandListener listener) => _executeListeners.remove(listener);
}
