// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// See agent_server.dart: not in a browser.

/// Whether agents can connect here.
bool get woAgentsPossible => false;

/// The program that an agent starts as its MCP server.
String get woAgentHelper => '';

/// Runs the helper program: there is none.
String? woRunAgentHelper(List<String> arguments) => null;

/// The folder for the files of agents if the user has chosen none.
String? woDefaultAgentFolder() => null;

/// Makes [path] a folder if there is none.
void woMakeFolder(String path) {}

/// See agent_server_io.dart.
class WoAgentServer {
  /// Never called.
  WoAgentServer(
      {required String folder,
      required Future<Map<String, Object?>?> Function(Map<String, Object?> message) handle,
      required void Function() onChanged});

  /// See agent_server_io.dart.
  static Future<bool> isRunning(String folder) async => false;

  /// The number of agents connected.
  int get connections => 0;

  /// See agent_server_io.dart.
  Future<void> start() async => throw UnsupportedError('no server in a browser');

  /// See agent_server_io.dart.
  void toolsChanged(List<Map<String, Object?>> tools) {}

  /// See agent_server_io.dart.
  void stop() {}
}
