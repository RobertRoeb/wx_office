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
    final double left = ((box.size.width - 816) / 2).floorToDouble();
    Future<int?> clicked(int i) async {
      await tester.tapAt(corner + Offset(left + _places[i].$1 / 15 + 50, 20 + _places[i].$2 / 15 + 30),
          kind: ui.PointerDeviceKind.mouse);
      await settle();
      return _frame.isPictureSelected ? _frame.selection!.anchor.offset : null;
    }

    expect(await clicked(0), 0);
    expect(await clicked(1), isNull);
    expect(await clicked(2), 2);
    // (its timers end with it)
    _frame.close(true);
  });
}
