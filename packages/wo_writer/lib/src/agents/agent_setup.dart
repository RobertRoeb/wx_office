// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The agents on this computer, and entering wxoffice in their settings.

import 'dart:convert';

import 'package:wo_core/wo_core.dart';

import 'agent_server.dart';

/// Whether an agent knows the helper program of wxoffice.
enum WoAgentSetupState {
  /// It does not.
  none,

  /// It does.
  ready,

  /// It knows one at another place, e.g. since wxoffice was moved.
  other,
}

/// An AI program that can work with wxoffice, such as Claude Desktop, as the
/// helper program sees it (`wxoffice-mcp --status`).
class WoAgentProgram {
  /// Creates one from the [json] of the helper program.
  WoAgentProgram.fromJson(Map<String, Object?> json)
      : id = json['id'] as String? ?? '',
        name = json['name'] as String? ?? '',
        isFound = json['found'] == true,
        state = WoAgentSetupState.values.asNameMap()[json['state']] ?? WoAgentSetupState.none,
        command = json['command'] as String?,
        error = json['error'] == null ? null : WoAgentSetupError.fromJson(json);

  /// Its name for the helper program, `claude-desktop`.
  final String id;

  /// Its name for the user.
  final String name;

  /// Whether it is on this computer.
  final bool isFound;

  /// Whether it knows wxoffice.
  final WoAgentSetupState state;

  /// What the user has to type in a terminal, if it cannot be set up from here.
  final String? command;

  /// Why its settings cannot be read.
  final WoAgentSetupError? error;
}

/// Why an agent was not set up.
class WoAgentSetupError implements Exception {
  /// Creates an error. [code] is one of the helper program, [message] what it says.
  const WoAgentSetupError(this.code, [this.message = '']);

  /// Creates one from the answer of the helper program.
  WoAgentSetupError.fromJson(Map<String, Object?> json)
      : this(json['error'] as String? ?? '', json['message'] as String? ?? '');

  /// The code, `not_understood`.
  final String code;

  /// The words of the helper program.
  final String message;

  /// For the user.
  @override
  String toString() => switch (code) {
        'no_helper' => woTr('The program wxoffice-mcp is missing beside WxOffice.'),
        'not_installed' => woTr('Install WxOffice first, e.g. in the folder Applications.'),
        'not_understood' => woTr('The settings of the agent are not understood. They were not changed.'),
        'not_started' => woTr('Start the agent once first, then set it up here.'),
        'other_entry' => woTr('The agent has another server with the name wxoffice. It was not changed.'),
        'changed' => woTr('The agent has just changed its settings. Try it again.'),
        'not_readable' || 'not_writable' => woTr('The settings of the agent cannot be changed.'),
        _ => message.isEmpty ? woTr('This did not work.') : message,
      };
}

/// The agents that the helper program knows, also those that are not on this
/// computer. Throws a [WoAgentSetupError].
List<WoAgentProgram> woAgentPrograms() {
  final Object? agents = _run(<String>['--status'])['agents'];
  return <WoAgentProgram>[
    if (agents is List<Object?>)
      for (final Object? agent in agents)
        if (agent is Map<String, Object?>) WoAgentProgram.fromJson(agent),
  ];
}

/// Enters wxoffice in the settings of the agent [id], or takes it out if [install]
/// is false. Throws a [WoAgentSetupError].
///
/// This only lets the agent know wxoffice. Whether it may work in a window is
/// decided by the user there (`WoAgentLink`).
WoAgentProgram woSetUpAgent(String id, {bool install = true}) =>
    WoAgentProgram.fromJson(_run(<String>[if (install) '--install' else '--uninstall', id]));

Map<String, Object?> _run(List<String> arguments) {
  final String? text = woRunAgentHelper(arguments);
  if (text == null) throw const WoAgentSetupError('no_helper');
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const WoAgentSetupError('');
  }
  if (json is! Map<String, Object?>) throw const WoAgentSetupError('');
  if (json['error'] != null && json['id'] == null) throw WoAgentSetupError.fromJson(json);
  return json;
}
