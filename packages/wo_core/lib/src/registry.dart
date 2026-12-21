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
      throw WoCommandException('unknown command "$id"');
    }
    if (!command.isEnabled) {
      return false;
    }
    _executed(command, command._executeJson(json));
    return true;
  }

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
