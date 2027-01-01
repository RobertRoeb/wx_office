// Pictures for programs: doc.insert_picture and the commands of the paint
// program.

import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_automation/image.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_image/wo_image.dart';

typedef Json = Map<String, Object?>;

class _Host extends WoHistoryHost implements WoPictureHost {
  _Host(super.history);

  @override
  Future<Uint8List> readPictureFile(WoParamReader p) async => p.string('path') == '/a.png'
      ? WoImage(96, 48).writePng()
      : throw const WoCommandException('not there', WoCommandError.notFound);

  @override
  Future<WoImageData?> decodePicture(Uint8List bytes) async {
    final WoSvgImage? svg = WoSvgImage.read(bytes);
    return svg == null ? WoImageData.read(bytes) : WoImageData.read(WoImage(200, 100).writePng())!.withSvg(svg);
  }

  @override
  Uint8List pictureOfWindow(int number) => number == 3
      ? WoImage(192, 96).writePng()
      : throw const WoCommandException('no window', WoCommandError.notFound);
}

class _Image implements WoImageHost {
  @override
  final WoImageHistory history = WoImageHistory(WoImage(100, 80));

  @override
  Map<String, Object?> get imageInfo => const <String, Object?>{'name': 'a.png', 'location': '/home/a.png'};

  @override
  Future<Uint8List> readPictureFile(WoParamReader p) async => WoImage(10, 20, background: WoColour.black).writePng();

  @override
  Future<WoImage> decode(Uint8List bytes) async => WoImage.readPng(bytes);
}

