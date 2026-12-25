// The local connection to the helper program (helper_mcp/) that agents start. A
// browser cannot take connections.

export 'agent_server_io.dart' if (dart.library.js_interop) 'agent_server_web.dart';
