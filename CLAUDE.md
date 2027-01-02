# CLAUDE.md

A WYSIWYG word processor for .docx files, written in Dart with wxDart, in
the style of Euro Office (ribbon UI, one document per window). It is also
the test bed for wxDart: missing features and bugs found here are fixed in
wxDart itself, in all three ports.

- Design and principles: [docs/DESIGN.md](docs/DESIGN.md) — read before changing the architecture
- Main window and ribbon (tabs, groups, controls): [docs/RIBBON.md](docs/RIBBON.md)
- Milestones and current status: [docs/ROADMAP.md](docs/ROADMAP.md) — read at the start of a session, update at the end
- wxDart is developed in `../wx_dart` next to this repository; its rules (what may be changed, who commits): [../wx_dart/CLAUDE.md](../wx_dart/CLAUDE.md)
- wxDart conventions: [../wx_dart/AGENTS.md](../wx_dart/AGENTS.md); choosing the port, from the sources or from pub.dev: [wx_dart_port/README.md](wx_dart_port/README.md)

## Layout of the repository

- `analysis_options.yaml` — shared by all packages and the app (strict-casts, strict-inference, strict-raw-types)
- `packages/wo_core/` — command layer (`WoCommand`, `WoCommandRegistry`, `WoShortcut`) and `woTr()` (pure Dart, no UI)
- `packages/wo_automation/` — the commands for programs (MCP server, scripts): read and change a document by paragraph ids and offsets, `woDocumentCommands`; `WoAgent`, `WoAgentChat` and the stand-in `WoDemoAgent` of the chat (`WoAgentSession`, `WxAgentPanel` and on phones `WxAgentFrame` of `wo_writer`) (pure Dart, no UI). `lib/image.dart`, `lib/drawing.dart`: the same for images (`image.…`) and drawings (`drawing.…`). The commands on files are in `wo_writer` (`commands/program_commands.dart`) and `wo_paint`, `wo_draw` (`program_commands.dart`), what they share in `wo_shell` (`window/program_files.dart`)
- `helper_mcp/` — `wxoffice-mcp` (pure Dart), which AI agents start as their MCP server; it connects to the `WoAgentLink` of `wo_writer` (`agents/`), whose tools are `WoMcpTools` of `wo_automation`. Build and test: `helper_mcp/README.md`
- `helper/` — the same program in C++ with wxWidgets, not used any more; it stays until the Dart one has run on Windows and Linux. The tests in it (`test_helper.py`, `test_setup.py`) and the description of the behaviour (`README.md`) are those of the Dart program
- `packages/wo_docx/` — document model, DOCX reading/writing (pure Dart, no UI); shapes of Word as SVG (`WoShape`)
- `packages/wo_fonts/` — shared font metrics and the tool that extracts them
- `packages/wo_hyphen/` — hyphenation (Liang) and the pattern files of hyph-utf8 in `data/` (pure Dart)
- `packages/wo_layout/` — deterministic layout engine in twips (pure Dart, no UI)
- `packages/wo_image/` — model of the paint program: `WoImage` (RGBA pixels, PNG via package:image), edits (`WoDrawLine`, `WoDrawPolygon`, `WoEditGroup`, …), filters (`WoImageFilter`), selections of any shape (`WoImageMask`) and `WoImageHistory` (undo, modified) (pure Dart, no UI)
- `packages/wo_drawing/` — model of the drawing program: `WoDrawing` (the tree of an SVG file; unknown elements are kept), what is painted (`WoDrawingItem`), hit testing, edits (`WoTransformElements`, `WoSetStyle`, `WoGroupElements`, `WoSetGradient`, …) and `WoDrawingHistory` (undo, preview, modified) (pure Dart, no UI)
- `packages/wo_shell/` — the user interface shared by the apps (wxDart): ribbon as data
  (`ribbon_spec.dart`) built by `WxMainRibbon`, icon access (`art/art.dart`; `icons.g.dart`
  is generated from `art/` by `dart run tool/gen_icons.dart` in this package),
  `WoWindowModel`, `woSetMacMenuBar` (the menu bar on macOS in wxDart Native, for every frame), `WxColourDialog` (`colour/`, to be moved into wxDart), the start page (`WxStartFrame`, `WxWelcomePanel`, `WxFileDropField`) with the programs
  registered in `woAppKinds` and the pages added in `woStartPages`, `WxBundledResources` (fonts and patterns loaded on demand),
  `WxPathPainter` (draws the shapes of a `WoDrawing`, for `wo_writer` and `wo_draw`)
