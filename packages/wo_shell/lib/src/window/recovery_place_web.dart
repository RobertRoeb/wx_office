// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// See recovery_place.dart: the storage of the browser, and Web Locks, which
// the browser releases when a tab goes, however it does.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:wx_dart/wx_dart.dart';

@JS('navigator')
external JSObject get _navigator;

@JS('matchMedia')
external JSObject _matchMedia(String query);

@JS('performance')
external JSObject get _performance;

extension type _Locks._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> request(String name, JSFunction callback);
  external JSPromise<_LockState> query();
}

extension type _LockState._(JSObject _) implements JSObject {
  external JSArray<_Lock> get held;
}

extension type _Lock._(JSObject _) implements JSObject {
  external String get name;
}

_Locks? get _locks => _navigator['locks'] as _Locks?;

/// See recovery_place_io.dart.
String? woDataFolder() => null;

/// The store for backups, null if there is no place for them.
WxFileStore? woRecoveryStore() {
  final WxFileStore store = WxBrowserFileStore(persist: false);
  // without locks nobody knows whether a backup is in use
  return store.isAvailable() && _locks != null ? store : null;
}

/// The store with [woSettingsFile], null if there is no place for it.
WxFileStore? woSettingsStore() => woRecoveryStore();

/// See recovery_place_io.dart: they were always here.
WxFileStoreFile? woPreviousSettings() => null;

/// Runs [action] while no other tab changes the settings.
Future<void> woWithSettingsLock(Future<void> Function() action) {
  final _Locks? locks = _locks;
  if (locks == null) return action();
  final Completer<void> done = Completer<void>();
  JSPromise<JSAny?> run(JSAny? lock) {
    final Future<void> running = action();
    done.complete(running);
    return running.then<JSAny?>((_) => null, onError: (Object _) => null).toJS;
  }

  locks.request('wxoffice-settings', run.toJS);
  return done.future;
}

/// The path of a file on this computer: a browser does not tell.
String? woLocalPath(WxFileStoreFile file) => null;

/// The file in [woSettingsStore] with what wxoffice remembers (hidden in file
/// dialogs).
const String woSettingsFile = '/.wxoffice-settings.json';

/// The name of the user on this computer: a browser does not tell.
String woSystemUserName() => '';

/// Whether this browser deletes what a web site has stored when the user has
/// not visited it for a week: Safari and, on iPhone and iPad, all browsers
/// (they are built on it), but not for a web site installed as an app.
bool get woBrowserForgets {
  final String vendor = (_navigator['vendor'] as JSString?)?.toDart ?? '';
  return vendor.startsWith('Apple') &&
      !((_matchMedia('(display-mode: standalone)')['matches'] as JSBoolean?)?.toDart ?? false);
}

/// The folder in [woRecoveryStore] (hidden in file dialogs).
const String woRecoveryFolder = '/.wxoffice-recovery';

String _lockName(String instance) => 'wxoffice-instance-$instance';

/// Marks [instance] as running until this tab goes.
Future<void> woHoldInstance(String instance) {
  final Completer<void> held = Completer<void>();
  JSPromise<JSAny?> keep(JSAny? lock) {
    held.complete();
    // never completes: the lock stays
    return Completer<JSAny?>().future.toJS;
  }

  _locks!.request(_lockName(instance), keep.toJS);
  return held.future;
}

/// Whether [instance] still runs in a tab.
Future<bool> woInstanceRuns(String instance) async {
  final _LockState state = await _locks!.query().toDart;
  return state.held.toDart.any((_Lock lock) => lock.name == _lockName(instance));
}

/// Whether this browser tab shows its page again (after a reload or a crash).
bool get woTabCameBack {
  final JSArray<JSObject> entries =
      _performance.callMethod<JSArray<JSObject>>('getEntriesByType'.toJS, 'navigation'.toJS);
  if (entries.toDart.isEmpty) return false;
  final String type = (entries.toDart.first['type'] as JSString?)?.toDart ?? '';
  return type == 'reload' || type == 'back_forward';
}
