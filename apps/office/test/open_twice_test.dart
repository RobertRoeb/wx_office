// A file that is open already is not opened a second time. Needs the Flutter port.

import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';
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

  test('paths of one file', () {
    WxFileStoreFile at(String path) => WxLocalFileStore.fileOf(path);
    final Directory folder = Directory.systemTemp.createTempSync('wo_paths_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final String path = (File('${folder.path}${Platform.pathSeparator}One.docx')..writeAsStringSync('1')).path;
    expect(woIsOneFile(at(path), at(path)), isTrue);
    expect(woIsOneFile(at(path), at(path.replaceAll('One', 'Two'))), isFalse);
    if (Platform.isWindows) {
      expect(woIsOneFile(at(path), at(path.toUpperCase().replaceAll(r'\', '/'))), isTrue);
    }
  });

  testWidgets('a file is opened once', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_twice_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    Future<void> settle() async {
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    WxFileStoreFile make(String name) {
      final WoDocument d = WoDocument.blank();
      d.apply(WoInsertText(d.paragraphs.first, 0, name));
      final File file = File('${folder.path}${Platform.pathSeparator}$name.docx')..writeAsBytesSync(d.save());
      return WxLocalFileStore.fileOf(file.path);
    }

    _App().run();
    await settle();
    final WxFileStoreFile one = make('one'), two = make('two');
    await woRecentFiles.add(two);
    await woRecentFiles.add(one);
    Future<void> open(WxFileStoreFile file) async {
      _frame.commands.executeById('file.open_recent', <String, Object?>{'path': woRecentFiles.files.firstWhere((WoRecentFile f) => f.name == file.name).path});
      await settle();
    }

    await open(one);
    final WoDocument shown = _frame.document.document;
    expect(shown.paragraphs.first.text, 'one');
    // with a change that is not saved: it stays, and nothing is asked
    _frame.document.history.apply(WoInsertText(shown.paragraphs.first, 0, 'changed '));
    await open(one);
    expect(identical(_frame.document.document, shown), isTrue);
    expect(shown.paragraphs.first.text, 'changed one');
    // (the start page asks the same)
    expect(await tester.runAsync(() => woShowOpenFile(one)), isTrue);
    expect(await tester.runAsync(() => woShowOpenFile(two)), isFalse);
    // another file is opened
    _frame.undo();
    await open(two);
    expect(_frame.document.document.paragraphs.first.text, 'two');
    expect(await tester.runAsync(() => woShowOpenFile(one)), isFalse);
    _frame.close(true);
  });
}
