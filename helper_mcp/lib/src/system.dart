// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// What dart:io does not have, called in the C library or in Windows.

import 'dart:ffi';
import 'dart:io';

/// Whether a process with this [pid] runs (as this user).
bool processExists(int pid) {
  if (!Platform.isWindows) {
    final int Function(int, int) kill = DynamicLibrary.process()
        .lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('kill');
    return kill(pid, 0) == 0; // 0: no signal, only the check
  }
  final DynamicLibrary kernel = DynamicLibrary.open('kernel32.dll');
  final int Function(int, int, int) openProcess = kernel
      .lookupFunction<IntPtr Function(Uint32, Int32, Uint32), int Function(int, int, int)>('OpenProcess');
  final int Function(int, int) wait = kernel.lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>(
    'WaitForSingleObject',
  );
  final int Function(int) close = kernel.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  const int synchronize = 0x100000, timeout = 0x102;
  final int process = openProcess(synchronize, 0, pid);
  if (process == 0) return false;
  final bool runs = wait(process, 0) == timeout;
  close(process);
  return runs;
}

/// Calls [create], which makes new files, so that only the user can read them.
/// (On Windows the rights come from the folder.)
void withPrivateFiles(void Function() create) {
  if (Platform.isWindows) return create();
  final int Function(int) umask = DynamicLibrary.process().lookupFunction<Uint32 Function(Uint32), int Function(int)>(
    'umask',
  );
  final int before = umask(0x3f) & 0x1ff; // 077
  try {
    create();
  } finally {
    umask(before);
  }
}