- `packages/wo_writer/` — the word processor (wxDart, no document logic): `WxMainFrame`
  (`main_frame.dart`, one document at a time), `commands/` (all commands of the main window,
  `WoEditorState`, the edits of the UI in `text_edits.dart`), `ribbon/ribbon_content.dart`
  (its ribbon), `view/` (`WxDocumentView`, the pages; `WxPagePainter`, draws a page on the screen and for the PDF), `export/` (`woExportPdf`), `window/` (status bar, `WxProgressPanel`, `WoDocumentSession`)
- `packages/wo_paint/` — the paint program (wxDart): `WxPaintFrame` (window, backstage, files,
  `WoImageSession`), `WxPaintView` (draws with the mouse, preview of filters), `WxFilterPanel`, commands and ribbon, `WoPaintState`.
  The app registers the programs in `woAppKinds` of wo_shell (start page; the writer's New page
  offers the other programs, except in the single-window model)
- `packages/wo_draw/` — the drawing program (wxDart): `WxDrawFrame` (window, backstage, files,
  `WoDrawingSession`; also the editor of a drawing in a document, `woEditDrawing` of wo_shell), `WxDrawView` (selects, moves, resizes, turns and draws with the mouse), `WxDrawingPainter`
  (draws the items of a `WoDrawing`, measures its texts), `WxGradientDialog`, `woExportDrawingPdf` (`pdf_export.dart`), commands and ribbon (`draw_commands.dart`), `WoDrawState`
- `apps/office/` — the one program (`lib/main.dart`, `WxOfficeApp`) with the platform folders;
  `lib/assets/` (bundled fonts with licences; `hyphen` is a copy of `packages/wo_hyphen/data`,
  see its README.md); `web_html/`, `web_build.sh` — page and build script of wxDart Web;
  `lib/paint_loader.dart`, `lib/draw_loader.dart` — wo_paint and wo_draw as deferred libraries in wxDart Web (each its own `.part.js`; the
  query `?app=paint` starts with an image, `?app=draw` with a drawing, `?app=writer` with a document, none with the start page), imported directly elsewhere;
  `tool/port.dart` — chooses the port for the app and the packages that use wxDart: the
  sources in `../wx_dart/ports` if they are there, otherwise pub.dev
- `wx_dart_port/native`, `wx_dart_port/web` — packages named `wx_dart` that export `wx_dart_native` / `wx_dart_web` from pub.dev, for a clone without a wx_dart checkout (see its README.md)
- `art/` — SVG icons, one file per group
- `art/app_icon/` — the icon of the app (two proposals, see its README.md); `apps/office/tool/app_icons.dart` writes it for all platforms
- `test/corpus/` — .docx test documents
- `samples/` — documents for screenshots (`lake_study.docx`, `skyfest.docx`), written by `python3 samples/make_samples.py` (macOS)

Each package keeps its sources in `lib/src/`, included by `lib/<package>.dart` (as `part` where
they share private members, otherwise exported).

## Commands

