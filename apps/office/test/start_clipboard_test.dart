// "New from clipboard" on the start page. Needs the Flutter port, whose clipboard has only pictures
// of this program.

import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:flutter/rendering.dart' show RenderBox;
import 'package:flutter/services.dart' show MethodCall, MethodChannel, SystemChannels;
import 'package:flutter/widgets.dart' show CustomPaint, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wo_paint/wo_paint.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

int _shown = 0;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    woAppKinds.add(WoAppKind(
        id: 'paint',
        title: woTrMark('Paint'),
        subtitle: '',
        icon: 'paint.image',
        fileTypes: '',
        extensions: const <String>['png'],
        newDocument: () async {},
        openFile: WxPaintFrame.openFile,
        newFromClipboard: () async {
          final bool shown = await WxPaintFrame.showClipboard();
          if (shown) _shown++;
          return shown;
        }));
    WxStartFrame.showStart();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('new from clipboard on the start page', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1300, 900));
    final Directory folder = Directory.systemTemp.createTempSync('wo_start_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    String? system;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') system = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      if (call.method == 'Clipboard.getData') return <String, Object?>{'text': system};
      return null;
    });
    Future<void> settle() async {
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    _App().run();
    await settle();

    // the list of the New page, null if another page is shown
    (WxRibbonBackstageList, RenderBox)? newPage() {
      for (final Element e in find.byType(CustomPaint).evaluate()) {
        final Object? painter = (e.widget as CustomPaint).painter;
        final WxWindow? window = painter is WxCustomPainter ? painter.window : null;
        if (window is WxRibbonBackstageList && window.getEntries().firstOrNull?.title == 'Paint') {
          return (window, e.renderObject! as RenderBox);
        }
      }
      return null;
    }

    // New in the sidebar, which is in the drawer here
    Future<(WxRibbonBackstageList, RenderBox)> openNew() async {
      for (double y = 60; y < 400; y += 40) {
        await tester.tapAt(const Offset(28, 28));
        await settle();
        await tester.tapAt(Offset(100, y));
        await settle();
        // beside the drawer: closes it
        await tester.tapAt(const Offset(1200, 850));
        await settle();
        final (WxRibbonBackstageList, RenderBox)? page = newPage();
        if (page != null) return page;
      }
      throw StateError('no New page');
    }

    Future<void> clickSecond(RenderBox list) async {
      await tester.tapAt(list.localToGlobal(const Offset(120, 155)));
      await settle();
    }

    final (WxRibbonBackstageList list, RenderBox box) = await openNew();
    expect(list.getEntries().map((WxRibbonBackstageListEntry e) => (e.title, e.enabled)),
        <(String, bool)>[('Paint', true), ('New from clipboard', false)]);
    await clickSecond(box);
    expect((_shown, find.textContaining('no picture').evaluate().length), (0, 0));

    // a picture
    final WoImage red = WoImage(30, 20, background: const WoColour(255, 0, 0));
    final WxBitmap bitmap = WxBitmap.fromImage(WxImage.fromRGBA(30, 20, red.pixels));
    await bitmap.waitUntilOk();
    final WxClipboard clipboard = wxGetClipboard();
    expect(clipboard.open(), isTrue);
    expect(clipboard.setData(WxBitmapDataObject(bitmap)), isTrue);
    clipboard.close();
    final (WxRibbonBackstageList again, RenderBox place) = await openNew();
    expect(again.getEntries()[1].enabled, isTrue);
    await clickSecond(place);
    expect(_shown, 1);
    expect(find.textContaining('30'), findsWidgets);
  });
}
