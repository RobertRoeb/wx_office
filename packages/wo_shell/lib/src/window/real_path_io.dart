// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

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