void main() {
  late WoCommandRegistry registry;

  Future<Json> ok(String id, Json json, {WoGrant grant = WoGrant.edit}) async {
    final WoCommandResult result = await registry.call(id, json, grant: grant);
    expect(result.isOk, isTrue, reason: '$id: $result');
    return result.data;
  }

  Future<WoCommandError?> fails(String id, Json json, {WoGrant grant = WoGrant.edit}) async =>
      (await registry.call(id, json, grant: grant)).error;

  group('doc.insert_picture', () {
    late WoHistory history;
    late String id;

    setUp(() async {
      history = WoHistory(WoDocument.blank());
      registry = WoCommandRegistry()..addAll(woDocumentCommands(_Host(history)));
      id = (((await ok('doc.read', const <String, Object?>{}))['paragraphs']! as List<Object?>).first! as Json)['paragraph']!
          as String;
      await ok('doc.insert_text', <String, Object?>{'paragraph': id, 'text': 'ab'});
    });

    test('an SVG drawing', () async {
      const String svg = '<svg viewBox="0 0 96 48"><path d="M0 0h9v9z"/></svg>';
      final Json placed =
          await ok('doc.insert_picture', <String, Object?>{'paragraph': id, 'svg': '<?xml version="1.0" encoding="x"?>\n$svg'});
      expect((placed['width'], placed['height'], placed['note']), (72.0, 36.0, null));
      final WoDocument saved = WoDocument.read(history.document.save());
      final WoPicture picture = saved.pictureAt(saved.paragraphs.first, 2)!;
      expect(picture.part, endsWith('.png'));
      expect(utf8.decode(saved.package.bytesOf(picture.svgPart!)!), startsWith('<svg xmlns="http://www.w3.org/2000/svg" viewBox'));
      final Json text = await ok('doc.insert_picture', <String, Object?>{
        'after': id,
        'data': base64Encode(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><text>a</text></svg>')),
      });
      expect(text['note'], contains('image'));
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'svg': '<svg>'}), WoCommandError.failed);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'svg': svg, 'path': '/a.png'}), isNotNull);
      // without a window nothing draws it
      registry = WoCommandRegistry()..addAll(woDocumentCommands(WoHistoryHost(history)));
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'svg': svg}), isNotNull);
    });

    test('captions', () async {
      final Json placed = await ok('doc.insert_picture', <String, Object?>{'after': id, 'path': '/a.png'});
      final Json caption = await ok('doc.insert_caption',
          <String, Object?>{'paragraph': placed['paragraph'], 'label': 'Abbildung', 'text': 'Ein See'});
      expect(caption['text'], 'Abbildung 1: Ein See');
      expect(history.document.text, 'ab\n\uFFFC\nAbbildung 1: Ein See');
      // one undo step
      history.undo();
      expect(history.document.text, 'ab\n\uFFFC');
      history.redo();
      // floating: in a text box, whose text can be read and changed
      final WoDocument d = history.document;
      final WoParagraph picture = d.paragraphs.elementAt(1);
      history.transact('Place', () => history.apply(WoPlacePicture(picture, 0, const WoFloating(wrap: WoWrap.square))));
      final Json box = await ok('doc.insert_caption', <String, Object?>{'paragraph': placed['paragraph'], 'text': 'floats'});
      expect(box['text'], 'Figure 1: floats');
      await ok('doc.insert_text', <String, Object?>{'paragraph': box['caption'], 'text': '!'});
      expect(d.withTextBoxes(d.paragraphs).map((WoParagraph p) => p.text), contains('Figure 1: floats!'));
      // a table, above it
      final Json table = await ok('doc.insert_table', <String, Object?>{
        'after': id,
        'cells': <Object?>[<Object?>['x']],
      });
      expect(table, isNotEmpty);
      final WoParagraph cell = d.paragraphs.firstWhere((WoParagraph p) => d.cellOf(p) != null);
      await ok('doc.insert_caption', <String, Object?>{'paragraph': cell.paraId, 'text': 'x'});
      expect(d.text, startsWith('ab\nTable 1: x\nx\n'));
      expect(await fails('doc.insert_caption', <String, Object?>{'paragraph': id, 'text': 'x'}), WoCommandError.notFound);
    });

    test('from a window, a file and data', () async {
      final Json first = await ok('doc.insert_picture', <String, Object?>{'paragraph': id, 'offset': 1, 'imageWindow': 3});
      // 192 x 96 pixels at 96 per inch
      expect((first['paragraph'], first['offset'], first['width'], first['height']), (id, 1, 144.0, 72.0));
      expect(history.document.text, 'a\uFFFCb');
      final Json second = await ok('doc.insert_picture',
          <String, Object?>{'after': id, 'path': '/a.png', 'width': 36, 'description': 'A lake'});
      expect((second['offset'], second['width'], second['height']), (0, 36.0, 18.0));
      expect(second['paragraph'], isNot(id));
      final String data = 'data:image/png;base64,${base64Encode(WoImage(10, 10).writePng())}';
      final Json third = await ok('doc.insert_picture', <String, Object?>{'paragraph': id, 'data': data});
      expect(third['offset'], 3);
      expect(history.document.text, 'a\uFFFCb\uFFFC\n\uFFFC');
      // it is saved, with its description
      final WoDocument saved = WoDocument.read(history.document.save());
      expect(saved.pictureAt(saved.paragraphs.last, 0), isNotNull);
      expect(saved.text, history.document.text);
      // one step each
      await ok('doc.undo', const <String, Object?>{});
      await ok('doc.undo', const <String, Object?>{});
      expect(history.document.text, 'a\uFFFCb');
      await ok('doc.undo', const <String, Object?>{});
      expect(history.document.text, 'ab');
    });

    test('a large picture fits into the text', () async {
      final Json large = await ok('doc.insert_picture', <String, Object?>{
        'paragraph': id,
        'imageWindow': 3,
        'width': 1500,
      });
      expect(large['width']! as double, lessThan(600));
      expect((large['width']! as double) / (large['height']! as double), closeTo(2, 0.02));
    });

    test('what cannot be inserted changes nothing', () async {
      final int version = history.version;
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id}), WoCommandError.invalidParameters);
      expect(await fails('doc.insert_picture', <String, Object?>{'imageWindow': 3}), WoCommandError.invalidParameters);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'imageWindow': 3, 'data': 'AAAA'}),
          WoCommandError.invalidParameters);
      expect(await fails('doc.insert_picture', <String, Object?>{'after': id, 'offset': 1, 'imageWindow': 3}),
          WoCommandError.invalidParameters);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'data': '%'}),
          WoCommandError.invalidParameters);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'data': 'AAAA'}), WoCommandError.failed);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'imageWindow': 4}), WoCommandError.notFound);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'path': '/b.png'}), WoCommandError.notFound);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'imageWindow': 3, 'version': version - 1}),
          WoCommandError.conflict);
      expect(await fails('doc.insert_picture', <String, Object?>{'paragraph': id, 'imageWindow': 3}, grant: WoGrant.read),
          WoCommandError.notAllowed);
      expect((history.version, history.document.text), (version, 'ab'));
    });
  });

  group('image', () {
    late _Image host;
    const WoColour red = WoColour(255, 0, 0);
    const WoColour blue = WoColour(0, 0, 255);

    setUp(() => registry = WoCommandRegistry()..addAll(woImageCommands(host = _Image())));

    test('shapes of one call are one step', () async {
      await ok('image.draw', <String, Object?>{
        'shapes': <Object?>[
          <String, Object?>{'kind': 'rectangle', 'x': 0, 'y': 0, 'x2': 99, 'y2': 79, 'fill': '#0000ff'},
          <String, Object?>{'kind': 'polygon', 'points': '10,10 30,10 30,30 10,30', 'fill': '#ff0000'},
          <String, Object?>{'kind': 'ellipse', 'x': 40, 'y': 10, 'x2': 60, 'y2': 30, 'color': '#ff0000', 'width': 2},
          <String, Object?>{'kind': 'fill', 'x': 50, 'y': 20, 'color': '#00ff00'},
          <String, Object?>{'kind': 'line', 'x': 0, 'y': 50, 'x2': 99, 'y2': 50, 'color': '#ff0000'},
          <String, Object?>{'kind': 'path', 'points': '0 60, 50 60, 99 70', 'color': '#ff0000', 'width': 3},
        ],
      });
      final WoImage image = host.history.image;
      expect(image.pixel(20, 20), red);
      expect(image.pixel(35, 20), blue);
      expect(image.pixel(50, 20), const WoColour(0, 255, 0));
      expect(image.pixel(41, 11), blue, reason: 'outside of the ellipse');
      expect((image.pixel(77, 50), image.pixel(20, 61)), (red, red));
      await ok('image.undo', const <String, Object?>{});
      expect(image.pixel(20, 20), WoColour.white);
      expect(host.history.canUndo, isFalse);
      await ok('image.redo', const <String, Object?>{});
      expect(host.history.image.pixel(50, 20), const WoColour(0, 255, 0));
    });

    test('a wrong shape draws nothing and says which', () async {
      for (final Json shape in <Json>[
        <String, Object?>{'kind': 'star'},
        <String, Object?>{'kind': 'line', 'x': 1, 'y': 1, 'x2': 5, 'y2': 5},
        <String, Object?>{'kind': 'line', 'x': 1, 'y': 1, 'x2': 5, 'color': '#000000'},
        <String, Object?>{'kind': 'rectangle', 'x': 1, 'y': 1, 'x2': 5, 'y2': 5, 'color': 'red'},
        <String, Object?>{'kind': 'polygon', 'points': '1,1 2,2', 'fill': '#000000'},
        <String, Object?>{'kind': 'polygon', 'points': '1,1 2,NaN 3,3', 'fill': '#000000'},
        <String, Object?>{'kind': 'path', 'points': '1,1 2,2', 'color': '#000000', 'colour': '#000000'},
      ]) {
        final WoCommandResult result = await registry.call(
            'image.draw',
            <String, Object?>{
              'shapes': <Object?>[
                <String, Object?>{'kind': 'rectangle', 'x': 1, 'y': 1, 'x2': 5, 'y2': 5, 'fill': '#000000'},
                shape,
              ],
            },
            grant: WoGrant.edit);
        expect(result.error, WoCommandError.invalidParameters, reason: '$shape');
        expect(result.message, contains('shapes[1]'));
      }
      expect(await fails('image.draw', <String, Object?>{'shapes': <Object?>[]}), WoCommandError.invalidParameters);
      expect(host.history.canUndo, isFalse);
    });

    test('place, crop, look', () async {
      final Json placed = await ok('image.place_picture', <String, Object?>{'x': 50, 'y': 0, 'path': '/x.png', 'height': 40});
      expect(placed, <String, Object?>{'width': 20, 'height': 40});
      expect((host.history.image.pixel(60, 30), host.history.image.pixel(75, 30)), (WoColour.black, WoColour.white));
      expect(await fails('image.place_picture', <String, Object?>{'x': 0, 'y': 0, 'data': 'AAAA'}), WoCommandError.failed);
      expect(await fails('image.crop', <String, Object?>{'x': 200, 'y': 0, 'width': 5, 'height': 5}),
          WoCommandError.invalidParameters);
      expect(await ok('image.crop', <String, Object?>{'x': 50, 'y': 0, 'width': 20, 'height': 10}),
          <String, Object?>{'width': 20, 'height': 10});
      final Json picture = await ok('image.picture', <String, Object?>{'zoom': 50}, grant: WoGrant.read);
      final WoImage seen = WoImage.readPng(base64Decode(picture['png']! as String));
      expect((seen.width, seen.height, seen.pixel(5, 2)), (10, 5, WoColour.black));
    });

    test('levels', () async {
      final Json info = await ok('image.info', const <String, Object?>{}, grant: WoGrant.read);
      expect((info['name'], info['width'], info['height'], info['location']), ('a.png', 100, 80, null));
      expect((await ok('image.info', const <String, Object?>{}, grant: const WoGrant(WoAccess.files)))['location'], isNotNull);
      expect(await fails('image.crop', <String, Object?>{'x': 0, 'y': 0, 'width': 5, 'height': 5}, grant: WoGrant.read),
          WoCommandError.notAllowed);
    });
  });
}
