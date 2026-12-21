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
- `packages/wo_docx/` — document model, DOCX reading/writing (pure Dart, no UI)
- `packages/wo_fonts/` — shared font metrics and the tool that extracts them
- `packages/wo_hyphen/` — hyphenation (Liang) and the pattern files of hyph-utf8 in `data/` (pure Dart)
- `packages/wo_layout/` — deterministic layout engine in twips (pure Dart, no UI)
- `app/` — the wxDart application (UI only, no document logic); `lib/main.dart`
  (`WxOfficeApp`), `lib/main_frame.dart` (`WxMainFrame`, one document at a time),
  `lib/commands/` (all commands of the main window, `WoEditorState`),
  `lib/ribbon/` (ribbon as data in `ribbon_content.dart`, built by `WxMainRibbon`),
  `lib/window/` (status bar, `WoWindowModel`, `WoDocumentSession`), `lib/view/` (`WxDocumentView`, the pages; `WxBundledResources`, fonts and patterns loaded on demand), `lib/assets/` (bundled fonts with licences; `hyphen` is a copy of `packages/wo_hyphen/data`, see its README.md), `lib/art/` (icon access;
  `icons.g.dart` is generated from `art/` by `dart run tool/gen_icons.dart`)
- `app/web_html/`, `app/web_build.sh` — page and build script of wxDart Web
- `wx_dart_port/native`, `wx_dart_port/web` — packages named `wx_dart` that export `wx_dart_native` / `wx_dart_web` from pub.dev, for a clone without a wx_dart checkout (see its README.md)
- `app/tool/port.dart` — chooses the port: the sources in `../wx_dart/ports` if they are there, otherwise pub.dev
- `art/` — SVG icons, one file per group
- `test/corpus/` — .docx test documents

Each package keeps its sources in `lib/src/`, included by `lib/<package>.dart` (as `part` where
they share private members, otherwise exported).

## Commands

```sh
cd packages/wo_core && dart test && dart analyze      # likewise wo_docx, wo_fonts, wo_hyphen, wo_layout
cd packages/wo_core && dart test -p chrome            # the same compiled to JavaScript (53 bit integers)
cd packages/wo_fonts && dart run tool/extract_metrics.dart [FONT_DIR]   # regenerate lib/src/metrics.g.dart (default: LibreOffice's fonts)
cd packages/wo_hyphen && dart run tool/build_patterns.dart DIR   # data/*.woh from the files of hyph-utf8 in DIR (see data/README.md); then copy them: cp data/* ../../app/lib/assets/hyphen/
cd packages/wo_layout && dart run tool/golden.dart       # regenerate test/golden after a deliberate layout change; read the diff
cd packages/wo_layout && dart run tool/word_compare.dart make /tmp/c.docx   # test document; export it as PDF from Word, then:
#   swift tool/pdf_lines.swift c.pdf > c.txt && dart run tool/word_compare.dart compare /tmp/c.docx c.txt
cd packages/wo_docx && dart run wo_docx:roundtrip --out /tmp/rt ../../test/corpus   # round trip check (modes copy, xml, edit)
cd app && dart analyze

# choose the port: sources in ../wx_dart if there, otherwise (or with --pub) pub.dev
cd app && dart tool/port.dart web     # or flutter, native; writes pubspec_overrides.yaml, runs flutter pub get

# wxDart Web:
cd app && ./web_build.sh            # -> app/build/html, -O2; ./web_build.sh -O0 for debugging
#   ./web_build.sh -O2 -DWXOFFICE_WINDOWS=single   one document at a time, as on phones
#   (Flutter/Native: flutter build macos --dart-define=WXOFFICE_WINDOWS=single)
python3 -m http.server 8710 --directory app/build/html   # or launch config "wxoffice-web" in .claude/launch.json

# wxDart Flutter (macOS):
cd app && flutter clean && dart tool/port.dart flutter && flutter build macos
open app/build/macos/Build/Products/Release/wxoffice.app

# wxDart Native (macOS):
cd app && dart tool/port.dart native && flutter build macos
cp ../wx_bridge/libwxdart.dylib app/build/macos/Build/Products/Release/wxoffice.app/Contents/Frameworks
open app/build/macos/Build/Products/Release/wxoffice.app
```

Without `app/pubspec_overrides.yaml` (never committed) the app uses wxDart Web
from pub.dev: run `dart tool/port.dart web` once after cloning to work with the
sources. Going from Native to Flutter needs `flutter clean`:
the macOS runner hides the Flutter window whenever `libwxdart.dylib` is in the
bundle (`macos/Runner/MainFlutterWindow.swift`).

## Rules

- Primary target is wxDart Web; the same code must build with wxDart Flutter and wxDart Native.
- No JavaScript in the application. If wxDart lacks something, extend wxDart (all three ports, identical API) and note it for a wxDart PR.
- Document changes only through commands/operations of the model (undo/redo, collaboration and MCP depend on it). Never edit XML from the UI.
- Unknown DOCX content is preserved untouched; only edited `w:t`, `w:rPr`, `w:pPr` nodes change.
- Layout computes in integer twips with the shared metrics; convert to pixels only when drawing.
- Integers must stay within 53 bits (JS); records or classes instead of bit packing.
- `Wx` prefix for UI classes, `Wo` prefix for data, services and platform independent code.
- Strict typing: no `dynamic`, no `WxVariant`, no dot shorthands.
- English for code, comments and dartdoc of all public methods. Every user-visible string goes through `woTr('literal')`; strings stored for later (command labels) are marked with `woTrMark('literal')` and translated with `woTr()` when shown.
- Every action is a `WoCommand` (id `group.name`, e.g. `format.bold`) in the window's `WoCommandRegistry` and is executed through the registry, never directly.
- All functions are reachable from the ribbon; no floating or draggable toolbars. Dialogs are fine (compact or separate layout on mobile).
- Icons are SVG files in `art/`.
- Answer the user in German.
- One milestone step per session; finish with passing tests, an updated ROADMAP.md and a commit with a descriptive message.