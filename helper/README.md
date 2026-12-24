# wxoffice-mcp

The program that connects an AI agent (Claude Code, Claude Desktop, GitHub
Copilot, …) with wxoffice, written in C++ with wxWidgets (`base` and `net`).
The agent starts it and speaks MCP with it; it passes the calls on to the
wxoffice that is open:

```text
agent  --stdio (MCP)-->  wxoffice-mcp  --127.0.0.1-->  wxoffice (wxDart Native)
```

## Use

1. In wxoffice: File > AI agents, "Let AI agents work in this window", and what
   they may do. This is for one window and ends when it is closed; what they
   may do is remembered.
2. Once, in the agent: this program as an MCP server (stdio). The dialog shows
   its path, on macOS `wxoffice.app/Contents/MacOS/wxoffice-mcp`. In Claude Code:

```sh
claude mcp add wxoffice -- /Applications/WxOffice.app/Contents/MacOS/wxoffice-mcp
```

or, for agents with a configuration file:

```json
{"mcpServers": {"wxoffice": {"command": "/Applications/WxOffice.app/Contents/MacOS/wxoffice-mcp"}}}
```

## Build

```sh
cmake -S helper -B helper/build      # -DwxWidgets_CONFIG_EXECUTABLE=…/wx-config for another wxWidgets
cmake --build helper/build
python3 helper/test_helper.py helper/build/wxoffice-mcp
# for a test build of the app; the scripts in packaging/ do it for packages
cp helper/build/wxoffice-mcp apps/office/build/macos/Build/Products/Release/wxoffice.app/Contents/MacOS/
```

It must lie beside the program wxoffice.

## How it works

| Message | Answered by |
| --- | --- |
| `initialize`, `ping` | this program |
| `tools/list` | wxoffice; while it is not connected, the list of the last time (`agent-tools.json`) |
| `tools/call` | wxoffice; while it is not connected, an error that tells what the user has to do |

- wxoffice listens only while agents may work in a window. Port, process id and a
  new token are then in `agent-connection.json` in the folder of wxoffice (macOS
  `~/Library/Application Support/wxoffice`, Windows `%LOCALAPPDATA%\wxoffice`, Linux
  `~/.local/share/wxoffice`), readable for the user alone. The agent needs none of
  them. The first line to wxoffice is `{"token": …}`, its answer `ok`; then the
  lines of the agent are passed on as they are.
- It connects when wxoffice is there, also later and again, and then tells the
  agent `notifications/tools/list_changed`.
- What an agent may do is decided in wxoffice (`WoAgentLink`, `WoMcpTools`,
  `WoGrant`), not here.
- `--data DIR` takes another folder than that of wxoffice, for tests.
