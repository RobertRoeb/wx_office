import 'package:test/test.dart';
import 'package:wo_core/wo_core.dart';

void main() {
  late WoCommandRegistry registry;
  late List<String> executed;

  setUp(() {
    executed = <String>[];
    registry = WoCommandRegistry()
      ..add(WoDataCommand(
          id: 'doc.repeat',
          label: 'Repeat',
          description: 'Repeats a text',
          access: WoAccess.read,
          specs: const <WoParamSpec>[
            WoParamSpec('text', WoParamType.string, values: <String>['a', 'b']),
            WoParamSpec('times', WoParamType.integer, required: false, minimum: 1, maximum: 9),
            WoParamSpec('cells', WoParamType.rows, required: false),
          ],
          run: (WoParamReader p) async => <String, Object?>{'text': p.string('text') * (p.optionalInteger('times') ?? 2)}))
      ..add(WoDataCommand(
          id: 'doc.missing',
          label: 'Missing',
          specs: const <WoParamSpec>[],
          run: (WoParamReader p) => throw const WoCommandException('no paragraph', WoCommandError.notFound)))
      ..add(WoDataCommand(
          id: 'doc.broken',
          label: 'Broken',
          specs: const <WoParamSpec>[],
          run: (WoParamReader p) async => throw StateError('bug')))
      ..add(WoSimpleCommand(id: 'edit.nothing', label: 'Nothing', execute: () => executed.add('nothing')))
      ..add(WoSimpleCommand(id: 'edit.never', label: 'Never', execute: () {}, isEnabled: () => false))
      ..add(WoSimpleCommand(id: 'file.ask', label: 'Ask', execute: () => executed.add('ask'), use: WoCommandUse.user))
      ..add(WoSimpleCommand(id: 'file.todo', label: 'Todo', execute: () {}, use: WoCommandUse.notImplemented));
  });

  Future<Object?> call(String id, [Map<String, Object?> json = const <String, Object?>{}]) async =>
      (await registry.call(id, json, grant: WoGrant.edit)).toJson();
  Future<WoCommandError?> error(String id, [Map<String, Object?> json = const <String, Object?>{}]) async =>
      (await registry.call(id, json, grant: WoGrant.edit)).error;

  test('data comes back, also of a command that waits', () async {
    expect(await call('doc.repeat', <String, Object?>{'text': 'a'}), <String, Object?>{'text': 'aa'});
    expect(await call('edit.nothing'), isEmpty);
    expect(executed, <String>['nothing']);
  });

  test('every error has a code', () async {
    expect(await error('doc.unknown'), WoCommandError.unknownCommand);
    expect(await error('doc.missing'), WoCommandError.notFound);
    expect(await error('doc.broken'), WoCommandError.failed);
    expect(await error('edit.never'), WoCommandError.notEnabled);
    expect(await error('file.ask'), WoCommandError.needsUser);
    expect(await error('file.todo'), WoCommandError.notImplemented);
    expect(executed, isEmpty);
    expect(await call('doc.missing'), <String, Object?>{
      'error': <String, Object?>{'code': 'not_found', 'message': 'no paragraph'},
    });
  });

  test('parameters are checked before', () async {
    for (final Map<String, Object?> json in <Map<String, Object?>>[
      <String, Object?>{},
      <String, Object?>{'text': 1},
      <String, Object?>{'text': 'c'},
      <String, Object?>{'text': 'a', 'time': 1},
      <String, Object?>{'text': 'a', 'times': 0},
      <String, Object?>{'text': 'a', 'times': 10},
      <String, Object?>{'text': 'a', 'cells': <Object?>['a']},
    ]) {
      expect(await error('doc.repeat', json), WoCommandError.invalidParameters, reason: '$json');
    }
    expect(await error('edit.nothing', <String, Object?>{'x': 1}), WoCommandError.invalidParameters);
  });

  test('listeners hear of commands that were executed', () async {
    final List<String> heard = <String>[];
    registry.addExecuteListener((WoCommand<Object> c, Map<String, Object?> p) => heard.add('${c.id} $p'));
    await call('doc.repeat', <String, Object?>{'text': 'a'});
    await call('doc.missing');
    expect(heard, <String>['doc.repeat {text: a}']);
  });

  test('the description of a command', () {
    expect(registry.commandsFor(WoAccess.edit).map((WoCommand<Object> c) => c.id), isNot(contains('file.ask')));
    final Map<String, Object?> json = registry.find('doc.repeat')!.toJson();
    expect(json['readOnly'], isTrue);
    final Map<String, Object?> schema = json['parameters']! as Map<String, Object?>;
    expect(schema['required'], <String>['text']);
    expect((schema['properties']! as Map<String, Object?>)['times'],
        <String, Object?>{'type': 'integer', 'minimum': 1, 'maximum': 9});
  });

  test('a program does what the user has allowed', () async {
    registry.add(WoDataCommand(
        id: 'file.write',
        label: 'Write',
        access: WoAccess.files,
        specs: const <WoParamSpec>[],
        run: (WoParamReader p) => <String, Object?>{'folders': p.grant!.folders.length}));
    const Map<String, Object?> none = <String, Object?>{};
    Future<WoCommandError?> as(WoGrant grant, String id, [Map<String, Object?> json = none]) async =>
        (await registry.call(id, json, grant: grant)).error;
    expect(await as(WoGrant.read, 'doc.repeat', <String, Object?>{'text': 'a'}), isNull);
    expect(await as(WoGrant.read, 'edit.nothing'), WoCommandError.notAllowed);
    expect(await as(WoGrant.edit, 'edit.nothing'), isNull);
    expect(await as(WoGrant.edit, 'file.write'), WoCommandError.notAllowed);
    expect(await as(const WoGrant(WoAccess.files), 'file.write'), isNull);
    expect(executed, <String>['nothing']);
    List<String> ids(WoAccess access) => <String>[for (final WoCommand<Object> c in registry.commandsFor(access)) c.id];
    expect(ids(WoAccess.read), <String>['doc.repeat']);
    expect(ids(WoAccess.edit), isNot(contains('file.write')));
    expect(ids(WoAccess.files), containsAll(<String>['doc.repeat', 'edit.nothing', 'file.write']));
  });
}
