// Backups of unsaved documents. Needs the Flutter port (see
// pdf_export_test.dart). The backups are made in the folder of the user, in
// that of this run, and deleted.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/src/window/recovery_place_io.dart';
import 'package:wo_writer/src/window/document_session.dart';

void main() {
  final Directory folder = Directory('${(woRecoveryStore()! as dynamic).getRoot()}$woRecoveryFolder');
  Set<String> files() => <String>{
        if (folder.existsSync())
          for (final FileSystemEntity e in folder.listSync(recursive: true))
            if (e is File) e.path,
      };

  test('written while there are changes, gone when saved, undone or closed', () async {
    final Set<String> before = files();
    List<String> own(String end) => files().difference(before).where((String p) => p.endsWith(end)).toList();
    final WoDocumentSession session = WoDocumentSession.newEmpty();
    expect(await session.backup.write(), isFalse, reason: 'nothing to back up');
    session.history.apply(WoInsertText(session.document.paragraphs.first, 0, 'text'));
    expect(await session.backup.write(), isTrue);
    final WoDocument read = WoDocument.read(File(own('.data').single).readAsBytesSync());
    expect(read.text, 'text');
    expect(File(own('.json').single).readAsStringSync(), contains('"name":"${session.name}"'));
    // another instance sees that this one runs
    final String instance = File(own('running').single).parent.path.split(RegExp(r'[\\/]')).last;
    final File probe = File('${Directory.systemTemp.path}/wo_probe_$pid.dart')..writeAsStringSync('''
import 'dart:io';
void main(List<String> a) {
  final RandomAccessFile f = File(a.first).openSync(mode: FileMode.append);
  try { f.lockSync(); print('free'); } on FileSystemException { print('runs'); }
}''');
    addTearDown(probe.deleteSync);
    final ProcessResult result = await Process.run(
        'dart', <String>[probe.path, '${folder.path}/$instance/running'],
        runInShell: Platform.isWindows); // (dart.bat)
    expect((result.stdout as String).trim(), 'runs');

    session.history.undo();
    session.backup.changed();
    await pumpEventQueue(times: 200);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(own('.data'), isEmpty);
    session.history.redo();
    expect(await session.backup.write(), isTrue);
    session.backup.end();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(own('.data'), isEmpty);
    expect(own('.json'), isEmpty);
    // (Windows deletes no folder with a file that is open)
    if (!Platform.isWindows) Directory('${folder.path}/$instance').deleteSync(recursive: true);
  });

  test('a recovered document is modified and has a new name', () {
    final WoDocumentSession session = WoDocumentSession.recovered(WoDocument.blank(), 'a (recovered).docx');
    expect((session.name, session.fileName, session.isModified, session.file),
        ('a (recovered).docx', 'a (recovered).docx', true, null));
    session.history.markSaved();
    expect(session.isModified, isFalse);
  });
}