```sh
cd packages/wo_core && dart test && dart analyze      # likewise wo_automation, wo_docx, wo_fonts, wo_hyphen, wo_layout, wo_image, wo_drawing
cd packages/wo_core && dart test -p chrome            # the same compiled to JavaScript (53 bit integers)
cd packages/wo_fonts && dart run tool/extract_metrics.dart [FONT_DIR]   # regenerate lib/src/metrics.g.dart (default: LibreOffice's fonts)
cd packages/wo_hyphen && dart run tool/build_patterns.dart DIR   # data/*.woh from the files of hyph-utf8 in DIR (see data/README.md); then copy them: cp data/* ../../apps/office/lib/assets/hyphen/
cd packages/wo_layout && dart run tool/golden.dart       # regenerate test/golden after a deliberate layout change; read the diff
cd packages/wo_layout && dart run tool/word_compare.dart make /tmp/c.docx   # test document; export it as PDF from Word, then:
#   swift tool/pdf_lines.swift c.pdf > c.txt && dart run tool/word_compare.dart compare /tmp/c.docx c.txt
cd packages/wo_docx && dart run wo_docx:roundtrip --out /tmp/rt ../../test/corpus   # round trip check (modes copy, xml, edit, type)
cd packages/wo_layout && dart run tool/batch.dart --with word DIR   # batch test: every .docx in DIR saved, laid out and compared with Word (close all documents in Word first) or --with libreoffice; build/batch/report.md
cd packages/wo_drawing && dart run tool/check_files.dart DIR   # every .svg in DIR read, written, edited and undone; --dump x.html: a page that compares it with the browser
cd packages/wo_shell && dart analyze   # likewise wo_writer, wo_paint, wo_draw and apps/office

# choose the port: sources in ../wx_dart if there, otherwise (or with --pub) pub.dev
cd apps/office && dart tool/port.dart web   # or flutter, native; writes pubspec_overrides.yaml (app, wo_shell, wo_writer, wo_paint, wo_draw), runs flutter pub get

# the program for AI agents (agent_link_test.dart uses it if it is built):
(cd helper_mcp && mkdir -p build && dart compile exe bin/wxoffice_mcp.dart -o build/wxoffice-mcp) && python3 helper/test_helper.py helper_mcp/build/wxoffice-mcp && python3 helper/test_setup.py helper_mcp/build/wxoffice-mcp
#   on Windows helper/test_setup_windows.py in place of test_setup.py

# tests of the app (PDF export), only with the Flutter port; settings and backups go to a temporary folder (test/flutter_test_config.dart):
cd apps/office && dart tool/port.dart flutter && flutter test   # PDF_OUT=DIR saves the PDFs; afterwards: dart tool/port.dart web

# wxDart Web:
cd apps/office && ./web_build.sh    # -> apps/office/build/html, -O2; ./web_build.sh -O0 for debugging
#   ./web_build.sh -O2 -DWXOFFICE_WINDOWS=single   one document at a time, as on phones
#   (Flutter/Native: flutter build macos --dart-define=WXOFFICE_WINDOWS=single)
python3 -m http.server 8710 --directory apps/office/build/html   # or launch config "wxoffice-web" in .claude/launch.json

# wxDart Flutter (macOS):
cd apps/office && flutter clean && dart tool/port.dart flutter && flutter build macos
open apps/office/build/macos/Build/Products/Release/wxoffice.app

# wxDart Native (macOS):
cd apps/office && dart tool/port.dart native && flutter build macos
cp ../../../wx_bridge/libwxdart.dylib build/macos/Build/Products/Release/wxoffice.app/Contents/Frameworks
open apps/office/build/macos/Build/Products/Release/wxoffice.app
```

Without `apps/office/pubspec_overrides.yaml` (never committed) the app uses wxDart Web
from pub.dev: run `dart tool/port.dart web` once after cloning to work with the
sources. Going from Native to Flutter needs `flutter clean`:
the macOS runner hides the Flutter window whenever `libwxdart.dylib` is in the
bundle (`macos/Runner/MainFlutterWindow.swift`).

## Rules

- Primary target is wxDart Web; the same code must build with wxDart Flutter and wxDart Native.
- No JavaScript in the application. If wxDart lacks something, extend wxDart (all three ports, identical API) and note it for a wxDart PR.
- A command that opens a dialog or needs the user is marked `use: WoCommandUse.user`; one that only does so for some values calls `_refuseDialog()`, and messages why nothing was done go through `_refuse()`: programs get them as errors.
- A command that opens, writes or lists files has `access: WoAccess.files`, one that changes nothing `WoAccess.read`; files of programs go through `woIsAllowed` (levels of access, ROADMAP M13.5).
- Document changes only through commands/operations of the model (undo/redo, collaboration and MCP depend on it). Never edit XML from the UI.
- Unknown DOCX content is preserved untouched; only edited `w:t`, `w:rPr`, `w:pPr` nodes change.
- Layout computes in integer twips with the shared metrics; convert to pixels only when drawing.
- Integers must stay within 53 bits (JS); records or classes instead of bit packing.
- A window stops its timers (`WxTimer`, `Timer`) in its own `dispose()`, not in the code that closes the frame; tests of the app close their window at the end (`timers_test.dart`).
- `Wx` prefix for UI classes, `Wo` prefix for data, services and platform independent code.
- Strict typing: no `dynamic`, no `WxVariant`, no dot shorthands.
- English for code, comments and dartdoc of all public methods. Every user-visible string goes through `woTr('literal')`; strings stored for later (command labels) are marked with `woTrMark('literal')` and translated with `woTr()` when shown.
- Every action is a `WoCommand` (id `group.name`, e.g. `format.bold`) in the window's `WoCommandRegistry` and is executed through the registry, never directly.
- All functions are reachable from the ribbon; no floating or draggable toolbars. Dialogs are fine (compact or separate layout on mobile).
- Licence: `wo_writer`, `wo_shell`, `wo_paint`, `wo_draw` and `helper_mcp` are under the EUPL 1.2 (`LICENSE`), every Dart file in them starts with the three lines of its notice (also written by `gen_icons.dart` and `app_icons.dart`); everything else is under the wxWindows Library Licence (`LICENSE-wxWindows.txt`) and has no notice.
- Icons are SVG files in `art/`.
- Answer the user in German.
- One milestone step per session; finish with passing tests, an updated ROADMAP.md and a commit with a descriptive message.