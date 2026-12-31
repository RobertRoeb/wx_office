// The commands for drawings.
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_automation/drawing.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';

typedef Json = Map<String, Object?>;

class _Host implements WoDrawingHost {
  @override
  final WoDrawingHistory history = WoDrawingHistory(WoDrawing(200, 100));

  @override
  Json get drawingInfo => <String, Object?>{'name': 'Plan', 'location': '/secret'};

  @override
  List<WoDrawingElement> selection = <WoDrawingElement>[];

  double? zoom;

  @override
  Future<Uint8List> renderDrawing(double zoom) async {
    this.zoom = zoom;
    return Uint8List(3);
  }
}

void main() {
  late _Host host;
  late WoCommandRegistry registry;

  setUp(() {
    host = _Host();
    registry = WoCommandRegistry()..addAll(woDrawingCommands(host));
  });

  Future<Json> ok(String id, [Json json = const <String, Object?>{}, WoGrant grant = WoGrant.edit]) async {
    final WoCommandResult result = await registry.call(id, json, grant: grant);
    expect(result.error, isNull, reason: result.message);
    return result.data;
  }

  Future<WoCommandError?> fails(String id, Json json, {WoGrant grant = WoGrant.edit}) async {
    final String before = host.history.drawing.write();
    final WoCommandResult result = await registry.call(id, json, grant: grant);
    expect(host.history.drawing.write(), before);
    return result.error;
  }

  List<Json> list(Json data) => (data['elements']! as List<Object?>).cast<Json>();

  test('insert, read, change', () async {
    final List<Json> added = list(await ok('drawing.insert', <String, Object?>{
      'svg': '<defs><linearGradient id="a"><stop stop-color="#ff0000"/><stop offset="1"/></linearGradient></defs>'
          '<rect x="10" y="20" width="30" height="40" fill="url(#a)"/><text x="5" y="9">Hi</text>'
          '<g><circle cx="80" cy="50" r="10"/></g>',
    }));
    expect(added.map((Json e) => e['element']), <int>[1, 2, 3, 4]);
    expect(added[1], <String, Object?>{'element': 2, 'x': 10, 'y': 20, 'width': 30, 'height': 40});
    final Json info = await ok('drawing.info', const <String, Object?>{}, WoGrant.read);
    expect(info, <String, Object?>{
      'name': 'Plan', 'width': 200, 'height': 100, 'elements': 3, 'selected': <Object?>[], 'modified': true, //
    });

    final List<Json> read = list(await ok('drawing.read'));
    expect(read.map((Json e) => e['kind']), <String>['defs', 'rect', 'text', 'g']);
    expect(read[2]['text'], 'Hi');
    final int circle = list(read[3]).single['element']! as int;

    await ok('drawing.set', <String, Object?>{
      'elements': '2, $circle',
      'attributes': <Object?>[
        <String, Object?>{'name': 'fill', 'value': '#00ff00'},
        <String, Object?>{'name': 'r', 'value': '5'},
      ],
    });
    final WoDrawing d = host.history.drawing;
    WoDrawingElement at(int i) => d.root.elements.elementAt(i);
    expect(at(3).elements.single.attributes, containsPair('r', '5'));
    expect(d.styleOf(at(1)).fill, isA<WoColourPaint>());
    await ok('drawing.undo');
    expect(d.styleOf(at(1)).fill, isA<WoGradientPaint>());
    await ok('drawing.redo');

    await ok('drawing.set_text', <String, Object?>{'element': 3, 'text': 'a\nb'});
    expect(at(2).text, 'a\nb');
    expect(
        list(await ok('drawing.transform', <String, Object?>{'elements': '2', 'x': 5, 'scale': 2, 'angle': 90})).single,
        <String, Object?>{'element': 2, 'x': -10, 'y': 10, 'width': 80, 'height': 60});
    await ok('drawing.gradient', <String, Object?>{'elements': '2 4', 'stops': '#ff0000, #0000ff', 'kind': 'radial'});
    expect((d.styleOf(at(3).elements.single).fill as WoGradientPaint).isRadial, isTrue);

    final Json group = list(await ok('drawing.arrange', <String, Object?>{'elements': '2 3', 'action': 'group'})).single;
    expect(d.root.elements.map((WoDrawingElement e) => e.name), <String>['defs', 'g', 'g']);
    expect(await ok('drawing.arrange', <String, Object?>{'elements': '${group['element']}', 'action': 'ungroup'}),
        containsPair('elements', hasLength(2)));
    await ok('drawing.arrange', <String, Object?>{'elements': '2', 'action': 'front'});
    expect(d.root.elements.last.name, 'rect');
    final Json centred =
        list(await ok('drawing.arrange', <String, Object?>{'elements': '2', 'action': 'align_centre'})).single;
    expect((centred['x']! as num) + (centred['width']! as num) / 2, 100);

    await ok('drawing.insert', <String, Object?>{'svg': '<path id="p" d="M0 0L5 5"/>', 'group': 4, 'before': circle});
    expect(at(2).elements.first.id, 'p');
    await ok('drawing.delete', <String, Object?>{'elements': '4 3'});
    expect(d.root.elements, hasLength(2));
    expect(await ok('drawing.resize', <String, Object?>{'width': 50, 'height': 60}),
        <String, Object?>{'width': 50, 'height': 60});
  });

  test('what is not possible', () async {
    await ok('drawing.insert', <String, Object?>{'svg': '<rect width="9" height="9"/><g><rect width="1" height="1"/></g>'});
    await ok('drawing.read');
    for (final (String id, Json json, WoCommandError error) in <(String, Json, WoCommandError)>[
      ('drawing.insert', <String, Object?>{'svg': '<rect'}, WoCommandError.failed),
      ('drawing.insert', <String, Object?>{'svg': 'hello'}, WoCommandError.failed),
      ('drawing.insert', <String, Object?>{'svg': '<script>x</script>'}, WoCommandError.invalidParameters),
      ('drawing.insert', <String, Object?>{'svg': '<rect/>', 'group': 1}, WoCommandError.invalidParameters),
      ('drawing.delete', <String, Object?>{'elements': '1 99'}, WoCommandError.notFound),
      ('drawing.delete', <String, Object?>{'elements': 'all'}, WoCommandError.invalidParameters),
      ('drawing.set_text', <String, Object?>{'element': 1, 'text': 'x'}, WoCommandError.invalidParameters),
      ('drawing.arrange', <String, Object?>{'elements': '1', 'action': 'ungroup'}, WoCommandError.invalidParameters),
      ('drawing.arrange', <String, Object?>{'elements': '1 3', 'action': 'group'}, WoCommandError.invalidParameters),
      ('drawing.arrange', <String, Object?>{'elements': '1', 'action': 'fly'}, WoCommandError.invalidParameters),
      ('drawing.gradient', <String, Object?>{'elements': '1', 'stops': '#ff0000'}, WoCommandError.invalidParameters),
      for (final String name in <String>['id', 'onclick', 'a b'])
        (
          'drawing.set',
          <String, Object?>{
            'elements': '1',
            'attributes': <Object?>[
              <String, Object?>{'name': name, 'value': 'x'},
            ],
          },
          WoCommandError.invalidParameters
        ),
    ]) {
      expect(await fails(id, json), error, reason: '$id $json');
    }
    expect(await fails('drawing.delete', <String, Object?>{'elements': '1'}, grant: WoGrant.read), WoCommandError.notAllowed);
  });

  test('long answers and pictures', () async {
    await ok('drawing.insert', <String, Object?>{
      'svg': '<path d="M0 0${'L1 1' * 200}"/>${'<rect width="1" height="1"/>' * 450}',
    });
    final Json first = await ok('drawing.read');
    expect((first['next'], first['of']), (400, 451));
    expect((list(first).first['attributes']! as Json)['d'], endsWith('…'));
    expect(list(await ok('drawing.read', <String, Object?>{'from': 400})), hasLength(51));
    final Json whole = await ok('drawing.read', <String, Object?>{'elements': '1', 'full': true});
    expect((list(whole).single['attributes']! as Json)['d'], hasLength(804));
    expect((await ok('drawing.picture'))['png'], 'AAAA');
    expect(host.zoom, 1);
    await ok('drawing.resize', <String, Object?>{'width': 8000, 'height': 10});
    expect((await ok('drawing.picture'))['zoom'], 20);
  });
}
