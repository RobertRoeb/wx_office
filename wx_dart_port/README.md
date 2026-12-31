# Choosing the wxDart port, from pub.dev or from the sources

The code of wxoffice always imports `package:wx_dart/wx_dart.dart`. On
pub.dev only wxDart Flutter has that name; wxDart Native and wxDart Web are
published as `wx_dart_native` and `wx_dart_web`. The packages here are named
`wx_dart` and export the published package of their port, so that a clone of
this repository builds without a checkout of wx_dart.

Without further settings the app uses wxDart Web from pub.dev. Choose the
port in `apps/office/` with

```sh
dart tool/port.dart native          # or web, flutter
dart tool/port.dart native --pub    # from pub.dev even if ../wx_dart exists
```

The script writes `pubspec_overrides.yaml` (not committed) in `apps/office/`
and in the packages that use wxDart (`wo_shell`, `wo_writer`, `wo_paint`,
`wo_draw`) and runs
`flutter pub get` there. If there is a checkout of wx_dart next to this repository,
it uses the sources there, so that a change in wxDart is in the next build;
otherwise it uses pub.dev:

| Port    | With `../wx_dart` (sources)          | Without, or `--pub` (pub.dev)  |
|---------|-----------------------------------------|-----------------------------------|
| Web     | `path: ../../../wx_dart/ports/web`      | `path: ../../wx_dart_port/web`    |
| Flutter | `path: ../../../wx_dart/ports/flutter`  | `^0.9.39` (no package needed)     |
| Native  | `path: ../../../wx_dart/ports/native`   | `path: ../../wx_dart_port/native` |

A checkout of wx_dart without the folder `ports/` has one `pubspec.yaml`, that
of wxDart Flutter, whose plugins (such as `flutter_angle`) wxDart Native does
not need. For such a checkout `port.dart native` makes a package of its own in
`build/native` here (not committed). It is a copy of the sources: run the
script again after a change in wxDart.

wxoffice needs wxDart 0.9.41 (`WxBitmap.updateRGBA`). Until it is on pub.dev the
paint program builds only with the sources of wxDart. When it uses something newer from the
sources of wxDart, raise the version in both `pubspec.yaml` files here as
soon as that version is on pub.dev (`port.dart` takes the version for wxDart
Flutter from `web/pubspec.yaml`).

## Building

In `apps/office/`, after choosing the port:

- Web: `./web_build.sh` (on Windows in Git Bash), result in `build/html`
- Flutter and Native: `flutter build linux`, `flutter build windows` or
  `flutter build macos`

Run `flutter clean` before going from Native to Flutter on macOS.

## The bridge library of wxDart Native

The package on pub.dev has no bridge library. Get `libwxdart.so` (Linux),
`libwxdart.dll` (Windows) or `libwxdart.dylib` (macOS) in the version of the
package from https://wxdesigner-software.com/downloads/ and copy it after the
build, on Linux after every build (the build empties the folder):

```sh
# Linux
cp libwxdart.so build/linux/x64/release/bundle/
cd build/linux/x64/release/bundle && ./wxoffice
# Windows
copy libwxdart.dll build\windows\x64\runner\Release
cd build\windows\x64\runner\Release
wxoffice.exe
# macOS
cp libwxdart.dylib build/macos/Build/Products/Release/wxoffice.app/Contents/Frameworks
```

wxDart opens `./libwxdart.so` or `./libwxdart.dll`, relative to the current
directory: start the program from the folder that holds the library, as above.

## Windows

Plugins of wxDart Flutter need Developer Mode (Flutter links them into the
build); wxDart Native and wxDart Web do not.
