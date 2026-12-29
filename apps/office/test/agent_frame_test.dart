// The chat with the demo agent on a phone: a frame over the main window. Needs the Flutter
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
  bool isTouch() => true;

  @override
  bool onInit() {
    setAppName('wxoffice');
    frame = WxMainFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the chat makes room for the document', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 850));
    final Directory folder = Directory.systemTemp.createTempSync('wo_agent_panel_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // The first layout of the main window, before it knows its size, is too wide
    // for a phone in the font of the tests; the next one is not.
    expect('${tester.takeException() ?? 'overflowed'}', contains('overflowed'));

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

    Future<void> openChat() async {
      frame.commands.executeById('view.agent_panel');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(frame.state.agentPanel, isTrue);
    }

    // a question is answered in it
    await openChat();
    await press('What is in this document?', () => shown('What is in this document?'));
    await tester.pump(const Duration(seconds: 3));
    expect(frame.state.agentPanel, isTrue);

    // it goes when the document changes, and there is a way back at the end
    await press('Insert a table', () => !frame.state.agentPanel);
    for (int i = 0; i < 100 && !shown('Chat'); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(frame.document.document.text, contains('Boat trip'));
    expect(shown('Stop'), isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Chat'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(frame.state.agentPanel, isTrue);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(seconds: 1));
    expect(frame.state.agentPanel, isFalse);

    // opened while the agent works, it stays
    await openChat();
    await tester.tap(find.text('Write an example text'));
    for (int i = 0; i < 100 && frame.state.agentPanel; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await openChat();
    await tester.pump(const Duration(seconds: 5));
    expect(frame.state.agentPanel, isTrue);
    expect(frame.document.document.text, contains('Sun cream'));
    // (its timers end with it)
    frame.close(true);
  });
}
