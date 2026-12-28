# wxoffice-mcp

**Not used any more since 2026-12-25:** wxoffice and the packages use the same
program in Dart, [`helper_mcp/`](../helper_mcp/README.md). This one stays until
that one has run on Windows and Linux. What is said here about use and behaviour
holds for both, and the tests here are those of both.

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
2. Once: the agent must know this program. The same dialog does it for Claude
   Desktop, Claude Code, ChatGPT, GitHub Copilot, Goose and Jan with a button; it
   runs this program:

```sh
wxoffice-mcp --status                      # which agents are here and know wxoffice
wxoffice-mcp --install claude-desktop      # or claude-code, chatgpt, copilot, goose, jan
wxoffice-mcp --uninstall claude-desktop
```

   Then the agent must be started again. Any other agent takes this program as an
   MCP server (stdio); the dialog shows its path, on macOS
   `wxoffice.app/Contents/MacOS/wxoffice-mcp`.

### Setting up agents (`setup.cpp`, the formats: `settings.cpp`)

| Agent | How |
| --- | --- |
| `claude-desktop` | `claude_desktop_config.json` in macOS `~/Library/Application Support/Claude`, Windows `%LOCALAPPDATA%\Claude-Data\claude_…` (installed as a package; older ones `%LOCALAPPDATA%\Packages\Claude_…\LocalCache\Roaming\Claude`) or `%APPDATA%\Claude`, the one used last, Linux `~/.config/Claude` |
| `claude-code` | `claude mcp add --scope user`, since Claude Code changes its settings all the time. If `claude` is not found, `--status` has the command to type. |
| `copilot` | `mcp-config.json` in `~/.copilot` (or `COPILOT_HOME`): for Copilot in VS Code and in the terminal |
| `chatgpt` | `config.toml` in `~/.codex` (or `CODEX_HOME`): the ChatGPT app for the desktop and Codex share it. ChatGPT in a browser cannot start a program. |
| `goose` | `config.yaml` in `~/.config/goose`, Windows `%APPDATA%\Block\goose\config` |
| `jan` | `mcp_config.json` in the data folder of Jan (`Jan/data`, or where the user has moved it) |

- The answer is JSON: `state` is `none`, `ready` or `other` (another program is
  entered, e.g. since wxoffice was moved; `--install` enters this one). After an
  error it is `{"error": code, "message": …}` and the exit code 1.
- The settings are of others and may hold passwords. Only the entry `wxoffice` is
  changed, all other characters stay; the file before is kept as
  `….before-wxoffice` with the same rights; the new one takes its place at once.
  A file that is not understood for certain (JSON with comments, servers written in
  another form of TOML or YAML) is not touched.
- Goose and Jan must have been started once: they make their settings then.
- It only makes the agent know wxoffice. What it may do is for the user to
  allow in wxoffice; there is no command for that here, since an agent could
  use it.
- It is never done by itself, only when the user presses the button.

## Build

```sh
cmake -S helper -B helper/build      # -DwxWidgets_CONFIG_EXECUTABLE=…/wx-config for another wxWidgets
cmake --build helper/build
python3 helper/test_helper.py helper/build/wxoffice-mcp
python3 helper/test_setup.py helper/build/wxoffice-mcp      # in a home folder made up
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

- wxoffice listens only while agents may work in a window, or as long as it runs
  if the user lets them make new documents (page "AI agents"). Port, process id and a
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
