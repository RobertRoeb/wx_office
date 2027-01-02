// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// What wxoffice remembers between two runs: one JSON file with a value for
// every name.

import 'dart:convert';

import 'package:wx_dart/wx_dart.dart';

import 'recovery_place.dart';

/// Values that are kept in a JSON file, a value for every name: text, numbers,
/// bools, and lists and maps (with text as keys) of them.
///
/// Several instances of wxoffice and browser tabs share the file. A change
/// therefore reads it again and touches only its own name.
///
/// ```dart
/// await woSettings.write('userName', 'Ada');
/// final Object? name = await woSettings.read('userName');
/// await woSettings.update('starts', (Object? old) => (old is int ? old : 0) + 1);
/// ```
class WoSettings {
  /// Creates settings in [file] of [store]. As long as the file does not exist,
  /// the values come from [previous], which is deleted once they are
  /// written. [lock] keeps other instances from writing.
  WoSettings(
      {required WxFileStore? Function() store,
      required this.file,
      WxFileStoreFile? Function()? previous,
      Future<void> Function(Future<void> Function() action)? lock})
      : _store = store,
        _previous = previous,
        _lock = lock ?? ((Future<void> Function() action) => action());

  final WxFileStore? Function() _store;
  final WxFileStoreFile? Function()? _previous;
  final Future<void> Function(Future<void> Function() action) _lock;

  /// The path in the store.
  final String file;

  /// The value of [name], null if it was never set.
  Future<Object?> read(String name) async => (await _readAll())?[name];

  /// Sets [name] to [value], null removes it.
  Future<void> write(String name, Object? value) => update(name, (_) => value);

  /// Sets [name] to what [change] makes of its value (null if it was never set).
  /// Where nothing can be stored, nothing happens.
  Future<void> update(String name, Object? Function(Object? old) change) =>
      // one after the other
      _last = _last.then((_) => _update(name, change)).onError((Object _, StackTrace _) {});

  Future<void> _last = Future<void>.value();

  Future<void> _update(String name, Object? Function(Object? old) change) => _lock(() async {
        final Map<String, Object?>? all = await _readAll();
        // (not readable now: writing would lose the other values)
        if (all == null) return;
        final Object? value = change(all[name]);
        if (value == null) {
          all.remove(name);
        } else {
          all[name] = value;
        }
        await _store()!.write(file, utf8.encode(jsonEncode(all)));
        final WxFileStoreFile? previous = _previous?.call();
        if (previous != null && await _exists(previous.store, previous.path)) {
          await previous.store.delete(previous.path);
        }
      });

  // All values; null if there is a file that cannot be read now, or no store.
  Future<Map<String, Object?>?> _readAll() async {
    final WxFileStore? store = _store();
    if (store == null) return null;
    WxFileStoreFile from = WxFileStoreFile(store, file);
    if (!await _exists(store, file)) {
      final WxFileStoreFile? previous = _previous?.call();
      if (previous == null || !await _exists(previous.store, previous.path)) return <String, Object?>{};
      from = previous;
    }
    try {
      final Object? all = jsonDecode(utf8.decode(await from.read()));
      if (all is Map<String, Object?>) return all;
    } on FormatException {
      // damaged: start again
    } on Object {
      return null;
    }
    return <String, Object?>{};
  }

  static Future<bool> _exists(WxFileStore store, String path) async {
    try {
      return await store.exists(path);
    } on Object {
      // no folder yet
      return false;
    }
  }
}

/// The settings of this program.
final WoSettings woSettings = WoSettings(
    store: woSettingsStore, file: woSettingsFile, previous: woPreviousSettings, lock: woWithSettingsLock);

/// The value of the setting [name], null if it was never set.
Future<Object?> woReadSetting(String name) => woSettings.read(name);

/// Sets the setting [name] to [value], see [WoSettings]; where nothing can be
/// stored, nothing happens.
Future<void> woWriteSetting(String name, Object value) => woSettings.write(name, value);
