// Line and page breaks of paragraphs from the ribbon's command, and the
// formatting marks of the view. Needs the Flutter port (see
// pdf_export_test.dart).

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodCall, MethodChannel, PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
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

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('keep together, and formatting marks', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_marks_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));

    final WoHistory history = _frame.document.history;
    WoParagraphFormat format() => _frame.document.document.formats.paragraphFormat(_frame.document.document.paragraphs.first);
    void flow(String setting) => _frame.commands.executeById('para.flow', <String, Object?>{'setting': setting});

    expect(_frame.state.paragraphFlow, <String>{'widow_control'});
    flow('keep_with_next');
    flow('keep_lines');
    expect((format().keepWithNext, format().keepLines), (true, true));
    expect(_frame.state.paragraphFlow, <String>{'keep_with_next', 'keep_lines', 'widow_control'});
    flow('keep_with_next');
    flow('widow_control');
    expect(_frame.state.paragraphFlow, <String>{'keep_lines'});
    _frame.undo();
    expect(_frame.state.paragraphFlow, <String>{'keep_lines', 'widow_control'});
    expect(() => flow('nothing'), throwsA(isA<WoCommandException>()));

    // drawn with every kind of mark
    history.apply(WoInsertText(_frame.document.document.paragraphs.first, 0, 'a b\u00A0c\td\ne'));
    _frame.commands.executeById('insert.break', <String, Object?>{'kind': 'page'});
    _frame.commands.executeById('insert.break', <String, Object?>{'kind': 'section_next_page'});
    final int pages = _frame.state.pageCount;
    final int revision = history.document.paragraphs.length;
    _frame.commands.executeById('view.formatting_marks');
    expect(_frame.state.formattingMarks, isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect((_frame.state.pageCount, history.document.paragraphs.length), (pages, revision));
    // the shortcut, with the key as macOS and browsers report it
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.asterisk, platform: 'macos', physicalKey: PhysicalKeyboardKey.digit8);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_frame.state.formattingMarks, isFalse);

    history.markSaved();
    _frame.close(true);
  });
}
