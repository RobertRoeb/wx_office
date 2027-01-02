// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// wxoffice-mcp: connects an AI agent with wxoffice, see README.md.

import 'dart:io';

import 'package:helper_mcp/src/connection.dart';
import 'package:helper_mcp/src/setup.dart';

const String _usage = '''
wxoffice-mcp connects an AI agent with WxOffice. It is started by the agent
as an MCP server (stdio), see File > AI agents in WxOffice.

  --status            shows which agents are here and know WxOffice
  --install AGENT     lets AGENT know WxOffice: claude-desktop, claude-code,
                      chatgpt, copilot, goose, jan
  --uninstall AGENT   takes that back''';

Future<void> main(List<String> arguments) async {
  final int code;
  switch (arguments) {
    case []:
      code = await Connection(dataFolder()).run();
    case ['--data', final String folder]: // for tests
      code = await Connection(folder).run();
    case ['--status']:
      code = await showStatus();
    case ['--install', final String agent]:
      code = await changeAgent(agent, install: true);
    case ['--uninstall', final String agent]:
      code = await changeAgent(agent, install: false);
    default:
      stderr.writeln(_usage);
      code = 255;
  }
  await stdout.flush();
  exit(code);
}
