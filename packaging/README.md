# Installers and packages of WxOffice

Each script builds the app with wxDart Native, adds the bridge library and
writes the package to `apps/office/build/packages/`. Run it on the system it
is for; the version comes from `apps/office/pubspec.yaml`.

| System                 | Script                                 | Needs                          | Result                                      |
|------------------------|----------------------------------------|--------------------------------|---------------------------------------------|
| macOS                  | `packaging/macos/build_pkg.sh`         | Xcode                          | `wxoffice-<version>-macos-<arch>.pkg`       |
| Windows                | `packaging\windows\build_installer.ps1` | Visual Studio, Inno Setup 6.3 or 7 | `wxoffice-<version>-windows-x64-setup.exe`  |
| Debian, Ubuntu, …      | `packaging/linux/build_deb.sh`         | `dpkg-dev`                     | `wxoffice_<version>-<build>_<arch>.deb`     |
| Fedora, openSUSE, …    | `packaging/linux/build_rpm.sh`         | `rpm-build`                    | `wxoffice-<version>-<build>.<arch>.rpm`     |

`--no-build` (Windows: `-NoBuild`) packages the last release build; it must
be one of wxDart Native. The bridge library is taken from `../wx_bridge/`
next to this repository; `WXDART_LIB` (Windows: `-WxDartLib`) names another
one. On macOS and Linux the wxDart port chosen before is chosen again after
the build; on Windows it stays wxDart Native.

The program for AI agents (`helper_mcp/README.md`) is compiled by the scripts,
also with `--no-build`; `WXOFFICE_MCP` (Windows: `-WxOfficeMcp`) names another
one. It must not be stripped: a compiled Dart program does not run then. On
macOS it is signed with an entitlement of its own (`wxoffice-mcp.entitlements`).

## macOS

Libraries of MacPorts or Homebrew that the bridge library uses are copied
into the app. The package asks for the newest macOS version that one of the
libraries needs. The ones of MacPorts are made for the macOS they were
installed on, so for older systems build wxWidgets without them:

```sh
configure --with-expat=builtin --with-zlib=builtin --with-regex=builtin --with-macosx-version-min=12.0 …
```

Then rebuild the bridge library.

Without a certificate the package is not signed. After a download, macOS
refuses to open it; the user can allow it in System Settings, Privacy &
Security. With the certificates of an Apple developer account:

```sh
SIGN_APP="Developer ID Application: …" SIGN_PKG="Developer ID Installer: …" \
NOTARY_PROFILE=wxoffice packaging/macos/build_pkg.sh
```

`xcrun notarytool store-credentials wxoffice` makes the profile once.

## Windows

```bat
powershell -ExecutionPolicy Bypass -File packaging\windows\build_installer.ps1
```

The installer (`wxoffice.iss`) installs for the user alone, or for all users
if chosen, in English or German. The script adds the runtime of Visual C++
and the libraries of MinGW that `libwxdart.dll` needs. The installer is not
signed, so Windows SmartScreen warns about it.

## Linux

The bridge library must be linked with the static libraries of wxWidgets;
the script stops if it needs anything that is not from the distribution. The
packages it depends on are found from the linked libraries, so build on the
oldest distribution that shall be supported. `MAINTAINER="Name <address>"`
sets the maintainer of the .deb.

```sh
sudo apt install ./wxoffice_0.0.1-1_amd64.deb
sudo dnf install ./wxoffice-0.0.1-1.x86_64.rpm
```

`/usr/bin/wxoffice` changes to `/usr/lib/wxoffice` before the start, because
wxDart Native opens `./libwxdart.so`. No package registers `.docx` yet: the
app does not open a file given on the command line.

## Tested

macOS (2026-12-23): package built, unpacked and the app started from it; not
installed with the Installer, signing and notarizing not tried. Linux: only
with stand-ins for `dpkg-deb`, `rpmbuild` and the program. Windows: not run.

With the program for AI agents in Dart (2026-12-25): macOS package built and
unpacked, the program in it passes its tests, also signed ad hoc with the
hardened runtime; Linux only the tree of files, with stand-ins; Windows not run.

Windows 11 (2026-12-30), Inno Setup 7.1, with `-NoBuild`: installer built,
installed silently for the user alone, the app started without MinGW in PATH,
installed again over it, and uninstalled without leaving files. Not tried: the
pages of the installer, "for all users", a PC without Visual Studio.
