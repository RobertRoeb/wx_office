// The timers of a window end with it: each window stops its own in dispose.
// Needs the Flutter port (see pdf_export_test.dart).

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter/widgets.dart' show CustomPaint, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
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

// The view of the document.
WxWindow _view() => find
    .byType(CustomPaint)
    .evaluate()
    .map((Element e) => (e.widget as CustomPaint).painter)
    .whereType<WxCustomPainter>()
    .firstWhere((WxCustomPainter p) => p.window is WxDocumentView)
    .window;

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('no timer of a window goes on without it', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_timers_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);

    // the timers that code of the writer starts, with the place
    final Map<Timer, String> started = <Timer, String>{};
    Timer note(Timer timer) {
      final Iterable<String> places =
          StackTrace.current.toString().split('\n').where((String line) => line.contains('package:wo_writer/'));
      if (places.isNotEmpty) started[timer] = places.first;
      return timer;
    }

    List<String> running() => <String>[
          for (final MapEntry<Timer, String> e in started.entries)
            if (e.key.isActive) e.value,
        ];

    await runZoned(() async {
      _App().run();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      frame.commands.executeById('edit.find');
      _view().setFocus();
      await tester.pump(const Duration(milliseconds: 300));
      // the caret blinks; the counts, the search and the backup follow the change later
      frame.document.history.apply(WoInsertText(frame.document.document.paragraphs.first, 0, 'text ' * 20));
      frame.undo();
      expect(running(), hasLength(greaterThanOrEqualTo(4)));
      frame.close(true);
      expect(running(), isEmpty);
    },
        zoneSpecification: ZoneSpecification(
            createTimer: (Zone self, ZoneDelegate parent, Zone zone, Duration duration, void Function() f) =>
                note(parent.createTimer(zone, duration, f)),
            createPeriodicTimer: (Zone self, ZoneDelegate parent, Zone zone, Duration period, void Function(Timer) f) =>
                note(parent.createPeriodicTimer(zone, period, f))));
  });
}
