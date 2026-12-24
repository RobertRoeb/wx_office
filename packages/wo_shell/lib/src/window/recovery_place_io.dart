// See recovery_place.dart: the folder for data of applications.

import 'dart:io';

import 'package:wx_dart/wx_dart.dart';

String? _folder() {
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

/// The file in [woRecoveryStore] with what wxoffice remembers.
const String woSettingsFile = '/settings.json';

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
