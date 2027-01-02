// The combo boxes of the ribbon keep what was chosen in them while the command
// works. Needs the Flutter port (see pdf_export_test.dart).

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame _writer;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _writer = WxMainFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the font chosen for selected text', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_ribbon_combo_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));

    _writer.insertText('text');
    _writer.commands.executeById('edit.select_all');
    await tester.pump(const Duration(seconds: 1));
    expect(_writer.hasSelection, isTrue);
    // (the ids of the ribbon start at 6000)
    final WxComboBox font = <WxWindow?>[for (int id = 6000; id < 7000; id++) _writer.findWindow(id)]
        .whereType<WxComboBox>()
        .firstWhere((WxComboBox combo) => combo.getValue() == _writer.state.fontName);
    final String before = font.getValue();
    expect(before, isNot('Arial'));

    // what the combo box has whenever the ribbon was updated: the history tells
    // of the change before the ribbon knows the new font
    final List<String> values = <String>[];
    void listen() => values.add(font.getValue());
    _writer.commands.addStateListener(listen);
    void choose(String name) {
      font.setValue(name);
      font.processEvent(WxCommandEvent(wxGetComboboxEventType(), font.getId())..setEventObject(font));
    }

    choose('Arial');
    expect((_writer.state.fontName, font.getValue()), ('Arial', 'Arial'));
    expect(values, isNotEmpty);
    expect(values.toSet(), <String>{'Arial'}, reason: 'never the font before');
    await tester.pump(const Duration(milliseconds: 100));
    expect(font.getValue(), 'Arial');

    // what is no font: the one of the text again
    choose(' ');
    await tester.pump(const Duration(milliseconds: 100));
    expect(font.getValue(), 'Arial');

    // other changes are shown at once
    _writer.undo();
    expect(font.getValue(), before);

    // (nothing is drawn after this: wxDart Flutter still builds the text fields
    // of a window that was closed, which the test framework reports)
    _writer.commands.removeStateListener(listen);
    _writer.document.history.markSaved();
    _writer.close(true);
  });
}
