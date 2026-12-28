# wxoffice-mcp in Dart

The program that connects an AI agent with wxoffice, in pure Dart without packages.
wxoffice and the packages use it since 2026-12-25 (decided by the user); before,
it was the C++ program in [`helper/`](../helper/README.md), where use, behaviour
and the agents are described: they are the same.

| File | Content |
| --- | --- |
| `bin/wxoffice_mcp.dart` | the commands |
| `lib/src/connection.dart` | between the agent and wxoffice |
| `lib/src/setup.dart` | the agents, their files, reading and writing them |
| `lib/src/settings.dart` | the entry in JSON, TOML and YAML |
| `lib/src/system.dart` | what `dart:io` lacks: whether a process runs, rights of a new file (FFI) |

## Build

```sh
cd helper_mcp && mkdir -p build
dart compile exe bin/wxoffice_mcp.dart -o build/wxoffice-mcp
python3 ../helper/test_helper.py build/wxoffice-mcp      # (shared with the C++ program)
python3 ../helper/test_setup.py build/wxoffice-mcp       # macOS, Linux
python ../helper/test_setup_windows.py build/wxoffice-mcp.exe
```

It must be compiled: with `dart run` the program that is entered in the settings
of an agent would be `dart`.

## Compared

macOS on Apple silicon, Dart 3.14.2, wxWidgets 3.3.2 linked statically, 2026-12-25.

| | C++ and wxWidgets | Dart |
| --- | --- | --- |
| Lines of code (without empty lines and comments) | 1395 | about 890 |
| of these: connection / setup / formats | 357 / 332 / 662 | 174 / 250 / 397 |
| Size of the program | 4.6 MB (stripped 4.1) | 6.2 MB (stripped 5.8) |
| Building all of it | 2.2 s, wxWidgets must be built before | 0.8 s |
| First answer to the agent (median of 40) | 44 ms | 16 ms |
| `--status` (median of 40) | 53 ms | 26 ms |
| A small call through to wxoffice and back | 0.07 ms | 0.07 ms |
| 3 MB there and back | 132 ms | 25 ms |
| Memory, after calls of 3 MB | 28 MB, 45 MB | 17 MB, 69 MB |

Easier in Dart: JSON is in the library (only the places of the members are looked
up here), `await` instead of a thread, events and socket flags, regular
expressions, no conversions between kinds of strings and paths.

Easier in C++: rights of files and processes (Dart needs FFI for them), and
signing for macOS, see below.

Differences: broken TOML is refused more often here; a file with nothing but a
byte order mark counts as empty. Compared with some 1600 randomly damaged
settings files; those in JSON gave the same results to the letter.

## In packages

The scripts in `packaging/` compile it and put it beside the program wxoffice.

- macOS: signed with the hardened runtime, as notarization wants it, it is
  killed at its start (`Code Signature Invalid`) unless it has the entitlement
  `com.apple.security.cs.allow-unsigned-executable-memory` (`allow-jit` is not
  enough): `packaging/macos/wxoffice-mcp.entitlements`. Tried with an ad hoc
  signature, not with a Developer ID or notarization.
- It must not be stripped.
- It needs the macOS that the Dart SDK asks for (14 with Dart 3.14), wxoffice itself
  runs on older ones (12); there agents cannot connect.
- Not tried on Windows and Linux.

For a test build of the app:

```sh
cp helper_mcp/build/wxoffice-mcp apps/office/build/macos/Build/Products/Release/wxoffice.app/Contents/MacOS/
```
