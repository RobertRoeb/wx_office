// The name of the user, for what they write into documents (comments).

import 'dart:convert';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import 'recovery_place.dart';

String? _name;
bool _read = false;

/// The name of the user as last given to [woSetUserName], else the name on this
/// computer or "Author". Complete once [woLoadUserName] is.
String get woUserName {
  final String? name = _name;
  if (name != null && name.isNotEmpty) return name;
  final String system = woSystemUserName();
  return system.isEmpty ? woTr('Author') : system;
}

/// Reads the name that was set in an earlier run.
Future<void> woLoadUserName() async {
  if (_read) return;
  _read = true;
  try {
    final Object? all = jsonDecode(utf8.decode(await woRecoveryStore()!.read(woSettingsFile)));
    if (all case {'userName': final String name}) _name ??= name;
  } on Object {
    // nothing was set
  }
}

/// Sets the name of the user, also for later runs.
Future<void> woSetUserName(String name) async {
  final String trimmed = name.trim();
  if (trimmed.isEmpty || trimmed == woUserName) return;
  _name = trimmed;
  final WxFileStore? store = woRecoveryStore();
  if (store == null) return;
  Map<String, Object?> all = <String, Object?>{};
  try {
    all = jsonDecode(utf8.decode(await store.read(woSettingsFile))) as Map<String, Object?>;
  } on Object {
    // the first setting
  }
  all['userName'] = trimmed;
  try {
    await store.write(woSettingsFile, utf8.encode(jsonEncode(all)));
  } on Object {
    // for this run only
  }
}

/// The initials of [name]: "Ada Lovelace" gives AL.
String woInitialsOf(String name) => <String>[
      for (final String word in name.split(RegExp(r'\s+')))
        if (word.isNotEmpty) String.fromCharCode(word.runes.first).toUpperCase(),
    ].join();
