// Saving into a file that another program has open (Windows refuses to replace it then).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wx_dart/wx_dart.dart';

void main() {
  late Directory folder;
  late File target;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('wo_locked_');
    target = File('${folder.path}/ä b.docx')..writeAsStringSync('the old contents');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> write(String text) =>
      WxLocalFileStore.fileOf(target.path).write(Uint8List.fromList(utf8.encode(text)));
  List<String> names() => <String>[for (final FileSystemEntity e in folder.listSync()) e.uri.pathSegments.last];

  // Runs [action] while a program has [file] open that lets others do [share]
  Future<void> held(File file, String share, Future<void> Function() action) async {
    final Process process = await Process.start('powershell', <String>[
      '-NoProfile', '-Command', //
      "\$f = [IO.File]::Open('${file.path.replaceAll('/', r'\')}', 'Open', 'Read', '$share'); 'open'; Start-Sleep 20",
    ]);
    await process.stdout.first;
    try {
      await action();
    } finally {
      process.kill();
      await process.exitCode;
    }
  }

  test('replaced, longer and shorter, nothing left beside it', () async {
    await write('longer than the old contents were');
    expect(target.readAsStringSync(), 'longer than the old contents were');
    await write('short');
    expect((target.readAsStringSync(), names().length), ('short', 1));
  });

  test('open in a program that lets others write', () async {
    for (final String share in <String>['ReadWrite', 'ReadWrite, Delete']) {
      await held(target, share, () => write('new $share'));
      expect((target.readAsStringSync(), names().length), ('new $share', 1));
    }
  }, skip: !Platform.isWindows);

  test('open in a program that lets go after a moment', () async {
    late Future<void> writing;
    await held(target, 'None', () async {
      writing = write('new');
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await writing;
    expect((target.readAsStringSync(), names().length), ('new', 1));
  }, skip: !Platform.isWindows);

  test('open in a program that lets nobody write: the file stays as it was', () async {
    await held(target, 'Read', () => expectLater(write('new'), throwsA(isA<FileSystemException>())));
    expect((target.readAsStringSync(), names().length), ('the old contents', 1));
  }, skip: !Platform.isWindows);
}
