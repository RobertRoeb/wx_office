// The scrollbars of the pages are only there if there is something to scroll,
// also where the size of the window is not a whole number of pixels (as on a
// scaled display). Needs the Flutter port.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show RawScrollbar, ScrollController, ScrollbarOrientation, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    frame = WxMainFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('scrollbars only if needed', (WidgetTester tester) async {
    final Directory folder = Directory.systemTemp.createTempSync('wo_scrollbar_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);

    // how far the pages can be scrolled to the right
    Future<double> extentAt(double width) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      final List<double> extents = <double>[
        for (final RawScrollbar bar
            in tester.widgetList<RawScrollbar>(find.byWidgetPredicate((Widget w) => w is RawScrollbar)))
          if (bar.controller case final ScrollController pages?
              when bar.scrollbarOrientation == ScrollbarOrientation.bottom && pages.hasClients)
            pages.position.maxScrollExtent,
      ];
      return extents.single;
    }

    await tester.binding.setSurfaceSize(const Size(1500, 900));
    _App().run();
    for (final double width in <double>[1500, 1500.4, 1500.6, 1400.5, 1600.75, 1500.6]) {
      expect(await extentAt(width), 0, reason: 'at $width');
    }
    frame.commands.executeById('view.zoom', <String, Object?>{'percent': 400});
    expect(await extentAt(1500.6), greaterThan(100));
    frame.commands.executeById('view.zoom_100');
    expect(await extentAt(1500.6), 0);
    // (its timers end with it)
    frame.close(true);
  });
}
