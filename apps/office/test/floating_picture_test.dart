// Floating pictures: on the screen, selected with the mouse, and in a PDF.
// Needs the Flutter port.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show PointerDeviceKind;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/src/window/document_session.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxMainFrame()..show();
    return true;
  }
}

// A page with three pictures, each 100 x 60 pixels of the screen: a red one
// that the text goes around, a green one behind the text and a blue one at
// the bottom, where there is no text. In twips from the corner of the page.
const List<(int, int)> _places = <(int, int)>[(3000, 1800), (6000, 1800), (3000, 12000)];
const List<WoColour> _colours = <WoColour>[WoColour(255, 0, 0), WoColour(0, 255, 0), WoColour(0, 0, 255)];

WoDocument _document() {
  final WoDocument d = WoDocument.blank();
  d.apply(WoInsertText(d.paragraphs.first, 0, 'word ' * 200));
  for (final WoColour colour in _colours.reversed) {
    final WoImage image = WoImage(100, 60, background: colour);
    d.apply(WoInsertFragment(d.paragraphs.first, 0, WoFragment.picture(WoImageData.read(image.writePng())!)));
  }
  final WoDocxPackage package = WoDocxPackage.read(d.save());
  int i = 0;
  final String xml = utf8.decode(package.bytesOf('word/document.xml')!).replaceAllMapped(
      RegExp('<wp:inline([^>]*)>(<wp:extent[^>]*/><wp:effectExtent[^>]*/>)(.*?)</wp:inline>'), (Match m) {
    final (int x, int y) = _places[i];
    final String wrap = i++ == 0 ? '<wp:wrapSquare wrapText="bothSides"/>' : '<wp:wrapNone/>';
    return '<wp:anchor${m[1]} simplePos="0" relativeHeight="$i" behindDoc="${i == 1 ? 0 : 1}" locked="0" '
        'layoutInCell="1" allowOverlap="1"><wp:simplePos x="0" y="0"/>'
        '<wp:positionH relativeFrom="page"><wp:posOffset>${x * 635}</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="page"><wp:posOffset>${y * 635}</wp:posOffset></wp:positionV>'
        '${m[2]}$wrap${m[3]}</wp:anchor>';
  });
  expect(i, 3);
  package.setBytes('word/document.xml', utf8.encode(xml));
  return WoDocument.read(package.save());
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  test('in a PDF', () async {
    final WxPDFUint8ListOutput output = WxPDFUint8ListOutput();
    expect(await woExportPdf(woLayoutDocument(_document()).pages, output), isTrue);
    final String pdf = latin1.decode(await output.result);
    // (each has a mask of its transparency, too)
    expect('/Subtype /Image /Width 100 /Height 60 /ColorSpace /DeviceRGB'.allMatches(pdf).length, 3);
    expect('/ColorSpace /DeviceGray'.allMatches(pdf).length, 3);
  });

  testWidgets('on the screen', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1500));
    final Directory folder = Directory.systemTemp.createTempSync('wo_floating_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    woEditImage = (WoEmbeddedImage image) => throw UnimplementedError();
    addTearDown(() => woEditImage = null);
    _App().run();
    await settle();
    _frame.setDocument(WoDocumentSession.recovered(_document(), 'floating'));
    _frame.commands.executeById('view.zoom_100');
    await settle();

    // drawn at its place, the text around it or over it
    final WoCommandResult result = await _frame.commands
        .call('doc.page_picture', <String, Object?>{'page': 1}, grant: WoGrant.read);
    final WoImage page = WoImage.readPng(base64Decode(result.data['png']! as String));
    Set<WoColour> coloursOf(int i) => <WoColour>{
          for (int y = 2; y < 58; y++)
            for (int x = 2; x < 98; x++) page.pixel(_places[i].$1 ~/ 15 + x, _places[i].$2 ~/ 15 + y),
        };
    expect(coloursOf(0), <WoColour>{_colours[0]});
    expect(coloursOf(1), contains(_colours[1]));
    expect(coloursOf(1).length, greaterThan(1), reason: 'the text is over it');
    expect(coloursOf(2), <WoColour>{_colours[2]});

    // a click selects it; behind text, only where there is no text
    final RenderBox box = find
        .byType(CustomPaint)
        .evaluate()
        .firstWhere((Element e) => switch ((e.widget as CustomPaint).painter) {
              final WxCustomPainter p => p.window is WxDocumentView,
              _ => false,
            })
        .renderObject! as RenderBox;
    final Offset corner = box.localToGlobal(Offset.zero);
    final double left =
        ((box.size.width - woLayoutDocument(_document()).pages.first.width / 15) / 2).floorToDouble();
    Future<int?> clicked(int i) async {
      await tester.tapAt(corner + Offset(left + _places[i].$1 / 15 + 50, 20 + _places[i].$2 / 15 + 30),
          kind: ui.PointerDeviceKind.mouse);
      await settle();
      return _frame.isPictureSelected ? _frame.selection!.anchor.offset : null;
    }

    expect(await clicked(0), 0);
    expect(await clicked(1), isNull);
    expect(await clicked(2), 2);

    // dragged further down: the text goes around it there, in one step
    final WoHistory history = _frame.document.history;
    final WoDocument d = _frame.document.document;
    WoPlacedFloat red() => woLayoutDocument(d).pages.first.floats.firstWhere((WoPlacedFloat f) => f.object.floating!.wrap != WoWrap.none);
    Offset on(int x, int y) => corner + Offset(left + x / 15, 20 + y / 15);
    Future<void> drag(Offset from, Offset to) async {
      final TestGesture g = await tester.startGesture(from, kind: ui.PointerDeviceKind.mouse);
      await g.moveTo(from + (to - from) / 2);
      await tester.pump(const Duration(milliseconds: 50));
      await g.moveTo(to);
      await tester.pump(const Duration(milliseconds: 50));
      await g.up();
      await settle();
    }

    await drag(on(3300, 2100), on(4800, 3000));
    expect((red().x, red().y, history.undoLabel), (4500, 2700, 'Move picture'));
    expect(_frame.isPictureSelected, isTrue);
    _frame.commands.executeById('edit.undo');
    await settle();
    expect((red().x, red().y, history.canUndo), (3000, 1800, false));

    // attached to the text: at the same place, and it moves with it
    void run(String id, Map<String, Object?> params) => _frame.commands.executeById(id, params);
    expect(await clicked(0), 0);
    expect((_frame.state.pictureWrap, _frame.state.pictureAttached), ('square', 'page'));
    run('layout.attach_picture', <String, Object?>{'to': 'text'});
    await settle();
    expect((red().x, red().y, red().floating.movesWithText, _frame.state.pictureAttached), (3000, 1800, true, 'text'));
    final WoParagraph first = d.paragraphs.first;
    history.apply(WoSplitParagraph(first, d.paragraphs.first.text.indexOf('word')));
    history.undo();

    // into the line and back
    for (final (String mode, String label) in woPictureWraps) {
      run('layout.wrap_text', <String, Object?>{'mode': mode});
      await settle();
      expect((label, _frame.state.pictureWrap), (label, mode));
    }
    run('layout.wrap_text', <String, Object?>{'mode': 'square'});
    run('picture.move', <String, Object?>{'x': 300, 'y': 200.5});
    await settle();
    expect((red().x, red().y), (6000, 4010));
    // it stays on the page, with the text around it below the top margin
    run('picture.move', <String, Object?>{'x': 5000, 'y': -5});
    await settle();
    expect((red().x + red().width, red().y), (woLayoutDocument(d).pages.first.width, 1440));
    run('layout.wrap_text', <String, Object?>{'mode': 'front'});
    run('picture.move', <String, Object?>{'x': 300, 'y': 0});
    await settle();
    expect(woLayoutDocument(d).pages.first.floats.map((WoPlacedFloat f) => (f.x, f.y)), contains((6000, 0)));
    while (history.canUndo) {
      _frame.commands.executeById('edit.undo');
    }
    await settle();
    expect((red().x, red().y), (3000, 1800));

    // from the line to beside other paragraphs, and to another page
    final WoDocument made = WoDocument.blank();
    for (int i = 0; i < 40; i++) {
      made.apply(WoInsertText(made.paragraphs.last, 0, 'word ' * 60));
      made.apply(WoSplitParagraph(made.paragraphs.last, 300));
    }
    final WoImage image = WoImage(200, 200, background: _colours[0]);
    made.apply(WoInsertFragment(made.paragraphs.elementAt(2), 10, WoFragment.picture(WoImageData.read(image.writePng())!)));
    final WoDocument read = WoDocument.read(made.save());
    _frame.setDocument(WoDocumentSession.recovered(read, 'floating'));
    await settle();
    final WoHistory steps = _frame.document.history;
    final WoParagraph p = read.paragraphs.elementAt(2);
    _frame.select((anchor: (paragraph: p, offset: 10), caret: (paragraph: p, offset: 11)));
    await settle();
    expect((_frame.state.pictureWrap, _frame.state.pictureAttached), ('inline', ''));
    final int lines = woLayoutDocument(read).pages.length;
    (int, WoPlacedFloat)? shown() {
      final List<WoPage> pages = woLayoutDocument(read).pages;
      for (int i = 0; i < pages.length; i++) {
        if (pages[i].floats.isNotEmpty) return (i, pages[i].floats.single);
      }
      return null;
    }

    int paragraphOf() => read.paragraphs.toList().indexOf(shown()!.$2.paragraph);
    run('layout.wrap_text', <String, Object?>{'mode': 'square'});
    await settle();
    expect((paragraphOf(), _frame.state.pictureAttached), (2, 'text'));
    // the text above moves up when the picture goes: it is where it was put all the same
    run('picture.move', <String, Object?>{'x': 200, 'y': 500});
    await settle();
    expect((shown()!.$1, shown()!.$2.x, shown()!.$2.y), (0, 4000, 10000));
    expect(paragraphOf(), greaterThan(4));
    expect(shown()!.$2.floating.y, greaterThanOrEqualTo(0));
    run('picture.move', <String, Object?>{'x': 72, 'y': 300, 'page': 2});
    await settle();
    expect((shown()!.$1, shown()!.$2.x, shown()!.$2.y), (1, 1440, 6000));
    run('layout.attach_picture', <String, Object?>{'to': 'page'});
    await settle();
    expect((shown()!.$1, shown()!.$2.x, shown()!.$2.y, shown()!.$2.floating.verticalFrom), (1, 1440, 6000, 'page'));
    run('picture.move', <String, Object?>{'x': 72, 'y': 300, 'page': 1});
    await settle();
    expect((shown()!.$1, shown()!.$2.x, shown()!.$2.y), (0, 1440, 6000));
    for (int i = 0; i < 5; i++) {
      steps.undo();
    }
    expect((steps.canUndo, shown(), woLayoutDocument(read).pages.length), (false, null, lines));

    // two pictures that overlap and one beside them, all in front of the text
    final WoDocument three = _document();
    for (final (int i, (int x, int y)) in <(int, int)>[(3000, 1800), (3600, 2100), (8000, 9000)].indexed) {
      three.apply(WoPlacePicture(three.paragraphs.first, i,
          WoFloating(horizontalFrom: 'page', verticalFrom: 'page', x: x, y: y, wrap: WoWrap.none, zOrder: i + 1)));
    }
    _frame.setDocument(WoDocumentSession.recovered(three, 'floating'));
    _frame.commands.executeById('view.zoom_100');
    await settle();
    final WoHistory changes = _frame.document.history;
    WoPlacedFloat at(int i) =>
        woLayoutDocument(three).pages.first.floats.firstWhere((WoPlacedFloat f) => f.box.start == i);
    String order() =>
        (<int>[0, 1, 2]..sort((int a, int b) => at(a).floating.zOrder.compareTo(at(b).floating.zOrder))).join(' ');
    Future<void> select(int i) async {
      final WoParagraph p = three.paragraphs.first;
      _frame.select((anchor: (paragraph: p, offset: i), caret: (paragraph: p, offset: i + 1)));
      await settle();
    }

    Future<void> does(String id, Map<String, Object?> params) async {
      run(id, params);
      await settle();
    }

    Future<void> undo() async {
      run('edit.undo', const <String, Object?>{});
      await settle();
      expect(changes.canUndo, isFalse, reason: 'one step');
    }

    await select(0);
    await does('layout.bring_forward', <String, Object?>{'to': 'step'});
    expect((order(), _frame.isPictureSelected), ('1 0 2', true));
    await undo();
    expect(order(), '0 1 2');
    await does('layout.bring_forward', <String, Object?>{'to': 'front'});
    expect(order(), '1 2 0');
    await undo();
    await select(2);
    await does('layout.bring_forward', <String, Object?>{'to': 'step'}); // nothing in front of it
    expect(changes.canUndo, isFalse);
    await does('layout.send_backward', <String, Object?>{'to': 'step'}); // also past one that does not overlap
    expect(order(), '0 2 1');
    await undo();
    await does('layout.send_backward', <String, Object?>{'to': 'back'});
    expect(order(), '2 0 1');
    await undo();

    // aligned
    final WoPage sheet = woLayoutDocument(three).pages.first;
    await select(0);
    await does('layout.align', <String, Object?>{'to': 'center'});
    expect((at(0).x + at(0).width / 2 - sheet.width / 2).abs(), lessThan(2));
    expect((at(0).y, _frame.state.pictureAlign), (1800, ('center', '')));
    await undo();
    await does('layout.align', <String, Object?>{'to': 'bottom'});
    expect((at(0).x, _frame.state.pictureAlign), (3000, ('', 'bottom')));
    expect(at(0).y, greaterThan(sheet.height ~/ 2));
    await undo();

    // the distance to the text
    await does('picture.distance', <String, Object?>{'left': 20});
    expect(at(0).floating.distances.left, 400);
    await undo();
    await does('layout.wrap_text', <String, Object?>{'mode': 'square'});
    await does('picture.distance', <String, Object?>{'left': 20, 'side': 'left'});
    expect((at(0).floating.distances.left, at(0).floating.distances.right, at(0).floating.wrapSide), (400, 0, WoWrapSide.left));
    changes.undo();
    await undo();

    // another size with the handles: a corner keeps the proportions (1500 x 900)
    // (the view has moved to the picture at the bottom of the page)
    final WxDocumentView view = (find
            .byType(CustomPaint)
            .evaluate()
            .map((Element e) => (e.widget as CustomPaint).painter)
            .whereType<WxCustomPainter>()
            .firstWhere((WxCustomPainter p) => p.window is WxDocumentView))
        .window as WxDocumentView;
    Offset seen(int x, int y) => on(x, y) - Offset(0, view.getViewStartPixels().y.toDouble());
    await select(0);
    await drag(seen(4500, 2700), seen(6000, 2700));
    expect((at(0).x, at(0).y, at(0).width, at(0).height), (3000, 1800, 3000, 1800));
    expect(changes.undoLabel, 'Resize picture');
    await undo();
    await select(0);
    await drag(seen(3000, 1800), seen(1500, 1800));
    expect((at(0).x, at(0).y, at(0).width, at(0).height), (1500, 900, 3000, 1800));
    expect(_frame.isPictureSelected, isTrue);
    await undo();
    await select(0);
    await drag(seen(4500, 2250), seen(5100, 2600)); // the right edge
    expect((at(0).x, at(0).y, at(0).width, at(0).height), (3000, 1800, 2100, 900));
    await undo();
    await select(0);
    await drag(seen(4500, 2250), seen(300, 2250)); // not smaller than small
    expect((at(0).x, at(0).width), (3000, 120));
    await undo();

    // moved with the text while it is resized at the left and the top
    await select(0);
    await does('layout.attach_picture', <String, Object?>{'to': 'text'});
    await does('picture.resize', <String, Object?>{'width': 50, 'height': 70, 'x': 160, 'y': 100});
    expect((at(0).x, at(0).y, at(0).width, at(0).height), (3200, 2000, 1000, 1400));

    // a picture in the line
    await does('layout.wrap_text', <String, Object?>{'mode': 'inline'});
    await does('picture.resize', <String, Object?>{'width': 60, 'height': 30});
    final WoObject inLine = three.objectAt(three.paragraphs.first, _frame.selection!.anchor.offset)!;
    expect((inLine.isFloating, inLine.width, inLine.height), (false, 1200, 600));
    expect(_frame.commands.find('layout.align')!.isEnabled, isFalse);

    // (its timers end with it)
    _frame.close(true);
  });
}
