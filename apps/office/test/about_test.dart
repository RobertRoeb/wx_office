// The about dialog of wxDart (wxGenericAboutBox), which the Web and Flutter ports show. Needs the
// Flutter port (see pdf_export_test.dart).

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

late WxFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxFrame(null, -1, 'Test')..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the about dialog', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 800));
    final Directory folder = Directory.systemTemp.createTempSync('wo_about_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    _App().run();
    await settle();

    woShowAbout(_frame);
    await settle();
    expect(find.text('WxOffice'), findsWidgets);
    expect(find.textContaining('wxWindows Library Licence'), findsOneWidget);
    expect(find.textContaining('Robert Roebling'), findsOneWidget);
    await tester.tap(find.text('Ok'));
    await settle();
    expect(find.textContaining('wxWindows Library Licence'), findsNothing);

    wxAboutBox(
        WxAboutDialogInfo()
          ..setName('My App')
          ..setVersion('1.2')
          ..setCopyright('(C) Me')
          ..setWebSite('https://example.com', description: 'Web site')
          ..addDeveloper('Ann')
          ..addDeveloper('Bob'),
        _frame);
    await settle();
    for (final String text in <String>['My App', 'Version 1.2', '© Me', 'Web site', 'Developed by Ann, Bob']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await tester.tap(find.text('Ok'));
    await settle();
    _frame.close(true);
    await settle();
  });
}
