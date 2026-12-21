import 'package:test/test.dart';
import 'package:wo_core/wo_core.dart';

typedef ZoomParams = ({int percent, bool fitWidth});

class ZoomCodec extends WoParamCodec<ZoomParams> {
  const ZoomCodec();

  @override
  List<WoParamSpec> get specs => const <WoParamSpec>[
        WoParamSpec('percent', WoParamType.integer, description: 'Zoom factor in percent'),
        WoParamSpec('fitWidth', WoParamType.boolean, required: false),
      ];

  @override
  ZoomParams decode(WoParamReader reader) =>
      (percent: reader.integer('percent'), fitWidth: reader.optionalBoolean('fitWidth') ?? false);

  @override
  Map<String, Object?> encode(ZoomParams params) =>
      <String, Object?>{'percent': params.percent, 'fitWidth': params.fitWidth};
}

void main() {
  late WoCommandRegistry registry;
  late int zoom;
  late bool bold;
  late bool editable;
  late WoCommand<ZoomParams> zoomCommand;
  late WoSimpleCommand boldCommand;

  setUp(() {
    registry = WoCommandRegistry();
    zoom = 100;
    bold = false;
    editable = true;
    zoomCommand = WoCommand<ZoomParams>(
      id: 'view.zoom',
      label: woTrMark('Zoom'),
      codec: const ZoomCodec(),
      execute: (ZoomParams params) => zoom = params.percent,
    );
    boldCommand = WoSimpleCommand(
      id: 'format.bold',
      label: woTrMark('Bold'),
      shortcut: const WoShortcut('B', primary: true),
      execute: () => bold = !bold,
      isEnabled: () => editable,
      isChecked: () => bold,
    );
    registry.addAll(<WoCommand<Object>>[zoomCommand, boldCommand]);
  });

  test('execute with typed parameters', () {
    expect(registry.execute(zoomCommand, (percent: 150, fitWidth: false)), isTrue);
    expect(zoom, 150);
  });

  test('execute by id with JSON parameters', () {
    expect(registry.executeById('view.zoom', <String, Object?>{'percent': 75}), isTrue);
    expect(zoom, 75);
    // JSON numbers with an integral value are accepted as integers.
    registry.executeById('view.zoom', <String, Object?>{'percent': 200.0});
    expect(zoom, 200);
  });

  test('invalid calls throw', () {
    expect(() => registry.executeById('view.nothing'), throwsA(isA<WoCommandException>()));
    expect(() => registry.executeById('view.zoom'), throwsA(isA<WoCommandException>()));
    expect(() => registry.executeById('view.zoom', <String, Object?>{'percent': 'big'}),
        throwsA(isA<WoCommandException>()));
    expect(() => registry.executeById('view.zoom', <String, Object?>{'percent': 1.5}),
        throwsA(isA<WoCommandException>()));
    expect(zoom, 100);
  });

  test('toggles and enabled state', () {
    expect(boldCommand.isToggle, isTrue);
    expect(zoomCommand.isToggle, isFalse);
    expect(registry.executeSimple(boldCommand), isTrue);
    expect(boldCommand.isChecked, isTrue);
    editable = false;
    expect(boldCommand.isEnabled, isFalse);
    expect(registry.executeSimple(boldCommand), isFalse);
    expect(registry.executeById('format.bold'), isFalse);
    expect(bold, isTrue);
  });

  test('lookup by id and shortcut', () {
    expect(registry.find('format.bold'), same(boldCommand));
    expect(registry.findByShortcut(const WoShortcut('B', primary: true)), same(boldCommand));
    expect(registry.findByShortcut(const WoShortcut('I', primary: true)), isNull);
    expect(registry.commands.map((WoCommand<Object> c) => c.id), <String>['view.zoom', 'format.bold']);
  });

  test('duplicates and invalid definitions are rejected', () {
    expect(() => registry.add(WoSimpleCommand(id: 'format.bold', label: 'x', execute: () {})),
        throwsA(isA<WoCommandException>()));
    expect(
        () => registry.add(WoSimpleCommand(
            id: 'format.bolder', label: 'x', shortcut: const WoShortcut('B', primary: true), execute: () {})),
        throwsA(isA<WoCommandException>()));
    expect(() => WoSimpleCommand(id: 'Bold', label: 'x', execute: () {}), throwsA(isA<WoCommandException>()));
    expect(() => WoSimpleCommand(id: 'bold', label: 'x', execute: () {}), throwsA(isA<WoCommandException>()));
    expect(() => WoSimpleCommand(id: 'a.b', label: 'x', shortcut: const WoShortcut('x'), execute: () {}),
        throwsA(isA<WoCommandException>()));
  });

  test('listeners', () {
    final List<String> executed = <String>[];
    int stateChanges = 0;
    void onState() => stateChanges++;
    registry.addExecuteListener(
        (WoCommand<Object> command, Map<String, Object?> params) => executed.add('${command.id} $params'));
    registry.addStateListener(onState);
    registry.execute(zoomCommand, (percent: 120, fitWidth: true));
    registry.executeById('format.bold');
    expect(executed, <String>['view.zoom {percent: 120, fitWidth: true}', 'format.bold {}']);
    expect(stateChanges, 2);
    registry.removeStateListener(onState);
    registry.notifyStateChanged();
    expect(stateChanges, 2);
  });

  test('parameter specs describe the command', () {
    final WoCommand<Object> command = registry.find('view.zoom')!;
    expect(command.codec.specs.map((WoParamSpec s) => s.name), <String>['percent', 'fitWidth']);
    expect(command.codec.specs.last.required, isFalse);
  });
}
