// The chat pane with the demo agent in a real main window. Needs the Flutter
// port.

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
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

  testWidgets('the demo agent works in the window', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_agent_panel_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    bool shown(String label) => find.text(label).evaluate().isNotEmpty;
    Future<void> press(String label, bool Function() done) async {
      await tester.tap(find.text(label));
      for (int i = 0; i < 100 && !done(); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(done(), isTrue, reason: label);
      // (the last call has shown its result)
      await tester.pump(const Duration(milliseconds: 1500));
    }

    expect(shown('Insert a table'), isFalse);
    expect(frame.commands.executeById('view.agent_panel'), isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    expect(frame.state.agentPanel, isTrue);
    expect(shown('Insert a table'), isTrue);

    await press('Insert a table', () => frame.document.document.text.contains('Boat trip'));
    await press('Undo your changes', () => !frame.document.document.text.contains('Boat trip'));
    expect(frame.document.history.canUndo, isFalse);

    // one pane at a time
    frame.commands.executeById('review.pane');
    await tester.pump(const Duration(milliseconds: 200));
    expect((frame.state.rightPanel, frame.state.agentPanel), (true, false));
    frame.commands.executeById('view.agent_panel');
    await tester.pump(const Duration(milliseconds: 200));
    expect((frame.state.rightPanel, frame.state.agentPanel), (false, true));
    // (its timers end with it)
    frame.close(true);
  });
}
