// The commands for programs in a real main window: the document, the
// selection, files. Needs the Flutter port (see pdf_export_test.dart).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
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

typedef Json = Map<String, Object?>;

void main() {
  // (in real time: the timers of the window go on)
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a program edits the document in the window', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_program_');
    addTearDown(() => folder.deleteSync(recursive: true));

    // the plugins of the system are not there in a test
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final Directory outside = Directory.systemTemp.createTempSync('wo_outside_');
    addTearDown(() => outside.deleteSync(recursive: true));
    final WoGrant all = WoGrant(WoAccess.files, folders: <WoFolder>[(place: 'computer', path: folder.path)]);
    WoGrant grant = all;

    Future<WoCommandResult> run(String id, [Json json = const <String, Object?>{}]) =>
        frame.commands.call(id, json, grant: grant);
    Future<Json> call(String id, [Json json = const <String, Object?>{}]) async {
      final WoCommandResult result = await run(id, json);
      expect(result.isOk, isTrue, reason: '$id: ${result.message}');
      await tester.pump(const Duration(milliseconds: 500));
      return result.data;
    }

    WoDocument document() => frame.document.document;
    String id(int i) => document().paragraphs.elementAt(i).paraId!;

    await call('doc.info');
    await call('doc.insert_text', <String, Object?>{'paragraph': id(0), 'text': 'Title\nThe deep lake'});
    expect(document().text, 'Title\nThe deep lake');
    expect(frame.document.isModified, isTrue);

    // the commands of the ribbon work on the text selected by the program
    await call('doc.select', <String, Object?>{'paragraph': id(1), 'start': 4, 'end': 8});
    await call('format.bold');
    final Json formatting = await call('doc.formatting', <String, Object?>{'paragraph': id(1)});
    expect((formatting['text']! as List<Object?>).map((Object? p) => (p! as Json)['bold']), <bool>[false, true, false]);
    // the selection stays on its text
    await call('doc.insert_text', <String, Object?>{'paragraph': id(1), 'offset': 0, 'text': 'Look: '});
    expect((await call('doc.selection'))['anchor'], <String, Object?>{'paragraph': id(1), 'offset': 10});
    await call('edit.insert_text', <String, Object?>{'text': 'cold'});
    expect(document().text, 'Title\nLook: The cold lake');

    // what the user would be told or asked is an error
    expect((await run('table.style', <String, Object?>{'name': 'Table Grid'})).isOk, isFalse);
    for (final (String command, Json json) in <(String, Json)>[
      ('file.save_as', <String, Object?>{}),
      ('layout.margins', <String, Object?>{'name': 'custom'}),
      ('references.toc', <String, Object?>{'kind': 'custom'}),
    ]) {
      expect((await run(command, json)).error, WoCommandError.needsUser, reason: command);
    }
    expect((await run('file.print')).error, WoCommandError.notImplemented);
    expect((await run('references.toc_update', <String, Object?>{'what': 'all'})).isOk, isFalse);

    // files
    final String path = '${folder.path}/a.docx';
    expect((await run('file.save_to')).error, WoCommandError.invalidParameters);
    expect((await run('file.save_to', <String, Object?>{'path': 'a.docx'})).error, WoCommandError.invalidParameters);
    expect((await run('file.save_to', <String, Object?>{'path': path, 'place': 'moon'})).error, WoCommandError.notFound);
    await call('file.save_to', <String, Object?>{'path': '${folder.path}/a'});
    expect(WoDocument.read(File(path).readAsBytesSync()).text, document().text);
    expect((frame.document.isModified, frame.document.name), (false, 'a.docx'));
    await call('file.save_to', <String, Object?>{'path': path});
    File('${folder.path}/b.docx').writeAsStringSync('x');
    expect((await run('file.save_to', <String, Object?>{'path': '${folder.path}/b.docx'})).error, WoCommandError.failed);
    expect(File('${folder.path}/b.docx').readAsStringSync(), 'x');
    expect((await run('file.open_path', <String, Object?>{'path': '${folder.path}/c.docx'})).error, WoCommandError.notFound);
    expect((await run('file.open_path', <String, Object?>{'path': '${folder.path}/b.docx'})).error, WoCommandError.failed);
    await call('file.save_to', <String, Object?>{'path': '${folder.path}/b.docx', 'overwrite': true});

    // only in the folder, also through links and ..
    File('${outside.path}/o.docx').writeAsBytesSync(document().save());
    Link('${folder.path}/link').createSync(outside.path);
    Link('${folder.path}/l.docx').createSync('${outside.path}/o.docx');
    for (final String at in <String>[
      '${outside.path}/o.docx',
      '${folder.path}/link/o.docx',
      '${folder.path}/l.docx',
      '${folder.path}/../${outside.path.split('/').last}/o.docx',
      '${folder.path}x/o.docx',
      '${folder.path}/link/new/o.docx',
    ]) {
      for (final String command in <String>['file.open_path', 'file.save_to', 'file.export_pdf_to']) {
        // (l.docx.pdf would be a new file in the folder)
        if (command == 'file.export_pdf_to' && at.endsWith('/l.docx')) continue;
        expect((await run(command, <String, Object?>{'path': at, if (command != 'file.open_path') 'overwrite': true})).error,
            WoCommandError.notAllowed, reason: '$command $at');
      }
    }
    expect(outside.listSync(), hasLength(1));
    expect(((await call('file.folders'))['folders']! as List<Object?>).single,
        <String, Object?>{'place': 'computer', 'path': folder.path});

    // the levels below do nothing with files, and do not see where they are
    expect((await call('doc.info')).containsKey('location'), isTrue);
    grant = WoGrant.edit;
    expect((await call('doc.info')).containsKey('location'), isFalse);
    for (final WoCommand<Object> c in frame.commands.commandsFor(WoAccess.files)) {
      if (c.id.startsWith('file.')) expect((await run(c.id)).error, WoCommandError.notAllowed, reason: c.id);
    }
    grant = WoGrant.read;
    expect((await run('format.bold')).error, WoCommandError.notAllowed);
    expect(frame.commands.commandsFor(WoAccess.read).every((WoCommand<Object> c) => c.id.startsWith('doc.')), isTrue);
    await call('doc.read');
    grant = all;

    await call('file.export_pdf_to', <String, Object?>{'path': '${folder.path}/a.pdf'});
    expect(File('${folder.path}/a.pdf').readAsStringSync(encoding: latin1).startsWith('%PDF'), isTrue);

    // a document with changes that are not saved is not dropped
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(0)});
    // (wxDart Flutter has one window)
    expect((await run('file.open_path', <String, Object?>{'path': path})).error, WoCommandError.failed);
    await call('doc.undo');
    expect(frame.document.isModified, isFalse);

    // another document in this window: the ribbon shows its formatting
    await call('file.open_path', <String, Object?>{'path': path});
    expect((frame.document.name, document().text), ('a.docx', 'Title\nLook: The cold lake'));
    expect(frame.state.fontName, 'Calibri');
    // (its timers end with it)
    frame.close(true);
  });
}
