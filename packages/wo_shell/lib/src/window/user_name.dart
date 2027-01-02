// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The name of the user, for what they write into documents (comments).

import 'package:wo_core/wo_core.dart';

import 'recovery_place.dart';
import 'settings.dart';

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
  if (await woReadSetting('userName') case final String name) _name ??= name;
}

/// Sets the name of the user, also for later runs.
Future<void> woSetUserName(String name) async {
  final String trimmed = name.trim();
  if (trimmed.isEmpty || trimmed == woUserName) return;
  _name = trimmed;
  await woWriteSetting('userName', trimmed);
}

/// The initials of [name]: "Ada Lovelace" gives AL.
String woInitialsOf(String name) => <String>[
      for (final String word in name.split(RegExp(r'\s+')))
        if (word.isNotEmpty) String.fromCharCode(word.runes.first).toUpperCase(),
    ].join();
