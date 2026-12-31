# Project Specification: Collaborative WYSIWYG DOCX Editor in wxDart

Develop the architecture and implementation of a cross-platform desktop word
processor in Dart using wxDart, in all three variants: wxDart Web, wxDart
Native and wxDart Flutter. On mobile platforms both wxDart Flutter and wxDart
Web shall be usable, albeit with reduced functionality compared to the
desktop versions.

After a working proof of concept, further applications are conceivable, such
as a presentation program, a painting program (with features between
Microsoft Paint and GIMP/Photoshop) or a drawing program (target formats SVG
and PDF).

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
   data with Microsoft products smoothly and without loss, and that
   contributes to Europe's digital independence.

Operation, feature set and general appearance shall be largely identical to
Euro Office. This applies in particular to the ribbon control as the central
element of operation, including its menu and tab structure.

However, each window shows only one document. Through a File tab in the
ribbon, other documents, e.g. presentations or spreadsheets, can be created
as well.

Where a platform cannot open further windows, wxoffice still works with one
document at a time (decided 2026-12-19): on phones (wxDart Flutter on
Android and iOS) there is exactly one window, and New, Open and Close
replace the document in it (Close shows a new empty document). The window
is therefore never tied to its document: a window shows a replaceable
document session (`WoDocumentSession`), and everything that belongs to the
document (model, file, undo, modified flag) lives in the session, not in the
window. Every way of closing or replacing a document goes through one place
that will ask whether to save the changes. How New and Close map to windows
is chosen per platform (`WoWindowModel`: windows on the desktop, browser
tabs on the web, pages in wxDart Flutter on the desktop until Flutter
supports several windows, a single document on phones).

Adhere strictly to the following core principles and requirements:

## 1. Document format and lossless DOCX editing

- **Target format:** Primarily editing of Microsoft Word documents (.docx).
- **DOM preservation:** Complex elements that the editor cannot display or
  edit natively (e.g. SmartArt, shapes, macros, footnotes, complex tables or
  tables of contents) must not be lost or damaged when opening, editing and
  saving.
- **Saving strategy:** Work directly on the unpacked ZIP archive (`archive`
  package) and on the `XmlDocument` tree (`xml` package) of
  `word/document.xml`. Change only the edited text and formatting nodes
  (`<w:t>`, `<w:rPr>`, `<w:pPr>`) and leave all other XML nodes as well as
  embedded media and styles in the archive untouched.
- Following the convention of Word documents, every paragraph and every
  table gets an eight-digit hexadecimal ID (`w14:paraId`), which must be
  unique and must not yet occur in the document.

## 2. UI and own rendering (WxScrolledWindow)

- **Custom canvas:** Do not use a ready-made rich text widget; implement
  rendering of its own based on a `WxScrolledWindow` and `WxGraphicsContext`.
- **Local word-by-word drawing:** For performance and platform integration,
  the individual words are drawn locally with the native drawing routines
  (`WxDC` / `WxGraphicsContext`) at their precomputed positions.

## 3. Identical line breaks on all platforms (deterministic layout)

- **Layout decoupled from rendering:** The computation of line breaks must
  (at least as an option that can be switched on) give 100 % identical
  results on all operating systems (Web, Flutter, Windows, Linux, macOS),
  independent of the text measuring APIs of the operating system.
- **Shared font metrics:** Instead of local OS font metrics, the layout
  engine uses shared, uniform font metrics (e.g. from bundled metric tables
  or TrueType data including advance widths and kerning pairs). Use the
  freely available fonts of Euro Office/LibreOffice that are metrically
  identical to those of Microsoft.
- **Integer layout units:** All x/y coordinates, word widths and line breaks
  are computed platform-independently in fixed logical units (e.g. twips or
  font units) and converted to local screen pixels only when finally drawing
  in the `WxScrolledWindow`.

## 4. Decentralised real-time collaboration (CRDT, serverless)

Planned for after version 1.0 (decided 2026-12-31), see M10 in the roadmap.

- **Collaboration model:** Several users can work on a document at the same
  time.
- **Technology:** Use a pure Dart CRDT package (e.g. `yjs_dart`) to merge
  text changes without conflicts and to synchronise the editing state
  (either simultaneous typing with live cursors / awareness, or locking of
  individual paragraphs while they are edited).
- **Serverless architecture:** Synchronisation of CRDT updates and cursor
  positions must work without a central server (e.g. peer-to-peer in the
  local network via `dart:io` sockets, WebRTC, or asynchronously through a
  shared folder).
- When typing, or when text or anything else is newly formatted or
  reformatted, logical units are combined into one CRDT update, which is
  then sent to the other users if they are online.
- The same CRDT unit as in the previous point shall also be the building
  block of undo and redo.

## Further requirements

5. The software is developed primarily for wxDart Web and is then compiled
   natively with wxDart Flutter and wxDart Native.
6. Missing functionality is never implemented in JavaScript in the
   application; it always leads to an improvement of wxDart (propose a PR for
   wxDart). (wxDart Web itself contains JavaScript in its bridge; this rule is
   about the application.)
7. External libraries written in Dart may be used, but only if they run on
   all platforms.
8. The online version focuses on fast loading; therefore, e.g., no complete
   font files are loaded at start.
