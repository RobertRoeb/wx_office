// What wxoffice remembers between two runs: one JSON file with a value for
// every name.

import 'dart:convert';

import 'package:wx_dart/wx_dart.dart';

import 'recovery_place.dart';

Future<Map<String, Object?>> _readAll() async {
  try {
    final Object? all = jsonDecode(utf8.decode(await woRecoveryStore()!.read(woSettingsFile)));
    return all is Map<String, Object?> ? all : <String, Object?>{};
  } on Object {
    // nothing was set
    return <String, Object?>{};
  }
}

/// The value of the setting [name], null if it was never set.
Future<Object?> woReadSetting(String name) async => (await _readAll())[name];

/// Sets the setting [name] to [value] (text, a number or a bool); where
/// nothing can be stored, nothing happens.
Future<void> woWriteSetting(String name, Object value) async {
  final WxFileStore? store = woRecoveryStore();
  if (store == null) return;
  final Map<String, Object?> all = await _readAll();
  all[name] = value;
  try {
    await store.write(woSettingsFile, utf8.encode(jsonEncode(all)));
  } on Object {
    // for this run only
  }
}
