// The user lets agents work in a window with the commands of the button in the
// status bar. Needs the Flutter port.

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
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

  testWidgets('what agents may do', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_access_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    Future<void> choose(String id) async {
      frame.commands.executeById(id);
      // the setting and the address are written to the disk first
      final Stopwatch time = Stopwatch()..start();
      do {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      } while (!frame.commands.find(id)!.isChecked && time.elapsedMilliseconds < 5000);
      await tester.pump();
    }

    List<String> checked() => <String>[
          for (final String id in <String>['file.agents_off', 'file.agents_read', 'file.agents_edit'])
            if (frame.commands.find(id)!.isChecked) id,
        ];

    expect(frame.agentAccess, isNull);
    expect(checked(), <String>['file.agents_off']);
    expect(find.text('AI agents: off'), findsOneWidget);
    await choose('file.agents_read');
    expect(frame.agentAccess, WoAccess.read);
    expect(checked(), <String>['file.agents_read']);
    expect(find.text('AI agents: read'), findsOneWidget);
    await choose('file.agents_edit');
    expect(frame.agentAccess, WoAccess.edit);
    expect(find.text('AI agents: read and change'), findsOneWidget);
    await choose('file.agents_off');
    expect(frame.agentAccess, isNull);
    expect(checked(), <String>['file.agents_off']);

    // an agent cannot give itself more rights
    await choose('file.agents_read');
    for (final String id in <String>['file.agents_edit', 'file.agents_off', 'file.agents']) {
      final WoCommandResult result =
          await frame.commands.call(id, const <String, Object?>{}, grant: const WoGrant(WoAccess.files));
      expect(result.error, WoCommandError.needsUser);
    }
    expect(frame.agentAccess, WoAccess.read);
    await choose('file.agents_off');
    // (its timers end with it)
    frame.close(true);
  });
}
