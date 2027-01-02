// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// See recovery_place.dart: the folder for data of applications.

import 'dart:io';

import 'package:wx_dart/wx_dart.dart';

// only in tests
String? _testFolder;

/// Keeps the data and the settings in [folder] in place of the folders of the
/// user. Only for tests, before anything is read or written.
void woUseTestFolder(String folder) => _testFolder = folder;

/// Lets go of the files that [woHoldInstance] keeps open: Windows deletes no
/// folder with such a file. Only for tests.
void woReleaseInstances() {
  for (final RandomAccessFile file in _held) {
    file.closeSync();
  }
  _held.clear();
}

String? _folder() {
  if (_testFolder != null) return _testFolder;
  final Map<String, String> env = Platform.environment;
  final String? home = env['HOME'];
  if (Platform.isWindows) {
    final String? data = env['LOCALAPPDATA'];
    return data == null || data.isEmpty ? null : '$data\\wxoffice';
  }
  if (Platform.isAndroid || home == null || home.isEmpty) {
    // the folder of the app itself ("/" while it is not known)
    final String own = wxGetStandardPaths().getConfigDir();
    return Platform.isAndroid && own.length > 1 ? own : null;
  }
  if (Platform.isMacOS || Platform.isIOS) return '$home/Library/Application Support/wxoffice';
  final String? data = env['XDG_DATA_HOME'];
  return data == null || !data.startsWith('/') ? '$home/.local/share/wxoffice' : '$data/wxoffice';
}

/// The folder in which wxoffice keeps its data on this computer; null in a
/// browser, or if it is not known.
String? woDataFolder() => _folder();

/// The store for backups, null if there is no place for them.
WxFileStore? woRecoveryStore() {
  final String? folder = _folder();
  return folder == null ? null : WxLocalFileStore(root: folder, name: 'wxoffice');
}

/// The folder for the settings: that of the data, on Linux one of its own as
/// usual there (`~/.config/wxoffice`). [environment] and [isLinux] are for
/// tests.
///
/// (`WxStandardPaths.getConfigDir` is not it: in wxDart Native it is the folder
/// for all users.)
String? woSettingsFolder({Map<String, String>? environment, bool? isLinux}) {
  if (_testFolder != null && environment == null) return _testFolder;
  if (!(isLinux ?? Platform.isLinux)) return _folder();
  final Map<String, String> env = environment ?? Platform.environment;
  final String config = env['XDG_CONFIG_HOME'] ?? '';
  if (config.startsWith('/')) return '$config/wxoffice';
  final String home = env['HOME'] ?? '';
  return home.isEmpty ? null : '$home/.config/wxoffice';
}

/// The store with [woSettingsFile], null if there is no place for it.
WxFileStore? woSettingsStore() {
  final String? folder = woSettingsFolder();
  return folder == null ? null : WxLocalFileStore(root: folder, name: 'wxoffice');
}

/// The file with what wxoffice remembers.
const String woSettingsFile = '/settings.json';

/// Where the settings were before 2026-12-28, null if that is the same place.
WxFileStoreFile? woPreviousSettings() {
  final WxFileStore? store = woRecoveryStore();
  return store == null || _folder() == woSettingsFolder() ? null : WxFileStoreFile(store, woSettingsFile);
}

/// Runs [action] while no other wxoffice changes the settings.
Future<void> woWithSettingsLock(Future<void> Function() action) async {
  RandomAccessFile? lock;
  try {
    final String folder = woSettingsFolder()!;
    await Directory(folder).create(recursive: true);
    lock = await File('$folder/settings.lock').open(mode: FileMode.append);
    await lock.lock(FileLock.blockingExclusive);
  } on FileSystemException {
    // some file systems have no locks
  }
  try {
    await action();
  } finally {
    await lock?.close();
  }
}

/// The path of [file] on this computer, null if it is not in a folder of it.
String? woLocalPath(WxFileStoreFile file) {
  final WxFileStore store = file.store;
  if (store is! WxLocalFileStore) return null;
  final String s = Platform.pathSeparator;
  final String root = store.getRoot();
  return '${root.endsWith(s) ? root.substring(0, root.length - 1) : root}${file.path.replaceAll('/', s)}';
}

/// The name of the user on this computer, empty if not known.
String woSystemUserName() {
  if (Platform.isAndroid || Platform.isIOS) return '';
  return Platform.environment[Platform.isWindows ? 'USERNAME' : 'USER'] ?? '';
}

/// Whether the browser deletes what was stored after a week without a visit:
/// there is none.
bool get woBrowserForgets => false;

/// The folder in [woRecoveryStore].
const String woRecoveryFolder = '/recovery';

File? _lockFile(String instance) {
  final String? folder = _folder();
  return folder == null ? null : File('$folder/recovery/$instance/running');
}

// open, and so locked, as long as this process runs
final List<RandomAccessFile> _held = <RandomAccessFile>[];

/// Marks [instance] as running until this process ends, however it does.
Future<void> woHoldInstance(String instance) async {
  final File file = _lockFile(instance)!;
  await file.parent.create(recursive: true);
  final RandomAccessFile open = await file.open(mode: FileMode.write);
  await open.lock();
  _held.add(open);
}

/// Whether [instance] (another one than this) still runs.
Future<bool> woInstanceRuns(String instance) async {
  final File? file = _lockFile(instance);
  if (file == null || !file.existsSync()) return false;
  final RandomAccessFile open = await file.open(mode: FileMode.append);
  try {
    await open.lock();
    return false;
  } on FileSystemException {
    return true;
  } finally {
    await open.close();
  }
}

/// Whether this browser tab shows its page again (after a reload or a crash):
/// true where there are no tabs.
bool get woTabCameBack => true;
