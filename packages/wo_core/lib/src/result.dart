// What a command call returns: data or an error with a code.

part of '../wo_core.dart';

/// Why a command could not do what it was asked for.
enum WoCommandError {
  /// There is no command with this id.
  unknownCommand('unknown_command'),

  /// A parameter is missing, unknown, or has a wrong type or value.
  invalidParameters('invalid_parameters'),

  /// The command cannot be used now (e.g. Undo with nothing to undo).
  notEnabled('not_enabled'),

  /// The command asks the user something in a dialog; there is another one
  /// with parameters, or it is only for the user.
  needsUser('needs_user'),

  /// The command has no function yet.
  notImplemented('not_implemented'),

  /// The user has not allowed the program to do this ([WoGrant]).
  notAllowed('not_allowed'),

  /// What the parameters name (a paragraph, a comment, a file) is not there.
  notFound('not_found'),

  /// The document has changed since the caller read it.
  conflict('conflict'),

  /// The command was refused or failed; nothing has changed.
  failed('failed');

  const WoCommandError(this.code);

  /// The name in JSON.
  final String code;
}

/// The result of [WoCommandRegistry.call]: [data] of a command that was
/// executed, or an [error] with a [message].
class WoCommandResult {
  /// The result of a command that was executed.
  const WoCommandResult.ok([this.data = const <String, Object?>{}])
      : error = null,
        message = '';

  /// The result of a command that was not executed, or failed.
  const WoCommandResult.failed(WoCommandError this.error, this.message) : data = const <String, Object?>{};

  /// What the command returns, as JSON; empty for most commands.
  final Map<String, Object?> data;

  /// What went wrong, null for a command that was executed.
  final WoCommandError? error;

  /// What went wrong, in English (for developers and AI clients).
  final String message;

  /// Whether the command was executed.
  bool get isOk => error == null;

  /// The result as JSON: the data, or `{"error": {"code": …, "message": …}}`.
  Map<String, Object?> toJson() {
    final WoCommandError? error = this.error;
    if (error == null) return data;
    return <String, Object?>{
      'error': <String, Object?>{'code': error.code, 'message': message},
    };
  }

  @override
  String toString() => isOk ? 'WoCommandResult($data)' : 'WoCommandResult(${error!.code}: $message)';
}

/// How a command can be used by a program (see [WoCommandRegistry.call]).
enum WoCommandUse {
  /// It does its work by itself.
  automatic,

  /// It asks the user in a dialog, or is only of use for the user.
  user,

  /// It has no function yet.
  notImplemented,
}

/// A command that returns data, mostly for programs: the MCP server, scripts
/// and tests, through [WoCommandRegistry.call].
///
/// The parameters are described by their [WoParamSpec]s alone and read with
/// the [WoParamReader] they come in; what the specs do not allow is refused
/// before [run]. It throws a [WoCommandException] with a
/// [WoCommandException.error] when it cannot do what it is asked for.
///
/// ```dart
/// registry.add(WoDataCommand(
///   id: 'doc.count',
///   label: 'Count',
///   specs: const <WoParamSpec>[WoParamSpec('text', WoParamType.string)],
///   access: WoAccess.read,
///   run: (WoParamReader p) => <String, Object?>{'count': count(p.string('text'))},
/// ));
/// final WoCommandResult result = await registry.call('doc.count', <String, Object?>{'text': 'a'}, grant: WoGrant.read);
/// ```
class WoDataCommand extends WoCommand<WoParamReader> {
  /// Creates the command.
  WoDataCommand({
    required super.id,
    required super.label,
    required List<WoParamSpec> specs,
    required FutureOr<Map<String, Object?>> Function(WoParamReader params) run,
    super.description,
    super.isEnabled,
    super.access,
  })  : _run = run,
        super(codec: _WoReaderCodec(specs), execute: (WoParamReader params) => run(params));

  final FutureOr<Map<String, Object?>> Function(WoParamReader params) _run;

  @override
  FutureOr<Map<String, Object?>> _runJson(Map<String, Object?> json, WoGrant grant) =>
      _run(codec.decode(WoParamReader(id, json, grant: grant)));
}

class _WoReaderCodec extends WoParamCodec<WoParamReader> {
  const _WoReaderCodec(this.specs);

  @override
  final List<WoParamSpec> specs;

  @override
  WoParamReader decode(WoParamReader reader) {
    check(reader);
    return reader;
  }

  @override
  Map<String, Object?> encode(WoParamReader params) => params.json;
}
