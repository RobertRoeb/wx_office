# WxOffice

A .docx word processor written with wxDart. To build it, clone this
repository and run (Flutter SDK needed):

```sh
cd apps/office
flutter pub get
./web_build.sh        # wxDart Web, result in build/html
```

wxDart Flutter and wxDart Native, the bridge library, Windows and Linux, and
working with the sources of wxDart: see [wx_dart_port/README.md](wx_dart_port/README.md).

Installers for Windows and macOS, .deb and .rpm: see [packaging/README.md](packaging/README.md).

The hyphenation patterns in `apps/office/lib/assets/hyphen` are a copy of
`packages/wo_hyphen/data`. When they change there, update the copy:
`cp packages/wo_hyphen/data/* apps/office/lib/assets/hyphen/`.

## Desktop versions

WxOffice runs in the browser and as a program for Windows, macOS and Linux.
Only the desktop versions let AI agents, such as Claude Code, work in your
documents and images (Model Context Protocol, MCP); see File > AI agents there.
There are no ready-made installers to download yet: build one with the scripts
in [packaging/](packaging/README.md).

## Licence

WxOffice as a whole is free software under the European Union Public Licence
(EUPL), version 1.2, see [LICENSE](LICENSE). That is the licence of these parts:

- `packages/wo_writer`
- `packages/wo_shell`
- `packages/wo_paint`
- `packages/wo_draw`
- `helper_mcp`

All other parts of this repository, such as the libraries `wo_docx`,
`wo_layout` and `wo_drawing`, are under the wxWindows Library Licence, version
3.1, see [LICENSE-wxWindows.txt](LICENSE-wxWindows.txt). The bundled fonts and
hyphenation patterns have their own licences, see the files next to them.

# Project Specification: Collaborative WYSIWYG Office Suite in wxDart

Develop the architecture and implementation of a cross-platform desktop word
processor in Dart using wxDart, in all three variants: wxDart Web, wxDart
Native and wxDart Flutter. 

After a working proof of concept, further applications are conceivable, such
as a presentation program, a painting program (with features between
Microsoft Paint and GIMP/Photoshop) or a drawing program (target formats SVG
and PDF).

The software suite must have:
* Uncomprising native look and feel on all desktop platforms
* Second-to-none user experience on the web including instant start-up
* Reduced functionality on mobile platforms while intuitively usable

The overall goals of the project are:

1. To demonstrate the capabilities of all variants of wxDart: first of all a
   fast web app with a native look; second, fully native desktop applications
   that blend seamlessly into each of the three desktop environments
   (Windows, macOS, Linux); and third, support for mobile devices, both
   natively on Android and iOS and on the web.
2. To extend the functionality of wxDart wherever current limitations or bugs
   of wxDart are found.
3. To create a useful office solution that is fully convincing in looks and
   usability, that enables team collaboration on documents, that exchanges
   data with Microsoft products smoothly and without loss.

Operation, feature set and general appearance shall be largely identical to
MS Office and to EuroOffice. This applies in particular to the ribbon control
as the central element of operation, including its menu and tab structure.

However, each window shows only one document. Through a File tab in the
ribbon, other documents, e.g. presentations or spreadsheets, can be created
as well.