9. The mobile versions will naturally have reduced functionality, but must in
   principle be usable to edit text and tables. Dialogs get either a
   space-saving design for mobile devices or a completely different design
   suited to the limited screen space.
   On phones the upright format (portrait) comes first: everything offered there
   has to work in it. Sideways (landscape) some things may be missing or not
   work (decided 2026-12-29).
10. The usual paper formats such as DIN A4 or US Legal can be chosen.
11. All functions can be controlled by AI through the MCP protocol.
12. All essential functions are reachable through the ribbon. There are no
    floating or draggable toolbars or palettes. Normal dialogs are fine.
13. If necessary, a new status bar is programmed, because the native one
    lacks features, e.g. for adding controls.
15. All icons are drawn as SVG, so that they scale correctly on all screens.
    The SVGs are stored in a folder of their own ("art"), sorted by group
    into separate files.
16. Regularly check whether refactoring is needed to keep the file and
    folder structure clear and maintainable.
17. A first proof of concept is created by Claude in one go. After that,
    improvements are added to the repository one by one as well-documented
    PRs, so that the development can be followed by others.
18. For computationally intensive operations such as image processing or
    complex spreadsheet calculations, consider moving functions into native
    code written in Rust.
19. Use existing technologies for hyphenation.
20. The applications are internationalised and can be translated into any
    language by external translators.
21. Separate UI and logic code as far as possible.
22. `Wx` prefix for all essential UI classes.
23. `Wo` prefix for all data classes, web services, platform independent
    image formats and database access.
24. English documentation for all essential methods.
25. No dot shorthand notation.
26. Strict typing; avoid `dynamic` and `WxVariant`.
27. On the web platform (wxDart Web with `dart compile js`), integers are
    exact only up to 53 bits.
28. On both web platforms (wxDart Web and wxDart Flutter Web), WebAssembly
    (WASM) shall be the long-term target format.

## Settings (2026-12-27)

### In the start window

The start window stays open and belongs to no program, so it is the place
for what concerns all of them (`woStartPages`; the page "AI agents" is the
first). What concerns one document or one window stays in that window. Ideas:

- General: language of the user interface, appearance (system, light, dark),
  name of the user (comments, tracked changes), units (cm, inch)
- Files: recent documents (how many, clear the list), default folder,
  how often backups are written, backups that are left
- Language and proofing: default language of new documents, hyphenation
- AI agents: set up; whether they may make new documents (built);
  default level of access and folders
- Accounts: cloud services that are connected, sign out
- Later: collaboration (identity, devices), templates, updates

One entry "Settings" with these as sections, rather than an entry for each.
Built so far (`WxSettingsPage`, a notebook): General (name of the user), Fonts
and, in the browser, Cloud services. The other sections are ideas.

### Where settings are kept

Decided and built: `WoSettings` in wo_shell, one JSON file for all three
ports. `settings.json` is in `%LOCALAPPDATA%\wxoffice`, in
`~/Library/Application Support/wxoffice`, on Linux in `~/.config/wxoffice`
(`$XDG_CONFIG_HOME`; backups stay in `~/.local/share/wxoffice`), in a browser
in its storage. The folders come from the environment: `WxStandardPaths` has
no folder for the settings of one user (`getConfigDir` is the one for all
users in wxDart Native; `GetUserConfigDir` of wxWidgets is missing).

| Way | For | Against |
|-----|-----|---------|
| Own JSON file (chosen) | exists; the same in all three ports; lists and maps; easy to test and to delete | locking and caching are ours to write |
| wxConfig | known to users of wxWidgets | registry on Windows, other files elsewhere; not in wxDart: three implementations; no lists |
| local_storage / shared_preferences | little work in Flutter | plugins, not usable in the same way in wxDart Native and Web; values are simple |

A `WxConfig` for wxDart can still be made later, on top of the same file, if
other programs need it.

Several instances and browser tabs share the file: a change locks it, reads it
again, touches only its own name and writes the file as a whole. To do for
the position of windows, which is needed before a window is shown: read once
at the start, then answer from memory.

### Recent documents

Built (`woRecentFiles`): the last 20, under "Open recent" in the start window
and on the File pages of the writer and paint (there only their own). A file
that is gone is noticed when it is chosen and can be taken out of the list.

- Windows, Linux: the path is enough. macOS too, as long as the app is not
  sandboxed (otherwise security-scoped bookmarks).
- Browser: files in its own storage by path; cloud services are open (sign in
  first). A file of
  the computer only where the browser gives a handle (Chromium): the handle is
  kept in IndexedDB, not in the JSON, and the browser asks again for
  permission. Needs an addition to wxDart. Firefox and Safari: not possible.
- Phones: only files in the folder of the app at first.

### Position of windows

Per program (start window, writer, paint): position, size, maximized. Further
windows of a program are moved a little. Only for wxDart Native; the browser
and phones place the window themselves, wxDart Flutter to be looked at. wxDart
needs `isMaximized` in Native and something like `WxDisplay`, to bring back a
window whose screen is no longer there. Size and position are kept in DIPs.

### Order

☑ 1. `WoSettings`, ☑ 2. recent documents on the desktop, ☐ 3. position of windows, ☐ 4. files of the
computer and of cloud services in the browser's recent documents, 5. the
page "Settings": ☑ the page, ☐ most of its sections.
