// Run by flutter test around every file here: settings, backups and the address
// for agents are kept in a folder of the test, not in that of the user.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_shell/src/window/recovery_place_io.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // (not made here: when none of the tests in the file runs, nothing deletes it)
  final Directory folder = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}wo_test_data_${pid}_${DateTime.now().microsecondsSinceEpoch}');
  woUseTestFolder(folder.path);
  // (nothing asynchronous: timers of the last window would go on meanwhile)
  tearDownAll(() {
    woReleaseInstances();
    if (!folder.existsSync()) return;
    try {
      folder.deleteSync(recursive: true);
    } on FileSystemException {
      // a window still writes there: it stays in the folder for temporary files
    }
  });
  await testMain();
}
