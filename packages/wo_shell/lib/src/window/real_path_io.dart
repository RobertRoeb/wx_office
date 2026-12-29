// See real_path.dart.

import 'dart:io';

/// The absolute [path] with its symbolic links followed; what does not exist
/// yet stays as it is.
String woRealPath(String path) {
  String existing = path;
  final List<String> rest = <String>[];
  while (true) {
    try {
      final String real = File(existing).resolveSymbolicLinksSync();
      return <String>[if (real != Platform.pathSeparator) real else '', ...rest.reversed].join(Platform.pathSeparator);
    } on FileSystemException {
      final String parent = File(existing).parent.path;
      if (parent == existing) return path;
      rest.add(existing.split(RegExp(Platform.isWindows ? r'[\\/]' : '/')).lastWhere((String s) => s.isNotEmpty));
      existing = parent;
    }
  }
}
