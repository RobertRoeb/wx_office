// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The local connection to the helper program (helper_mcp/) that agents start. A
// browser cannot take connections.

export 'agent_server_io.dart' if (dart.library.js_interop) 'agent_server_web.dart';
