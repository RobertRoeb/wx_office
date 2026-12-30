// The title of a window shows whether its document has changes that are not
// saved. Needs the Flutter port (see pdf_export_test.dart).

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_paint/wo_paint.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _writer;
late WxPaintFrame _paint;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _writer = WxMainFrame()..show();
    _paint = WxPaintFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an asterisk for changes that are not saved', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_title_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));

    final String name = _writer.getTitle();
    expect(name, allOf(endsWith(' – WxOffice'), isNot(startsWith('*'))));
    final WoHistory history = _writer.document.history;
    history.apply(WoInsertText(_writer.document.document.paragraphs.first, 0, 'text'));
    expect(_writer.getTitle(), '*$name', reason: 'at once, not after a moment');
    _writer.undo();
    expect(_writer.getTitle(), name);
    _writer.redo();
    expect(_writer.getTitle(), '*$name');
    history.markSaved();
    expect(_writer.getTitle(), name);

    final String image = _paint.getTitle();
    expect(image, allOf(endsWith(' – WxOffice'), isNot(startsWith('*'))));
    _paint.history.apply(const WoDrawRectangle(1, 1, 9, 9, fill: WoColour.black));
    expect(_paint.getTitle(), '*$image');
    _paint.history.undo();
    expect(_paint.getTitle(), image);

    _writer.close(true);
    _paint.close(true);
    await tester.pump(const Duration(seconds: 1));
  });
}
