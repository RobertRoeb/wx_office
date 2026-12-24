// Commands: every action of wxoffice is a named command.

part of '../wo_core.dart';

/// Thrown when a command cannot be found or its parameters are invalid.
class WoCommandException implements Exception {
  /// Creates the exception with [message].
  const WoCommandException(this.message, [this.error = WoCommandError.invalidParameters]);

  /// The kind of the error, for [WoCommandRegistry.call].
  final WoCommandError error;

  /// What went wrong, in English (for developers and AI clients).
  final String message;

  @override
  String toString() => 'WoCommandException: $message';
}

/// An action of wxoffice with typed parameters [P].
///
/// The ribbon, keyboard shortcuts, tests and (later) the MCP server and undo
/// all go through commands, so every action has one name and one
/// implementation. Commands are added to a [WoCommandRegistry] and executed
/// through it, never by calling [execute] directly.
///
/// The id is lower case, its parts separated by dots, e.g. `format.bold` or
/// `view.zoom`. The label and description are English and marked with
/// [woTrMark]; the UI translates them with [woTr] when it shows them.
///
/// ```dart
/// final WoCommand<({int percent})> zoom = WoCommand<({int percent})>(
///   id: 'view.zoom',
///   label: woTrMark('Zoom'),
///   codec: const WoZoomCodec(),
///   execute: (({int percent}) params) => view.setZoom(params.percent),
/// );
/// registry.execute(zoom, (percent: 150));
/// registry.executeById('view.zoom', <String, Object?>{'percent': 150});
/// ```
class WoCommand<P extends Object> {
  /// Creates a command.
  ///
  /// [isEnabled] and [isChecked] are asked whenever the UI updates (after
  /// [WoCommandRegistry.notifyStateChanged]); omit [isChecked] for commands
  /// that are not toggles.
  WoCommand({
    required this.id,
    required this.label,
    required this.codec,
    required void Function(P params) execute,
    this.description = '',
    this.shortcut,
    this.icon,
    this.use = WoCommandUse.automatic,
    this.access = WoAccess.edit,
    bool Function()? isEnabled,
    bool Function()? isChecked,
  })  : _execute = execute,
        _isEnabled = isEnabled,
        _isChecked = isChecked {
    if (!_idPattern.hasMatch(id)) {
      throw WoCommandException('invalid command id "$id"');
    }
    final WoShortcut? key = shortcut;
    if (key != null && !key.isValid) {
      throw WoCommandException('$id: invalid shortcut key "${key.key}"');
    }
  }

  static final RegExp _idPattern = RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$');

  /// The unique name, e.g. `format.bold`.
  final String id;

  /// The English label, marked with [woTrMark]; shown translated with [woTr].
  final String label;

  /// A longer English explanation for tooltips, marked with [woTrMark]; may
  /// be empty.
  final String description;

  /// Converts the parameters from and to JSON.
  final WoParamCodec<P> codec;

  /// The keyboard shortcut, or null.
  final WoShortcut? shortcut;

  /// The name of the icon in `art/` (file and symbol), or null.
  final String? icon;

  /// Whether programs can use the command.
  final WoCommandUse use;

  /// The level a program needs for the command.
  final WoAccess access;

  /// Whether the command changes nothing.
  bool get isReadOnly => access == WoAccess.read;

  final void Function(P params) _execute;
  final bool Function()? _isEnabled;
  final bool Function()? _isChecked;

  /// Whether the command can be executed now.
  bool get isEnabled => _isEnabled?.call() ?? true;

  /// Whether the command is a toggle.
  bool get isToggle => _isChecked != null;

  /// Whether the toggle is on; false for commands that are not toggles.
  bool get isChecked => _isChecked?.call() ?? false;

  /// Executes the command without checking [isEnabled]. Use
  /// [WoCommandRegistry.execute] instead.
  void execute(P params) => _execute(params);

  /// Executes the command with parameters decoded from [json] and returns
  /// the decoded parameters encoded again (for listeners).
  Map<String, Object?> _executeJson(Map<String, Object?> json) {
    final P params = codec.decode(WoParamReader(id, json));
    _execute(params);
    return codec.encode(params);
  }

  /// Executes the command for [WoCommandRegistry.call] and returns its data.
  FutureOr<Map<String, Object?>> _runJson(Map<String, Object?> json, WoGrant grant) {
    final WoParamReader reader = WoParamReader(id, json, grant: grant);
    codec.check(reader);
    _execute(codec.decode(reader));
    return const <String, Object?>{};
  }

  /// The command for a program: its id, what it does and the JSON schema of its
  /// parameters.
  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'description': description.isEmpty ? label : description,
        if (isReadOnly) 'readOnly': true,
        'parameters': codec.jsonSchema,
      };

  @override
  String toString() => 'WoCommand($id)';
}

/// A command without parameters, e.g. `format.bold`.
///
/// ```dart
/// final WoSimpleCommand bold = WoSimpleCommand(
///   id: 'format.bold',
///   label: woTrMark('Bold'),
///   shortcut: const WoShortcut('B', primary: true),
///   execute: () => editor.toggleBold(),
///   isChecked: () => editor.isBold,
/// );
/// registry.executeSimple(bold);
/// ```
class WoSimpleCommand extends WoCommand<WoNoParams> {
  /// Creates a command without parameters.
  WoSimpleCommand({
    required super.id,
    required super.label,
    required void Function() execute,
    super.description,
    super.shortcut,
    super.icon,
    super.use,
    super.isEnabled,
    super.isChecked,
  }) : super(codec: WoNoParams.codec, execute: (WoNoParams params) => execute());
}
