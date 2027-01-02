# Roadmap

Status: ☐ open · ◐ in progress · ☑ done. Update at the end of every session:
what was done, what is open, decisions taken (with a short reason).

M0 to M3 together form the proof of concept: open, show and save real Word
documents without losing anything, with identical layout in all three ports.

## Version 1.0

Decided by the user on 2026-12-31. WxOffice 1.0 consists of four programs:
Write, Paint, Draw and Present. Not in it: a spreadsheet (Calc) and a
database (Base). Real-time collaboration (CRDT, M10) comes after 1.0.

Order of the work:

1. ☑ M14.3: record tracked changes (done, 2026-12-31)
2. ☑ M15: show and insert SVG drawings in Write (done, 2026-12-31)
3. ☑ M16: curves and gradient fills in wxDart (2026-12-31); also required for wxDart 1.0
4. ☑ M17: WxOffice Draw, also from Write (done, 2026-12-31)
5. M18: show the shapes and text boxes of Word
   (before Present: selecting text with fingers, text in Paint: M18.4 to M18.7)
6. M19: WxOffice Present, on top of `wo_drawing`

Where M14.4 and the open steps of the other milestones go is not decided.

# IMMEDIATE TODOs or bugs to fix:
- ☑ (2027-01-02, by the user) wxDart has no header with a back arrow above secondary frames any more, in Web and Flutter,
  and `WxFrame.enableBackHeader` is gone; the frames here have File → Close. wxDart: for a PR, not committed by Claude.
- ☑ (2027-01-02, by the user) `wo_writer`, `wo_shell`, `wo_paint`, `wo_draw` and `helper_mcp` are under the EUPL 1.2 now, with a notice
  in every Dart file; the rest stays under the wxWindows Library Licence. `LICENSE` is the EUPL, which the start page,
  the about dialog and the installers show; the old one is `LICENSE-wxWindows.txt`. The scripts of the installers convert
  the text, which is not ASCII any more: not tried on Windows and Linux, on macOS only the conversion.
- ☑ (2027-01-02, by the user) Native on macOS: "About WxOffice" in the menu of the application, with the about dialog of the
  system (`woShowAbout` of `wo_shell`); Quit is there, too. New in wxDart (for a PR, not committed by Claude): `wxAboutBox`,
  `wxGenericAboutBox` and `WxAboutDialogInfo` in all ports; the bridge has to be built again on Windows and Linux.
  Tried in Native on macOS (not in dark mode); the dialog of the other ports in `about_test.dart` (Flutter).
- ☑ (2027-01-02, by the user) Native on macOS: Cmd+C, Cmd+X, Cmd+V and Cmd+A did nothing in Paint (nor Draw and Write).
  macOS offers them to the menu bar first; that was the one of the Flutter runner (`MainMenu.xib`), and wxWidgets, having no
  menu bar of its own, accepted the keys and dropped them. Now every window has a menu bar with Edit (`woSetMacMenuBar` of
  `wo_shell`; nothing in the other ports and systems), whose items execute the commands and are greyed like them.
  - Quit in this menu goes through wxWidgets, which would end at once: it closes the windows, those with changes ask.
  - Cmd+Z in a text field: wxWidgets has no undo for fields of one line, the runner does it (`MainFlutterWindow.swift`).
    Shift+Cmd+Z is Redo, too. View (full screen) and Help of the runner's menu are gone.
  - Tried in Native on macOS: Paint (all keys, the field Tolerance), Write (also the search field), Quit with two changed
    windows, and Cancel. Draw has the same code, not tried.
- ☑ (2027-01-01, by the user) Underlines went through the feet of the letters. Two causes. All ports and the PDF: the fonts
  give the upper edge of the line, we took it for its middle, and the files of Liberation have it higher by its
  thickness. Now `woFontMetrics` has position and thickness of the Microsoft fonts that ours stand for, as Word draws
  them (compared with PDFs of Word); double underlines are two lines of half the thickness, as there. Native on Windows:
  text was too low by twice the external leading (7 % of the size with Arial). DirectWrite draws it below the
  leading, GDI+ and the other ports do not: solved in wxDart, so that a `WxGraphicsContext` has text at the same place
  everywhere (by the user; `drawText` and `getTextExtent` in the bridge and `utils.dart`, for a PR, not committed by Claude;
  the bridge has to be built again). And we took the leading off once more, though a `WxDC` has it in the height on macOS
  only: `woTextAscent` of `wo_shell`, also for texts in Draw. Measured at 200 % in Native and Flutter, five fonts, 12 and
  24 pt: the distance from the baseline to the line differs by less than a pixel; looked at in Web. Not tried: macOS, Linux.
- ☑ (2027-01-01, by the user) Native: an image pasted in Paint, or made from the clipboard, came many seconds late. What
  follows an `await` ran only with the next event of Dart (27 s measured, until the next click). Solved in wxDart for all
  handlers (`FilterEvent` in the bridge, `core.dart`; for a PR, not committed by Claude): 0.2 s. The bridge has to be built
  again on macOS and Linux, and tried there.
- ☑ (2027-01-01, by the user) "New from clipboard" on the New page of the start page, below Paint (`newFromClipboard` of
  `WoAppKind`). It is greyed if the clipboard has no picture, as is "From clipboard" in Paint (`woClipboardMayHavePicture`);
  browsers do not tell beforehand, there a message comes after the click. New in wxDart (for a PR, not committed by Claude):
  `enabled` of `WxRibbonBackstageListEntry`; `bindActivateEvent` in the Web and Flutter ports (it had the name of
  `bindActivateAppEvent`; neither port sends the event so far). `start_clipboard_test.dart`.
- ☐ Flutter port without touch mode, debug build: layout exception (RenderFlex, unbounded height) in the sidebar of the
  start page; seen in a test, older than the entry above.
- ☑ (2027-01-01, by the user) Paint: Copy without a selection copies the whole image. "From clipboard" (File, New image;
  Ctrl+Shift+N) was there, but easy to miss: it has an icon of its own now (`file.from_clipboard`). `paint_selection_test.dart`.
- ☑ (2027-01-01, by the user) Ribbon, Native on Windows: the combo box in the popup of a small group (Paint, Magic wand)
  did not take the focus, and the group stayed empty after the window had been made wider. Two bugs of wxDart (for a PR, not
  committed by Claude): `ribbon_panel.dart` makes the popup with `wxPU_CONTAINS_CONTROLS` and takes the controls back when
  there is room again; the bridge (`core.cpp`) reports that Windows has closed a popup. Needs the new
  `libwxdart.dll`. Checked with a script in the app that opens, clicks, types and resizes, before and after.
- ☑ (2027-01-01, by the user) Draw: the mouse showed the cursor for moving over every object, and a press on one that
  was not selected dragged it at once. Now only what is selected has the cursor and is moved; a press on
  anything else selects it. `draw_test.dart`.
- ☑ (2027-01-01, by the user) Draw, Native on Windows: once, after its window was closed, an assert of Direct2D about an
  invalid handle. `WxDrawingPainter` left the context that measures texts and its memory DC to the garbage
  collector, in any order, and the context ends drawing in the DC. Its `dispose()` frees them in order now. Checked
  with a build that opens and closes a drawing again and again while memory is used up: before it crashed in each of
  three runs, now in none of 15 rounds. Other code that makes a `WxMemoryDC` must free it likewise.
- ☑ (2027-01-01, by the user) A file that is open already is not opened a second time: its window comes to the front (Open,
  Open recent, the start page, files dropped; `woShowOpenFile` of `wo_shell`), from the task bar, too. Not
  in a browser for files of the computer, of which only the name is known, nor across browser tabs.
  `open_twice_test.dart`.
- ☑ (2026-12-31) A document could not be saved under its own name on Windows, "used by
  another process" (seen by the user in a folder of Dropbox, after work with an agent).
  `WxLocalFileStore.write` of wxDart renames a new file `name.wxtmp` to the document, which
  Windows refuses while anybody reads one of the two, and left the new file behind. The error
  is that of the new file being read; that it was Dropbox is likely, not proven. Now the new file
  is `~name.wx.tmp`, which Dropbox and OneDrive are said to leave alone, renaming is tried
  for 1.6 s, then the document is written directly, and nothing is left behind.
  `file_locked_test.dart`, and tried in Native on Windows with a file held open; not yet tried
  in the folder of the user. Not tested: macOS, Linux.
- ☑ (2026-12-31) Flicker when the zoom changes in wxDart Native (Windows; seen
  by the user). `wxScrollHelper::DoScroll` paints before it scrolls, so the page
  was seen enlarged at the old place, then half moved, then right.
  `WxDocumentView.setZoom` now freezes the view until it is at its new place.
  Measured with captures of the screen, page 2 of `samples/lake_study.docx`:
  2 to 4 pictures for each step before, 2 now (the first differs only in the
  scroll bar). Not tried on macOS and Linux.
- ☑ (2026-12-27) Drawing: wxDart Flutter compared with wxDart Native, and faster.
  Windows at 125 %, page 1 of `samples/lake_study.docx`, window 1500 x 1000,
  release builds, median per repaint / per step of scrolling:

    | | before | layouts of texts kept | and only what is visible |
    | - | - | - | - |
    | Flutter | 71 / 68 ms | 16 / 15 ms | 14 / 13 ms |
    | Native | 48 / 47 ms | (not changed) | 42 / 37 ms |

  At 200 %: Flutter 79 to 10 ms, Native 65 to 40 ms.
  - `WxPagePainter.visible`: what lies above or below the view is left out, in
    all ports; the PDF and the pictures of pages draw everything.
  - wxDart Flutter (for a wxDart PR, not committed by Claude): `_TextPainterCache`
    keeps the last 4096 texts laid out, for `WxGraphicsContext` and `WxDC`; it is
    emptied when a font has been loaded.
  - wxDart Flutter: icons from SVG were made for 100 % up to a scale of 125 %
    and enlarged without smoothing. Now they are made for every scale and drawn on
    whole pixels; the controls that show bitmaps take their scale into account.
  - wxDart, all ports: `WxRibbonGallery` keeps the selected item visible when the
    number of items per row changes (the style gallery showed its last row).
  - The ribbon showed the default formatting after opening a document, if its
    start was laid out only in a later slice: the view now tells when it puts
    the caret there.
  - wxDart Native on Windows: the items of `WxRibbonGallery` and the tools of
    `WxRibbonToolBar` are as large as their bitmaps are drawn (at 125 % the
    frame of the selected style was too small and the previews covered each
    other); likewise our list of all styles (`gallery_popup.dart`).
    The symbols of `WxRibbonMSOArtProvider` (arrows of the gallery, chevrons)
    were scaled twice, so too large and 2 pixels too far right and down.
  - wxDart Flutter: a `WxPopupWindow` was always shown in the page of the main
    window. Since that is the start window, the list of all (table) styles and
    the popup of a folded group opened unseen behind the document. A popup
    now appears in the window it belongs to.
  - wxDart Native: `processEvent()` took the events of wxWidgets (types from
    10000) for events that exist only in Dart, so none sent from Dart arrived.
    The button that opens the list of all (table) styles did nothing.
  - ☐ 100 % is 25 % smaller in Native than in Flutter on a screen with 125 %.
  - ☐ The title of the window is not set in wxDart Flutter on Windows.
- ☑ (2026-12-28) Page "Settings" in the start window, below "AI agents"
  (`WxSettingsPage`): a notebook with a page for each group. General: the name
  of the user. Fonts: embedding TrueType fonts, shown but not available yet
  (M11). Cloud services, only in the browser: connect and disconnect the stores
  registered with `WxFileStore.register`; Dropbox and OneDrive are shown as not
  available until they are registered.
  ☐ Register them: needs an app key of Dropbox, a client id of Microsoft and a
  page `auth.html` for the sign-in. ☐ The other groups, see DESIGN.md.
  Needs a fix in wxDart Web (`WxWindow.show`, for a wxDart PR): a notebook on
  a page that was hidden at first showed its first page empty.
- ☑ (2026-12-28) The texts of the page "AI agents" use the width of the window
  (`wxST_WRAP`).
- ☑ (2026-12-28) Agents on Windows: wxoffice did not find Claude Desktop. As a
  package (MSIX) it keeps its settings in `%LOCALAPPDATA%\Claude-Data\claude_…`,
  older ones in `%LOCALAPPDATA%\Packages\Claude_…`, not in `%APPDATA%\Claude`.
  `wxoffice-mcp` now takes the folder of these that was used last. Users need not
  change the settings for developers. New test for Windows:
  `helper/test_setup_windows.py`. The helper read a document in wxDart Native on
  Windows; ☑ tried by the user with Claude Desktop itself as the client.
- ☑ (2026-12-28) Agents that may only read: every other command is refused, also
  through `run_command` (tried with all of them in wxDart Native on Windows; the
  document stayed the same). `find_command` and `run_command` are not offered
  then, since there is nothing for them.
- ☑ (2026-12-27) Start window, wishes of the user:
  - "Delete all ..." in the dialog "Recover documents", with one question
    (only if there are several documents).
  - The start window stays when a document is opened (`WoWindowModel.windows`,
    i.e. wxDart Native). This replaces the decision of 2026-12-22 that it
    closes. It can be closed while documents are open, and comes back after
    the last one. In the browser and in wxDart Flutter, with one window, it
    still makes room for the document.
  - Quit on macOS closes all windows one after the other, the start window
    first: `woIsQuitting` tells that from its close button. Not tried on
    macOS yet, please do: Quit with one changed and one unchanged document.
  - A page "AI agents" in the sidebar (`WxAgentsPage` of wo_writer, added by
    the app through `woStartPages`, so that wo_shell need not know wo_writer):
    sets up the agents of this computer. Letting them work in a document
    stays in the window of the document. The rows are shared with the dialog
    (`WxAgentRows`). Not in the browser and on phones.
  - Found and fixed: Paint did not start from the start window in wxDart
    Native on Windows, and the program then ended with an error. What follows
    an `await` or `then` runs there only with the next Dart event (e.g. a
    timer), and there was none. ☑ Solved in wxDart (2027-01-01, see
    IMMEDIATE TODOs).
  - Tried on Windows (Native): all of the above, but the agent rows only
    without `wxoffice-mcp`. (It does not need Dart 3.14, as noted here before:
    with `sdk: ^3.13.0` it builds on Windows with Dart 3.13.5 and passes
    `test_helper.py`. ☐ On Windows not tried: `test_setup.py`, which is made for
    macOS and Linux, and the program together with wxoffice.)
  - The app compiles for the web (not looked at in a browser); the app tests ran
    on Windows with the Flutter port: `recovery_test` (starts `dart` without
    `.bat`) and `agent_link_test` (384 bytes expected, 438 found) fail there, also
    without these changes; `agent_access_test` fails now and then (it waits a
    fixed time). ☐ The tests write into the real data folder of the user.
- ☑ (2026-12-27) `WoSettings` and "Open recent" (decided by the user, see
  DESIGN.md, "Settings"): in the start window and under File in the writer and
  paint; command `file.open_recent`. On Linux the settings move from
  `~/.local/share/wxoffice` to `~/.config/wxoffice` with the first change.
  - Tested: `settings_test.dart` (Flutter port, Windows), and in wxDart Native on
    Windows both lists, opening, a file that is gone. Compiled for the web, not
    looked at in a browser. Not tried: paint's list, macOS, Linux, phones.
  - wxDart (for a wxDart PR, not committed by Claude): `WxLocalFileStore.getRoot`
    also in the browser and in the stub. `dart analyze` in wo_shell needs it,
    i.e. the sources of wxDart (`tool/port.dart`), until there is a release.
  - wxDart gaps: no `GetUserConfigDir`; `isBeingDeleted` of a window that has
    gone reads freed memory in wxDart Native, so the windows
    override it and `dispose` (`WoWindowGone`) until the generator is adapted
    (NATIVE_CHANGES.md).
- ☐ TODO, later (decided by the user 2026-12-27): windows come back where they
  were (DESIGN.md, "Position of windows").
- ☐ Recent documents on phones: only the path is remembered. Files chosen with
  the system are copies in a cache there, and iOS moves the folder of the app
  with an update. Proposal: only files in the folder of the app, relative to
  it. Not tried on a phone.
- Settings of all programs in the start window: begun, see above and DESIGN.md.
- ☑ (2026-12-24) Web: a file dropped on the field of the start page is shown
  in a new browser tab (`woOpenFileInNewTab`, `src/window/new_tab_web.dart`
  in wo_shell); the start page stays.
  - The new tab starts with `?file=<random key>` and asks for the file on a
    `BroadcastChannel` of that name; the file does not leave the browser. The
    key is taken out of the address, so a reload shows the start page.
  - If the browser blocks the tab, the file is opened in this tab as before.
  - Tried with simulated drops (.docx, .png, damaged and other files, tab
    blocked); not with a real file from the desktop, for which the browser
    decides whether it allows the tab.
- ☑ (2026-12-24) Table styles: a gallery in the Table tab with 35 styles of
  Word (`woBuiltInTableStyles`: plain ones, Grid Table 1 Light, 4 and 5 Dark
  and List Table 3 in grey and the six accent colours), switches for header
  row, total row, bands, first and last column, and "Repeat header row".
  - wo_docx: `src/model/table_style.dart` (`WoFormatTable`, `WoTableLook`,
    `WoDocument.tableStyleSamples` for the previews). A style is added to the
    document when it is used, with the names and definitions of Word. It
    removes borders and backgrounds set by hand for the table and its cells.
  - The extension button of the ribbon galleries shows all entries
    (`wxShowGalleryPopup`), also for the paragraph styles. Cell colour has
    strong colours as well; automatic text on a dark one is white.
  - Neighbouring coloured cells had a light line between them; fixed in the
    page painter.
  - A document with all styles was printed with Word: they look as they
    should. Tried in Web (desktop and 375 px wide); Native and Flutter only
    analyzed.
  - Gaps: table styles of the document that are not built in are kept but
    not in the gallery; no colour, width or kind of line for cell borders.
- ☑ (2026-12-24) wxDart Web (`wxc.js`, for a wxDart PR): the menu of the
  browser came up over a context menu; a menu or list opened from a group of
  the ribbon that is folded up was under the popup of the group.
- ☑ (2026-12-24) A click with Ctrl held down is a right click on macOS, for a
  mouse with one button (for a wxDart PR): new in wxDart Web (`wxc.js`, tried
  in the browser); wxDart Flutter did it on all systems, now only on Apple
  ones (`window.dart`, only analyzed), so that Ctrl+click follows a link on
  Windows and Linux. Native: done by wxWidgets.
- ☑ (2026-12-24) "Drop file here to open" with a dashed rectangle at the
  bottom of the sidebar of the start page (`WxFileDropField`): a file dropped
  there is opened with its program, of several files the first one.
  - Not in touch mode (the sidebar is in the drawer), not in a window too low
    for it, and not in wxDart Flutter on the desktop, which gets no files
    from other programs.
  - wxDart (for a wxDart PR): `WxFileDataObject.getStoreFiles()` in all ports
    (Native: `utils.dart`, see `NATIVE_CHANGES.md`); wxDart Flutter in a
    browser takes dropped files.
  - (2027-01-01) In a browser the text also says that saving downloads the
    document to the Downloads folder; it wraps, and the sidebar is wider
    (300 instead of 240, on all systems; looked at only in wxDart Web).
  - ☑ (2027-01-01) With Windows at 125 % the welcome text was cut off on the right
    (seen by the user in Native): the picture was wider than the page, and the
    text as wide as the picture. The picture now takes the room there is, and
    the window is scaled with the display. Looked at in Native (Windows) and Web.
  - Tried in Web with simulated drops (.docx, a file of another kind, dark
    mode, drawer). Native only analyzed, Flutter in a browser not tried.
- ☑ (2026-12-24) Two thin grey lines at the four corners of the text area
  show the margins, as in LibreOffice (`_drawMarginMarks`): only in the view,
  not in the PDF; `view.margin_marks` (View, Show) turns them off.
- ☑ (2026-12-24) Borders of paragraphs (`w:pBdr`): shown in the view and in
  the PDF, set with `para.borders` (Home, Borders).
  - Rules measured with Word for Mac in the modes 14 and 15 and written down
    at `WoParagraphFrame` (wo_layout, `paragraph_frame.dart`): neighbours with
    the same borders and indents share a box, also over the end of a page,
    where it stays open; `between`; the space the lines need; how far
    backgrounds go. Paragraph shading follows the same rules now (it was
    27 twips too narrow on each side and left gaps between paragraphs).
  - `WoParagraphFormat.borders`, each edge from the paragraph or its style;
    `WoParagraphSettings.borders` (`WoParagraphEdges`). The space for the
    lines is part of the first and last line of a paragraph
    (`WoLayoutLine.borderAbove`, `borderBelow`).
  - Compared with Word: the same pages in seven documents made for it, lines
    of text and borders within a few twips (differences add up to 28 twips
    on a full page). Looked at in Web; the PDF export and the command are
    tested with the Flutter port; Native not run (shared code).
  - Not like Word: `wave`, `doubleWave`, the 3D styles and `dashDotStroked`
    are drawn simpler (waves only at the top and bottom), `w:shadow` and
    `bar` are ignored. The menu sets lines of half a point; choosing an edge
    again does not take it away, and there is no dialog for width, style and
    colour.
- ◐ (2026-12-24) Batch test with real documents, `packages/wo_layout/tool/batch.dart`:
  - For every .docx of a folder: the round trip modes, now also `type` (typing
    into every third paragraph changes nothing else, undo), the layout, the
    saved file opened in Word or LibreOffice with the same text, and pages,
    lines and words per page compared with its PDF. Works on copies; the
    report has no text of the documents unless `--text` is given.
  - Lines are compared by their letters and digits per page, not by their
    position: vertical offsets and pictures are not checked.
  - Tested with LibreOffice 24.8 on the 10 corpus files and the document of
    `word_compare.dart`. Two differ, neither against Word: LO_07 (LibreOffice
    takes Liberation Serif for Aptos in it, we Liberation Sans; same lines
    with the same font) and 4 of 225 lines of `word_compare.dart` (justified
    Calibri: ligatures of LibreOffice, and its own fitting of the last word).
  - With Word for Mac (2026-12-24): all 10 corpus files and the document of
    `word_compare.dart` have the same pages, and the files saved by wxoffice
    open with the same text. Same lines in all but Doc_03 (one line break
    in Aptos text, 2 of 12 lines). Damaged files, protected files and dialogs of Word
    are not tried.
  - `samples/` (2026-12-24): a scientific paper and a brochure for
    screenshots. As many pages as in Word; looked at in Web. Gaps found with them:
    - ☑ Greek letters in Cambria overlapped in the view and were missing
      in the PDF, Cyrillic ones too: Caladea has neither (Carlito has Greek,
      with the widths of Calibri). `woLayoutMetrics` now takes characters a
      font lacks from another bundled font (Liberation Serif for Caladea);
      the line keeps the height of the font itself, as measured in Word
      (`woLayoutLineMetrics`). They are about a tenth narrower than in
      Cambria, so lines with much Greek may break later than in Word.
    - ☑ Characters in none of these fonts (⇒ ∈ ⊂ ₽ ☐ ✓, Georgian,
      Armenian, …) were an empty box or nothing in the PDF: they come from
      DejaVu Sans (regular and bold, 1.4 MB, loaded when needed;
      `woFallbackMetrics`, 14 KB of metrics). wxDart has fallback fonts for
      all its PDFs (`WxPDFFont.fallbacks`, `registerFallbackFont()`, for a
      wxDart PR). Chinese, Japanese and Korean: see M11. Still open: emoji
      black and white in the PDF, right to left scripts (not shaped, Arabic
      left out).
    - ☑ Lines with symbols are as high as in Word, which takes symbols a
      font lacks from Cambria Math, Segoe UI Symbol or the emoji font
      (`woLayoutSymbolHeight`, measured in PDFs of Word for Mac with 11 pt:
      within 6 twips for nearly all symbols in Calibri, Cambria, Arial, Times
      New Roman and Courier New). Lines in Chinese, Japanese and Korean, also
      in MS Gothic (283 twips in Word, 253 here): see M11.
    - ☑ Lines in Aptos (not Aptos Mono and Serif) are as high as in Word
      (`woLayoutFontHeight`): the font is not free, so only its height is
      used, measured in PDFs of Word. In the corpus lines of text are within a
      few twips of Word's now. The widths are still those of Liberation Sans,
      so lines may break elsewhere.
    - ☑ The first line of a list item is as high as in Word: of the label only
      the ascent counts, not the descent, and that of a bullet is the one of
      its font (Symbol is higher than the text fonts), not of the one drawn.
    - ☑ Combining accents (e + U+0301) stood beside their letter in the
      PDF, or were a box (Carlito and Caladea have none). `woCompose` in
      `wo_fonts` makes é of them where the font has it; a letter and its
      accents are measured as one, in one font (`woLayoutClusterMetrics`).
      Where there is no such character (x́) the PDF output of wxDart places
      the accent by the outlines (`_WxPDFMarks` in `pdf_truetype.dart`, for
      a wxDart PR; `drawText` and `drawTextWithOffsets`), the view leaves it
      to the port: browsers put a few rare ones (δ̂, b̧) beside the letter.
    - Words are hyphenated at other places than in Word (known, see M2.4).
    - Text in two columns counts as different in the batch test when the
      columns are a little higher or lower than in Word (lake_study: 53 %
      of the lines, 98.6 % of the words): compare the columns on their own.
  - Open: real documents from everyday use (30 to 50, from the user); they
    may stay outside the repository.
- ☑ (2026-12-23) Correctly move/insert/remove trailing or leading space
  on drag and drop if whole words are dragged: `woSmartCut` and
  `woSmartInsertSpaces` (wo_layout, `smart_spaces.dart`), used by
  `woDropText`. One space stays where the words were, spaces are added
  where they go; no space before `.,;:!?…)]}` and after `([{„`; none
  between Chinese, Japanese or Thai words; parts of words, punctuation
  alone and selections over several paragraphs move as they are.
  Dropping at the ends of the selection does nothing when moving. Tests in
  `smart_spaces_test.dart` (5; wo_layout 100 pass), checked in Web with
  undo; Native and Flutter not run (shared code). The rules are not
  measured in Word. Open: the same for cut and paste (Word has it there
  too); quotation marks (which one opens depends on the language).
- ◐ (2026-12-26) wxDart Native on Windows, tests by the user. Size of the
  letters, backstage and the labels of the ribbon tabs work on Windows now
  (wxWidgets built with LunaSVG).
  - Letters 1.25 times too wide: `_font()` took 96 dpi for granted, but with
    the display at 125 % a point is 120/72 pixels. It now uses
    `getDPIScaleFactor()` (a memory DC, for page pictures, has 96 dpi).
  - The backstage was hidden by the document: wxMSW leaves out
    WS_CLIPSIBLINGS, so siblings paint over each other whatever the order in
    which they were created. `MyWindow::Raise()` in the C++ bridge (for a
    wxDart PR) sets it on the siblings; needs a new `libwxdart.dll`.
  - Labels of the ribbon tabs looked like Arial: they were. In wxDart Native
    `wxNORMAL_FONT` was `wxSMALL_FONT` (Arial 8 pt instead of Segoe UI 9 pt),
    a wrong assignment in `setupWxCore()` (`native/core.dart`, for a wxDart
    PR). So the tests for "Segoe UI" in `ribbon_art_mso.dart` never applied.
    Now the active tab is Segoe UI bold, the others Segoe UI Semibold. All
    other texts in `wxNORMAL_FONT` are larger too; macOS and Linux have the
    same line and are not tested. Looked at in wxoffice on Windows (start
    page, new document). wx_dart_native 0.9.40 on pub.dev has the bug too.
    The sidebar of the start page is scaled now (`fromDIP(240)`), as
    "Licence and contributors" was cut off in the larger font.
    The same for "Document information" on the File page: the default width
    of `WxRibbonBackstage` is `fromDIP(200)` now (`ribbon_backstage.dart`, for
    a wxDart PR). Web and Flutter not tried (`fromDIP` changes nothing there).
    A `WxFont` without a face name is Arial there: headings and labels take
    `wxInterfaceFont()` (wo_shell) or `wxNORMAL_FONT.bold()` now. In Web those
    that asked for wxFONTFAMILY_SWISS change from Arial to the system font
    (not tried). Not looked at: licence dialog, comments, chat, labels of
    header and footer.
    A `WxStaticText` with wxST_WRAP may lose its last word on Windows, as
    the size of the wrapped text in wxWidgets leaves out the extra pixel of
    `DoGetBestClientSize()`; the heading of the start page does not wrap now.
    Open: the samples ("AaBbCc") in the gallery of the styles are Arial, not
    the font of the style.
  - ☑ (2026-12-27) Words ran into each other and normal text was bold: measured
    in Liberation Sans Regular, drawn in Bold. wxWidgets put all private fonts
    into one collection of GDI+, which takes the file added first for every
    style of a family. Fonts loaded after the first drawing were not in it:
    looked up by name for every word (slow after a change of the font), and
    not drawn at all on a PC where they are not installed. Fixed in wxWidgets
    (`src/msw/graphics.cpp`, branch `msw-gdiplus-private-fonts`, for a
    wxWidgets PR): one collection per file. wx_bridge is unchanged, but
    `libwxdart.dll` must be linked again with the new wxWidgets. 510 words:
    17 ms instead of 216 ms. Looked at in wxoffice, with Liberation Sans and
    Carlito.
    Open: every blink of the caret draws the whole view again; text in
    installed fonts drawn with a graphics context is still slow.
  - ☑ (2026-12-27) wxoffice crashed every time it was closed, seen only in the
    event log and as a process that ended seconds later. Fixed in wx_bridge
    (`core.cpp`, `utils.cpp`; see `NATIVE_CHANGES.md` of wxDart): the hidden
    Flutter window is closed when wxWidgets has ended, `wxTheApp` stays valid
    until then, and Dart gets copies of the stock fonts. Start page closed 10
    times, two documents opened and closed: exit code 0, no crash, about half a
    second. Not tested: closing with unsaved changes, macOS, Linux.
  - ☑ (2026-12-27) `WxGraphicsContext` of wxDart Native draws with Direct2D
    instead of GDI+ (wx_bridge; see `NATIVE_CHANGES.md` of wxDart): even
    distances between words. The error with the styles of private fonts was only
    in the GDI+ code of wxWidgets, not in that of Direct2D. A page takes 16 to
    21 ms instead of 8 to 12 ms (Athlon 3050U). Looked at: start page,
    `skyfest.docx` with pictures, tables, 150 % and a change of the font; closed
    10 times, and with unsaved changes. Open: other graphics hardware; fast
    scrolling not measured.
  - The welcome picture and the icon of the window had plain colours instead of
    linear gradients in Native: NanoSVG takes `x2="1"` for one pixel, so the
    ends of gradients in SVGs are given in percent (0%, 100%). Rendered with
    NanoSVG alone and looked at in Web.
- Linux/GTK and Windows use different font scaling. Currently corrected in _font(), but consider general fix in wxDart. Evaluate impact.
- ☐ Later (2026-12-23, by the user): status bars of writer and paint.
  - Look at `WxOfficeStatusBar`: is the size gripper at the bottom right
    shown (neither it nor wxDart Web and Flutter have code for one), is
    the background colour right in dark mode?
  - Evaluate the real `WxStatusBar` with controls placed by hand on it,
    in a `WxSizeEvent` handler of the frame, as in wxWidgets: works in all
    three ports since 2026-12-23 (controls are children of the frame at
    y = client height; `../wx_dart/samples/status_bar_control`, tested in
    Web, Flutter macOS and Native macOS). Changed in wxDart for it (for a
    wxDart PR, not committed by Claude): `wxc.css` (frames with a status
    bar clip their client area below the status bar), Flutter
    `WxFrame.getClientSize()` without the bars, children placed by hand
    also over the status bar, and a size event when only the client area
    changes. Still missing: `getFieldRect()` in all three ports; in Web
    and Flutter `WxStatusBar` is not a window, so it cannot be the parent.
  - Or one status bar in wo_shell for both programs, with the zoom of
    paint (paint has a panel with three texts now).
  - `WxStatusBar.setFieldsCount()` in Native: proposal for the generator
    in `../wx_dart/NATIVE_CHANGES.md` (2026-12-23).
- (none open; the scroll bar bug and WxClipboard were done on 2026-12-20,
  see M5.5)
- ☑ (2026-12-28) wxDart Flutter (wxDart PR): the horizontal scroll bar was
  shown although the pages had room. On a scaled display the width of the
  window is often not a whole number (1500.6); the client size is rounded
  (1501), and a virtual size set from it was wider by a part of a pixel.
  Content just as large as the client area now fills it exactly. Test:
  `scrollbar_test.dart` (fails with wxDart before this change).
- ☑ (2026-12-22) "Fit width" in the status bar on the desktop too (a
  small button left of the zoom slider, command `view.fit_width`, as the
  large one in touch mode). Tested in Web and Native macOS; Flutter not
  run (shared code).
- ☑ (2026-12-22) Select all of a list and change the font: the label of
  the last item did not change. The label takes the formatting of the
  paragraph mark, and `WoFormatText` formatted the marks of all
  paragraphs but the last. Now also the last one's when the range goes
  over several paragraphs and holds all its text (a single paragraph
  keeps its mark as before; whether Word changes the label there is not
  checked). Test in `format_edit_test.dart`; wo_docx 205 tests pass;
  checked in Web (numbered list, select all, bold: both numbers bold).
  Pure Dart, so the same in Native and Flutter (not run there).

## M0 — Foundation ☑
- Repository with the pure Dart packages and the app, builds for wxDart Web, Flutter and Native
- Empty main window: ribbon with File/Home/Insert/Layout/View tabs (structure in [RIBBON.md](RIBBON.md)), own status bar, one document per window
- Command layer: every action is a named command with typed parameters (used by ribbon, shortcuts, undo, MCP, tests)
- Translatable strings from the start: every user-visible string goes through one function (returns the string unchanged for now)
- Test corpus of .docx files (simple → complex), provided by the user

### Steps (one per session)

State at the start (2026-12-17): `packages/wo_docx`, `wo_fonts`, `wo_layout`,
`app/` and `art/` are empty folders. The corpus has 8 documents (`Doc_01` …
`Doc_08`, 2–16 paragraphs each; numbering in 04 and 08, images in 06,
header and footnotes in 07).

- ☑ **M0.1 Skeleton** (2026-12-17). Packages with pubspec, shared
  `analysis_options.yaml` and first tests (`woCmToTwips` & co., `woIsValidParaId`,
  `woMetricCompatibleFont`); `app/` (Flutter project, all six platforms, org
  `de.wxdart`) with `WxOfficeApp` and an empty `WxMainFrame`; `web_build.sh`.
  Tested on macOS: Web (Chrome engine of the app's browser pane), Flutter and
  Native show the empty window. Not tested: Linux, Windows, mobile.
  - wxDart fixes (development setup, not API): `ports/*/lib/common_web` link
    was missing (Web build failed on `WxFileStoreFile`); `ports/flutter`
    lacked the `material_ui` dependency.
  - macOS runner hides the Flutter window when `libwxdart.dylib` is in the
    bundle, so one runner serves wxDart Flutter and Native.
  - wxDart Web fills the page (1024×768 in the test).
  - Deferred until Flutter supports multiple windows (in progress in
    Flutter): wxDart Flutter ignores the frame size (800×632 instead of
    1200×800) and does not set the window title (macOS shows "wxoffice"
    instead of "Document 1 – wxoffice"). Both become possible with Flutter's
    multi-window support; until then this is not a task for M0.5. Web and
    Native show size and title.
- ☑ **M0.2 Command layer and strings** (2026-12-17). New package `wo_core`:
  `WoCommand<P>` with typed parameters `P` (usually a record) and a
  `WoParamCodec<P>` to and from JSON (`WoParamSpec` describes the parameters
  for MCP), `WoSimpleCommand` without parameters, `WoShortcut` (primary =
  Cmd on macOS, Ctrl elsewhere), `WoCommandRegistry` (one per window: add,
  find by id or shortcut, execute typed or by id with JSON, state and execute
  listeners); `woTr()` with context and `{placeholders}`, `woTrMark()` for
  stored strings. 12 tests, passing in the VM and in Chrome. The window title
  goes through `woTr()`; `WxMainFrame` owns a registry. Built and started on
  macOS in Web, Flutter and Native.
  - Decisions: a separate package `wo_core` rather than in `wo_docx`, because
    many commands (view, window, file) do not touch the document model.
    Command labels are stored untranslated and marked with `woTrMark()`, so
    that a later extraction tool finds them and the language can change at
    run time. Undo is not part of the command layer: it will work on model
    operations (M4); the execute listener is the hook for recording.
- ☑ **M0.3 Main window** (2026-12-17). `WxMainFrame` (implements
  `WoMainCommandHost`) stacks the ribbon, an empty document area and an own status bar (page, words, language, messages, zoom out/in). The ribbon is
  described as data (`lib/ribbon/ribbon_spec.dart`, content in
  `ribbon_content.dart`: Home, Insert, Layout, View; File opens a backstage
  with New (blank document and templates), Open, Open recent, Save, Save as,
  Print, Document information, Close) and built by `WxMainRibbon`
  (`main_ribbon.dart`): tool bars with toggle, hybrid and dropdown buttons,
  button bars, font and size combo boxes, cm spin controls, check boxes, the
  styles gallery (previews drawn with `WxMemoryDC`), colour split buttons
  whose bar shows the chosen colour. About 110 commands in
  `lib/commands/main_commands.dart` act on a placeholder `WoEditorState`
  (formatting, zoom, view options); the ribbon follows their state; unfinished
  commands report "Not implemented yet" in the status bar. Shortcuts go through
  the registry (char hook; Cmd on macOS). 89 SVG icons in `art/` (file, edit,
  font, paragraph, insert, layout, view), compiled to `lib/art/icons.g.dart` by
  `tool/gen_icons.dart`. Built and checked in Web (browser), Flutter and Native
  (macOS): tabs, formatting toggles, colour menu, gallery, zoom, status bar on
  and off, backstage, new window. Not tested: Linux, Windows, mobile.
  - wxDart fixes (for a wxDart PR): `ports/*/lib/common_web` links;
    `material_ui` dependency of `ports/flutter`; `cmdDown()` in Web and Flutter
    now means the Command key on Apple platforms (was always Ctrl; Web asks
    the browser through `wxc.commandIsMeta()`); `WxBoxSizer.addSpacer()` in
    Web only takes room in the sizer's direction, as in wxWidgets (was a
    square); `WxTopLevelWindow.close()` in Flutter and Native has
    `force` optional (`[bool force = false]`, as in wxWidgets and Web); `WxDC.setBackground()`, `getBackground()` and
    `clear()` removed from Web, the only port that had them (no callers); `WxTopLevelWindow.close()` returns
    `bool` in all ports (Web and Flutter returned nothing): true if the close
    event was handled and not vetoed, as `wxWindow::Close()`.
  - wxDart gaps left open: `WxRibbonPanel` cannot size itself from a sizer
    with several controls (the app places them itself in `_ControlsPanel`);
gallery item labels show only as tooltips.
  - Decision (2026-12-17): nothing in or below the title bar. The quick
    access bar of Euro Office was dropped: Save and Print are in the
    backstage, Undo and Redo in the Clipboard group of every tab.
  - For M0.5: icons are rendered once and do not follow a change of the
    interface theme (View → Interface theme). (Done in M0.5, 2026-12-19.)
- ☑ **M0.4 WxRibbon in wxDart.** (done 2026-12-19) The ribbon library (`lib/ribbon/` of
  wxDart, ported from wxWidgets, shared by all three ports) is new and was
  first used in M0.3. Fix its problems in wxDart itself, so that wxoffice
  needs no workarounds; test with wxoffice in all three ports (a separate
  small ribbon sample was dropped on 2026-12-19). Known so far:
  - ☑ (2026-12-18) Panels with several controls. A `WxRibbonPanel` with
    several children and no sizer now takes the size of its content from the
    rectangle around the children (as `wxWindowBase::DoGetBestSize` for a
    window without sizer) and `layout()` moves them into the client area as a
    block, centred; hidden children count too (a minimised panel hides them).
    Sizers stay possible only with `setFixedClientSize`. wxoffice's
    `_ControlsPanel` now only places the controls relative to each other
    (`arrange()`); `setFixedClientSize`, its size handler and
    `getPanelClientSize` are gone. Checked in Web (wide, narrow, minimised
    Font group with popup), Flutter and Native (Home, Layout, View).
    - wxDart fix (for a wxDart PR): `WxWindow.getPosition()` in wxDart
      Flutter returned -1,-1 until the window was built; it now returns the
      position set with `setPosition()` & co., as in wxWidgets.
    - wxDart fix (for a wxDart PR): in wxDart Flutter a control knows its
      size only after it was built, so `getSize()`/`getMinSize()` were -1
      before and `arrange()` placed combo boxes with height 0 (they
      overlapped the next row) and check boxes and labels with size 0 (the
      Show group was missing). wxDart Flutter now has `getBestSize()` and
      `getEffectiveMinSize()` (not to be overridden; Web had them already,
      Native got them from the generator on 2026-12-18).
      Controls with a predictable size return an estimate from their font in
      `getBestSize()` (`WxWindow._doGetBestSize()`, measured against the
      built widgets on macOS): one-line `WxTextCtrl`, `WxComboBox`,
      `WxSpinCtrl`, `WxSpinCtrlDouble`, `WxSearchCtrl` text height + 14,
      `WxChoice` text height + 8, one-line `WxStaticText` (width + 1) ×
      (height + 4), `WxCheckBox` and `WxRadioButton` 18 + 4 + text width + 1
      × text height + 4 (19 px); desktop only (touch: -1). `getMinSize()`
      returns only the size set, as before, and the Flutter sizers use only
      `getMinSize()` (deviation from wxWidgets: the estimate is not forced on
      the widget, a text one pixel too narrow would wrap), so sizer layouts
      are unchanged. `WxRibbonPanel` and wxoffice's `arrange()` use
      `getEffectiveMinSize()` for controls that are not ribbon controls.
      wxoffice's `arrange()` sets only the position of ordinary controls.
    - Re-arranging in a size handler of the panel is not possible:
      `bindSizeEvent` has one slot in Web and Flutter and would replace the
      panel's own handler (the old `_ControlsPanel` did that and so switched
      off minimising of its panels).
    - wxDart change (for a wxDart PR): check boxes and radio buttons in
      wxDart Flutter have the size of the native macOS controls on the
      desktop: the Material control (`shrinkWrap`, minimum visual density)
      is scaled to a 14 px box and a 16 px circle in an 18 px square, 4 px
      before the label (`_wxCompactToggle` in `check_box.dart`); touch
      devices keep the big Material size. Before, they were 40/32 px high
      and the Show group (View) made the Flutter ribbon about 50 px higher.
      Comparison: `../samples/child_panel/screenshots/checkbox_compare.png`
      (`lib/compare.dart`).
    - Sample `../samples/child_panel` (not a ribbon): a custom window that
      takes its size from a child `WxPanel` with `setSizerAndFit()`. Web and
      Native: panel min size 181×61 (Native 183×53), works. Flutter: a child
      window without size and without sizer is not built at all (it has no
      natural size); wxDart fix (for a wxDart PR, 2026-12-18): a child with
      a sizer is now built in its natural size (`Positioned` without width
      and height) in both places of `window.dart` (`(child._sizer == null)`),
      so it reports its size (179×66) after the first build; the parent has
      to arrange again then (in the sample: Report). `getMinSize()` of the
      panel stays -1 (`WxSizer.getMinSize()` in Flutter since 2026-12-19).
      Dropped on 2026-12-19 (not needed by the ribbon): re-arranging
      automatically (idle event), checking sizers with `proportion`/`wxEXPAND`
      (probably a Flutter layout error in the free direction) and
      grid/wrap sizers.
  - ☑ (2026-12-18) Seen in Web: when the page started narrow (480 px), the
    ribbon became about twice as high. Cause: below 700 px wxDart is in
    touch mode, where a small button is 48 px high, and the Editing button
    bar stacked three of them. wxDart fixes (for a wxDart PR):
    - `WxRibbonButtonBar` stacks at most 2 small/medium buttons in touch
      mode (3 on the desktop; deviation from C++, commented), as high as a
      tool bar with 2 rows.
    - `WxRibbonBar.realize()` recalculates the sizes of all button bars,
      tool bars and galleries if the touch mode changed since the last
      realize; the bar checks this in its size handler and in
      `WxSysColourChangedEvent` and then realizes and lays out its parent.
      Before, starting wide and narrowing kept the desktop layout with
      touch drawing.
    - wxDart Web: `wxc.isTouch()` is no longer cached (the cache was reset
      by the browser's resize event only after the windows got their size
      events); when the touch mode changes, all windows get a
      `WxSysColourChangedEvent`, as in wxDart Flutter; a change of the
      pointer type (mouse attached) triggers the idle check.
    - wxoffice: `WxMainRibbon` arranges its control panels again and
      realizes when the touch mode changes (in the `WxSysColourChangedEvent`
      of the frame, and once more at the next idle); `_sizeOf()` prefers the
      best size, which follows the touch mode.
    Checked in Web: narrow start, wide → narrow → wide (Home, View).
    Still open (new item below): touch mode in wxDart Flutter.
  - ☑ (2026-12-18) Touch mode of wxoffice in wxDart Flutter (window
    narrower than 700 px, also at start): groups were missing or overlapped.
    wxDart fixes (for a wxDart PR):
    - wxDart Flutter: `getSize()` of a window that was not built yet (e.g.
      on a hidden ribbon page) returns the size set with `setSize()` /
      `setPositionAndSize()`, as in wxWidgets, instead of -1; before,
      `WxRibbonPage.layout()` placed the panels of hidden pages with -1.
    - wxDart Flutter: the top level window itself gets the
      `WxSysColourChangedEvent` of a touch or theme change, not only its
      children (as in Web and wxWidgets); wxoffice binds it to the frame.
    - wxDart Flutter: best size estimates in touch mode too, and exact on
      the desktop (measured against the built widgets on macOS): check box,
      radio button (Material sizes 40 / 32 and the label in the text style
      of the theme), static text without own font (theme text style),
      text field, combo box, search field, choice (48), spin controls (44).
    - Ribbon: an open popup of a minimised panel closes when the touch mode
      changes, and its controls are shown again when the panel is no longer
      minimised after closing the popup (C++ keeps them hidden in that case;
      seen in all ports after widening with the Font popup open).
    Checked: Flutter (narrow start, Home/Insert/Layout/View, Font popup,
    narrow → wide), Web (narrow, Font popup, wide), Native (narrow, Font
    popup, wide; Native has no touch mode, the popup stays open there until
    a click outside).
  - ☑ (2026-12-18) At about 600 px all groups of Home were minimised
    although space was left. wxDart fixes (for a wxDart PR), both
    deviations from C++ and commented:
    - `WxRibbonPage`: collapsing the largest panel often frees much more
      space than needed (C++ leaves it empty); the rest now goes to panels
      that fit in it again (`_expandPanels`), and `_expandPanels` tries the
      next panel when the smallest one does not fit (C++ stops).
    - `WxRibbonButtonBar`: a smaller layout collapses only whole columns of
      buttons. It could start below the top of a column; the new column then
      covered the buttons above it (Editing in touch mode: Replace over Find;
      the same bug is in C++, but hardly reachable with 3 rows).
    Checked: Web (480, 600, 640, 680, 800, 1000 px; Home, Insert, Layout,
    View), Flutter (600, 762 px), Native (562, 750 px).
  - ☑ (2026-12-18) The status bar of wxDart Flutter showed an overflow of
    6 px at its zoom buttons (also on the desktop): `WxButton` with a bitmap
    always left 8 px for a label; now only when there is a label (wxDart fix).
  - ☑ (2026-12-18) Combo boxes with a fixed width (font size 58, zoom 80 in
    `ribbon_content.dart`) were too narrow in touch mode (Web: the font size
    showed only "1"; Flutter: "100" without %), as the drop-down button is
    larger there. wxDart change (for a wxDart PR): new
    `WxControl.getSizeFromTextSize(xlen, {ylen})` and `getSizeFromText(text)`
    as in wxWidgets (`wxControl`), in all three ports (Native from the
    generator); Web and Flutter know the decoration (touch-aware)
    of `WxTextCtrl`, `WxComboBox`, `WxChoice`, `WxSpinCtrl`,
    `WxSpinCtrlDouble` and `WxSearchCtrl`; other controls return
    `wxDefaultSize`. wxoffice: `WoRibbonCombo` has `sizeText` (the longest
    text shown in full: "Times New Roman", "10.5", "500 %") instead of
    `width`; `WxMainRibbon` sets the size again on a change of the touch
    mode. Second wxDart fix (Flutter, for the PR): `getPosition()` returned
    the position of the last layout after `setPosition()` or `reparent()`
    of a window that was not built again yet (the controls of a minimised
    panel, moved into its popup, overlapped there after desktop → touch);
    now the position set until the next build, as in wxWidgets.
    Checked: Web (desktop, touch, change at runtime), Flutter (desktop,
    touch, desktop → touch), Native (desktop: Home and View).
  - ☑ (2026-12-18) wxDart Flutter: after touch → desktop (narrow → wide
    window) the style gallery kept the width of one or two previews although
    there was space, and the other panels were wider than needed; at a
    narrow start in touch mode the gallery took three columns and
    Clipboard and Editing stayed minimised (Web: the other way round).
    Three wxDart fixes (for a wxDart PR):
    - Flutter: `getMinSize()` returned the size last set with `setSize()` /
      `setPositionAndSize()` (one field for both), so the gallery's minimum
      grew with the size its panel gave it and it could not grow again in
      desktop mode. Now a minimum size set with `setMinSize()` is kept
      apart, as in wxWidgets; without one, the old behaviour.
    - Flutter: `getSize()` returned the size of the last Flutter layout
      until the window was built again, not the size just set (the ribbon
      page read the old height of the desktop ribbon). Now the size set,
      until the next build, as in wxWidgets.
    - Ribbon (all ports): `WxRibbonPage.layout()` starts from the current
      panel sizes, as in C++; if the height of the page changed (touch
      mode), those are no valid start (whether a minimised panel can expand
      depends on the height), so it starts from the minimum sizes as
      `realize()` does. Deviation commented.
    Checked: Flutter (narrow start, wide → narrow → wide, Font popup),
    Web (600 → 1300 → 600 px), Native (wide, 560 px).
  - ☑ (2026-12-18) Escape did not close the popup of a minimised panel in
    wxDart Flutter. wxDart fix: `WxPopupTransientWindow` of wxDart Flutter is
    dismissed by Escape while shown (with the dismiss event, which can veto),
    as in wxDart Web. Checked in Flutter.
  - ☑ (2026-12-18) With a device pixel ratio of 2 (Web; seen when it changed
    while running), the style previews of the gallery took twice the space.
    Cause: `WxBitmapBundle.getDefaultSize()` returned the size in pixels of a
    bitmap with a scale factor (wxoffice draws the previews with the scale
    of the screen); wxWidgets returns the size at 100 %. wxDart fix in Web
    and Flutter (Flutter always has a DPI scale factor of 1 so far). Checked
    in Web: start at DPR 2, change to 1. The previews were not drawn again
    after a change of the DPR (blurry after 1 → 2); fixed on 2026-12-19:
    wxDart Web now sends `WxDPIChangedEvent` to all windows when the DPR
    changes (wxc.js watches `matchMedia('(resolution: …dppx)')`; DPI = 96 ×
    DPR), wxDart Flutter too (`didChangeMetrics()`, e.g. a window moved to
    another monitor), Native gets it from wxWidgets (macOS, GTK3 and
    Windows all send it). `getDPIScaleFactor()` in wxDart Flutter now
    returns the DPR instead of 1, as wxWidgets on macOS/GTK3 and wxDart Web
    do (so the previews are sharp on Retina screens in Flutter as well);
    `WxBitmapBundle.getBitmapFor()` in Flutter uses it alone (before:
    DPI × content scale factor). `WxMainRibbon` binds it and fills the gallery again with new
    previews (keeping the selection). Checked in Web (1 → 2, edges as sharp
    as at a start with DPR 2); Flutter only started at DPR 1 (no second
    monitor here, no Retina screen); not tested in Native.
  - ☑ (2026-12-18) The art provider reached pages, panels and controls only
    through `WxRibbonBar.setArtProvider()`. wxDart fix (for a wxDart PR):
    every `WxRibbonControl` takes the art provider of its nearest ribbon
    ancestor when it is created, also through ordinary windows in between
    (C++ only looks at the direct parent), and `setArtProvider()` of page,
    panel and backstage passes it on through ordinary windows too
    (`_ribbonSetArtInChildren`). Setting it before `realize()` is still
    needed, as in wxWidgets (sizes change). Checked only indirectly
    (wxoffice still draws with the MSO provider in all ports); no test with
    a control created after `realize()` or nested in a `WxPanel`.
  - ☑ (2026-12-18) Light/dark. Found: wxDart Flutter treated
    wxAPPEARANCE_SYSTEM as light and neither Web nor Flutter followed a
    change of the system setting. wxDart fixes (for a wxDart PR):
    `WxApp.setAppearance(wxAPPEARANCE_SYSTEM)` follows the system in Web
    (`prefers-color-scheme` listener in wxc.js) and Flutter (platform
    brightness, `didChangePlatformBrightness`), also when it changes later;
    the default stays light as before (wxWidgets and Native follow the
    system by default: open question). The ribbon controls repaint after
    `WxSysColourChangedEvent`. Checked: Web (light/dark/system, system
    switched with the browser emulation), Flutter (light/dark/system;
    a change of the macOS setting not tried, it would change the user's
    system), Native (light/dark/system, also the hidden Home page).
    Icons of wxoffice follow the theme since M0.5 (2026-12-19).
  - Gallery items: the label is only a tool tip (Word shows it under the
    preview); wxoffice draws the style name into the preview bitmap.
  - ☑ (2026-12-19) Disabled icons. `WxBitmapBundle.makeDisabled()` returned
    the bundle itself in Web and Flutter, so disabled ribbon buttons kept
    their colours there. wxDart fix (for a wxDart PR): it now returns a bundle
    of greyed copies (greyscale by luminance, alpha kept, as
    wxBitmapBundle::MakeDisabled), made once the source bitmap is loaded:
    Web in wxc.js (`disabledImage`), Flutter with a colour matrix and
    `Picture.toImageSync()` (meant for icons). Disabled minimised panels draw
    their icon greyed (MSO art). Checked: Web, Flutter (desktop and touch,
    Arrange group of Layout), Native (unchanged, same look). The path of a
    disabled minimised panel is not reachable in wxoffice and untested.
  - ☑ (2026-12-19) MSO art: a thin line (colour of the button column's
    outline) separates the gallery items from the scroll/extension buttons.
    The arrows of the gallery were about 1.5 px off centre and too large in
    Web (16 instead of 13 px): wxDart fix (for a wxDart PR) in Web and
    Flutter: a scale factor set with `WxBitmap.setScaleFactor()` on a scaled
    copy that is still waiting for its source is kept (Web overwrote it;
    Flutter kept it but then computed the pixel size from it). Checked by
    pixels in Web (desktop DPR 1, touch DPR 2), by eye in Flutter (desktop,
    touch) and Native.
  - ☑ (2026-12-19) Touch mode, MSO art: the chevron in its own line below a
    label (large dropdown buttons, minimised panels) is larger (up to 24 px
    instead of 13) and centred in the room between the label and the bottom
    of the button; on the desktop unchanged, the chevron at the end of a
    wrapped label too. Checked: Web (600 px, Home/Insert/Layout; 1300 px
    unchanged), Flutter (561 px). Native has no touch mode (not built).
    Large buttons have little room below the label, so their chevron stays
    smaller than that of minimised panels.
  - ☑ Seen on 2026-12-19 in Web: a page that starts at 600 px gets a different
    layout than one narrowed from the desktop width: Find and Replace (Home)
    lose their labels, and Insert does not fit (scroll button) although it
    does after narrowing. Not a bug: the browser pane emulates a phone below
    768 px (coarse pointer, touch points), and wxDart Web chooses the larger
    finger font (15/13, class `wxc-touch-font` in wxc.js) once at start-up
    for such devices; panels become 3 px higher and labels wider, so the
    ribbon collapses earlier. A narrow desktop browser (fine pointer) keeps
    the normal font. Narrowing after the start keeps the font, by design
    (the Dart side caches the CSS of fonts).
  - ☑ (2026-12-19) `WxSizer.getMinSize()` in wxDart Flutter (was missing,
    API rule): an estimate before the widgets are built, from
    `getEffectiveMinSize()` of the windows, borders and grid gaps; a wrap
    sizer counts as one line, the frame of a static box sizer is not
    included (documented). Analysed only; nothing in wxoffice uses it yet.
  - Port differences seen in M0.3:
    - ☑ in Native the Page setup panel of Layout was drawn with small
      buttons; since 2026-12-18 (getBestSize/getEffectiveMinSize) it looks
      like in Web and Flutter.
    - ☑ in Flutter the first click on File after activating the window
      only activated it. Not reproducible on 2026-12-18 (macOS, Flutter
      3.50.2): a real click on File in an inactive window, and after
      activating it through the title bar, opens the backstage at once.
    - combo boxes in the ribbon look different in Flutter (Material style):
      nothing to do, Material always differs from native controls.
  - Later (not in M0.4): keytips and keyboard navigation, accessibility;
    deferred page destruction (see the PORT STATUS comments).
  - Every change to wxDart Native goes into `../NATIVE_CHANGES.md`.
- ☑ **M0.5 Check in all ports.** (done 2026-12-19) Main window in Web, Flutter and Native side
  by side; fix differences; open/close windows (one document per window).
  Small visual differences between the platforms are expected and fine;
  look for missing functions, wrong behaviour and layout errors. The
  backstage (File) may have other entries in the web ports (Web, Flutter
  Web) than on the desktop (e.g. download instead of a file on disk).
  Adaptations to mobile come later (see M12).
  - ☑ (2026-12-19) First comparison (Web 1200×800 and 800×600, Flutter
    800×632, Native 1200×800; all tabs, backstage, New document, Close).
    The ribbon looks the same in all ports at the same width; panels
    collapse a little differently because the fonts measure differently.
    Fixed:
    - wxDart Flutter: a second top level window without a parent (the new
      document) was never shown. Now every top level window except the
      main window is shown as a page above it, as in wxDart Web
      (`toplevel_window.dart`: `show()`, `destroy()`).
    - wxDart Web: the title of the browser tab stayed that of the first
      frame; it now follows the frame in front (`wxc.js`:
      `updateDocumentTitle()`).
    - wxoffice: `web_build.sh` adds a version to the URLs of `wxc.js`,
      `wxc.css` and `main.dart.js`, so that the browser does not keep an
      older copy after a new build (seen while testing).
    Open:
    - Deferred to multi-window support in Flutter itself (decided
      2026-12-19, see Later): in wxDart Flutter the title of the desktop
      window stays "wxoffice" and the size from the frame's constructor
      (1200×800) is ignored (the window is 800×632). Also: closing the
      first document while a second one is shown ends the application
      (the first one is the Flutter window itself).
    - ☑ Numbers follow the locale of the system (decided 2026-12-19:
      "2,00" on a German system, "2.00" in English/US). New in wxDart:
      `WxUILocale` / `wxGetUILocale()` as `wxUILocale` in wxWidgets
      (useDefault, getInfo(wxLOCALE_DECIMAL_POINT), getLocaleTag, …);
      no `WxNumberFormatter` (decided 2026-12-19: not needed for now).
      wxoffice calls `useDefault()` in `onInit`. Web: language of the
      browser and `Intl.NumberFormat`, the spin field is a text field
      (`inputmode=decimal`); Flutter: locale of Flutter plus a table of
      separators. `WxSpinCtrlDouble` shows and reads the separator.
      Native: generated `wxUILocale` (2026-12-19). Checked: Web, Flutter
      and Native show "0,00"; the arrows give "0,10"; typed "1,25" works
      (tried in Web).
    - ☑ wxoffice Web: closing the only document (File → Close) left an
      empty page; now a new empty document takes its place (decided
      2026-12-19). Needed a wxDart Web fix: when the main frame was
      destroyed while other frames were open, the application ended
      (`onExit()`); now, as in wxWidgets, it ends with the last top level
      window and another frame becomes the main window (without back
      arrow).
    - ☑ A new document opens a new window wherever possible (decided
      2026-12-19). Native: a new frame. Web: a new browser tab with
      another instance of wxoffice (`wxLaunchDefaultBrowser()` with the
      page's own URL from `Uri.base` and the query `doc=N` for the number
      of the document; the browser switches between documents). Closing
      the last document of a tab still replaces it in that tab. Flutter
      desktop: a page above the first window until multi-window support.
      Checked in the browser pane of the Claude app (which loads the new
      page in the same tab) and by the user in Safari (new tab). Known: the
      numbers are counted per tab, so two tabs may both open
      "Document 3"; data shared between tabs (recent files, an opened
      file) will need `localStorage`/IndexedDB later.
    - ☑ Icons follow the appearance (light/dark, 2026-12-19). wxoffice
      draws its SVG icons in the line colour of the appearance at the time
      (`wxArtForeground()` in `art/art.dart`). `WxMainRibbon` now makes
      them again after a `WxSysColourChangedEvent` when that colour has
      changed: tool and button bars (`setToolNormalBitmap` /
      `setToolDisabledBitmap`, `setButtonIcon`), minimised panels, the icons
      next to the spin controls; the backstage and the status bar register
      their own makers with `addIconMaker()`. The style previews stay white
      like paper (as in Word). Checked in Web (dark and back to light;
      ribbon, minimised panel, backstage sidebar and New document list,
      status bar), Flutter (dark: ribbon, status bar, backstage) and
      Native (dark: ribbon, spin icons, status bar).
      - wxDart change (for a wxDart PR): `WxRibbonPanel.setMinimisedIcon()`
        (not in wxWidgets, where the icon is only given to the
        constructor), shared ribbon code, so all ports.
      - wxDart Native: `WxStaticBitmap.setBitmap()` generated by the user
        (2026-12-19).
    - ☑ (2026-12-19) The zoom buttons of the status bar had a frame in
      Web and Flutter. wxDart change (for a wxDart PR): `wxBORDER_NONE` on
      buttons now gives a flat button in Web (CSS class
      `wxc-button-flat`) and Flutter (no border, no elevation), with a
      highlight under the mouse, as wxWidgets (macOS: borderless
      `NSButton`; GTK: `GTK_RELIEF_NONE`; MSW: flat). Native passes the
      style to wxWidgets already. Checked in Web (hover), Flutter (click
      zooms) and Native (no frame).
    Accepted differences: the File button and selections use the system
    accent colour in Native (macOS blue), the app's accent colour in Web
    and Flutter; combo boxes in Flutter (Material); in Native a new document
    is a real window placed exactly over the first one, in Web and Flutter a
    page with a back arrow (Web) above it. (The bar with the back arrow is
    gone since 2026-12-23, see M6.)
  - ☑ (2026-12-19) One document at a time where needed (decided
    2026-12-19, see DESIGN.md): on phones New, Open and Close replace the
    document in the only window. New: `WoWindowModel` (`window/
    window_model.dart`: windows, browserTabs, pages, single; chosen per
    platform, or with `--dart-define=WXOFFICE_WINDOWS=single`, in Web
    `./web_build.sh -O2 -DWXOFFICE_WINDOWS=single`) and
    `WoDocumentSession` (`window/document_session.dart`: name and number
    so far; model, file, undo and modified flag come with M1/M4).
    `WxMainFrame` shows a replaceable session (`setDocument`, resets the
    formatting state, title and document information); New and Close go
    through `_closeCurrentDocument()`, the place for "Save the changes?".
    Web: Close of the last document now replaces it in place (no new
    frame). Checked: Web (browserTabs: Close in place, New opens
    `?doc=N`; single: New and Close replace, Bold reset), Flutter macOS
    with single (New and Close replace), Native (New opens a window,
    Close closes it). Not tried again: Flutter desktop default (pages,
    unchanged code path), a real phone.
- ☑ Test corpus provided (extend for M1 with tables, styles, sections).

## M1 — DOCX model and lossless round trip ☑
Decisions (2026-12-19):
- Parts that were not changed are written back byte for byte. A changed XML
  part only has to be equal as XML (same elements, attributes, namespaces
  and text): the `xml` package writes `<a/>` for `<a />` and LF for the CRLF
  after the declaration; byte identity would need splicing into the source
  text. Checked: all 94 XML parts of the corpus are equal after parsing and
  writing apart from these two differences.
- The document model is a thin view over the `XmlDocument` tree (sections,
  paragraphs, runs, tables wrap their `XmlElement`s), not a copy: unknown
  content simply stays in place. To be checked again for collaboration
  (CRDT).
- The user will add documents with tables, several sections and styles,
  saved by Word, to the corpus later (still open; M1 was closed without
  them on 2026-12-19, decided by the user: they are added and checked
  with the round trip tool when they come). Microsoft Word is
  installed on this Mac since 2026-12-19 (used for the proof in M1.5).

Steps:
- ☑ M1.1 Package layer (2026-12-19). `wo_docx` depends on `archive` 4.7
  and `xml` 7.2. `WoDocxPackage` (`src/package.dart`): `read`, `partNames`
  (archive order), `hasPart`, `bytesOf`, `setBytes`, `isChanged`, `save`;
  every entry keeps its bytes, order, compression, mode and time.
  `WoContentTypes` (`src/content_types.dart`, defaults and overrides, part
  names without case), `WoRelationship` (`src/relationships.dart`,
  `relationshipsOf(source)`, internal targets resolved to part names,
  external ones kept), `mainDocumentPart`, `woRelationshipsPartOf`,
  `woResolvePartName`, `WoDocxException`. Tests: `package_test.dart` (a
  package built in memory; VM and Chrome) and `corpus_package_test.dart`
  (VM only: every corpus file has its main part, content types for every
  part, existing relationship targets, and is written back with the same
  parts, order and bytes). Checked by hand: `unzip -t` of all written
  files, and LibreOffice 24.8 (headless, convert to text) reads the same text
  from written and original files.
- ☑ M1.2 XML parts (2026-12-19). `WoDocxPackage.xmlOf(name)` parses a
  part when first asked for and keeps the tree; `markXmlChanged(name)`
  makes `save()` write it from the tree, every other part keeps its bytes
  (`src/xml_part.dart`). The UTF-8 byte order mark that Word writes before
  most parts (78 of 94 in the corpus) is kept; UTF-16 parts are refused. A
  changed `.rels` part updates the relationships. `partOfType(source,
  type)`, `stylesPart`, `numberingPart`, `settingsPart` (relationship types
  `woRelStyles`, `woRelNumbering`, `woRelSettings`). The XML classes are not
  exported by `wo_docx`: only the model (M1.3) works on the tree. Tests (44,
  11 of them also in Chrome): every XML part of every corpus file rewritten
  from its tree is equal as XML and keeps its byte order mark, all other
  parts byte for byte. Checked by hand with LibreOffice 24.8: all XML parts
  rewritten and the first `w:t` changed, the text of every file is the
  original apart from that change.
- ☑ M1.3 Document model (2026-12-19), `src/model/`. `WoDocument`
  (`read`, `fromPackage`, `body`, `sections`, `paragraphs`, `text`,
  `isModified`, `save`) is a view over the tree of the main part: every
  model object wraps its element, is created on each access and equal to
  another one for the same element; unknown content stays in the tree.
  Blocks (sealed `WoBlock`): `WoParagraph`, `WoTable` (`WoTableRow`,
  `WoTableCell` with blocks, grid, gridSpan, vMerge, widths),
  `WoContentControl` (`w:sdt`, e.g. the table of contents), `WoOtherBlock`.
  `WoSection` with `WoSectionProperties` (page size, margins, columns,
  header and footer parts). Inlines (sealed `WoInline`): `WoRun`,
  `WoHyperlink` (url, anchor), `WoOtherInline`. `WoParagraph.runs` also
  finds runs in hyperlinks, fields, smart tags, insertions and content
  controls, not in deletions. `WoRun.text`: tab `\t`, line break `\n`,
  page break `\f`, objects U+FFFC, no field codes. Direct formatting:
  `WoRunProperties` (bold/italic also set the complex script variant,
  strike, caps, underline, size in half points, colour, highlight, font,
  character style, vertical align) and `WoParagraphProperties` (style,
  alignment, numbering, indents, spacing, keep, page break before, bidi,
  ends section); null means not set, setting null removes it. Changes
  only through the setters (`WoRun.text` refuses runs with other content);
  new elements go to the place the schema order requires (`_rPrOrder`,
  `_pPrOrder`). Elements and attributes are matched by namespace URI (Word
  writes `w14:paraId` and `wp14:paraId`). Note: the xml package fixes the
  namespace URI of a name when it is created, so new nodes are created with
  it. Tests (59 in the VM, 17 also in Chrome): reading and changing a
  document built in memory, expected content of every corpus file, bold on
  every run of every corpus file saved and read again with the same text
  and all other parts byte for byte. Checked with LibreOffice 24.8 (HTML):
  changed text with tab, bold, 20 pt, red, Courier New and centering of the
  first paragraph of every corpus file are shown; images, tables and the
  table of contents are kept. Not yet: inserting, splitting and deleting
  paragraphs and runs (with the editing operations), styles, numbering
  definitions, headers and footers as models.
- ☑ M1.4 Paragraph ids (2026-12-19), `src/model/para_ids.dart`.
  `WoDocument.ensureParaIds()` gives every paragraph and table row (Word
  writes `w14:paraId` on `w:p` and `w:tr`) in all story parts (main part,
  headers, footers, footnotes, endnotes, comments: `storyParts`) a valid id
  that is unique in the whole document; existing ids stay, of equal ids the
  first stays, invalid ones are replaced. Content in `mc:Fallback` is
  skipped (it repeats its `mc:Choice`). Where ids are added, the part
  declares the w14 namespace (its own prefix if it has one; another prefix
  if `w14` is taken) and lists it in `mc:Ignorable`. `newParaId()` for new
  paragraphs; `save()` calls `ensureParaIds()` for a changed document, an
  unchanged one is saved as read. Ids come from `Random.secure()` (fewer
  collisions when several people edit), a seeded `Random` for tests
  (`WoDocument.read(bytes, random: ...)`). `w14:textId` is not touched.
  `para_id.dart` is now a part of the library. New corpus folder
  `test/corpus/libreoffice/` with two corpus files saved by LibreOffice
  24.8 (no paragraph ids at all; LibreOffice binds `wp14` to another
  namespace than Word does). Tests (65 in the VM, 21 also in Chrome): the
  Word files keep all their ids; the LibreOffice files get unique ids in
  all 8 story parts and keep their text; LibreOffice reads them with the
  same text. Word accepts them (proof in Word, M1.5).
- ☑ M1.5 Corpus tests and a round trip tool (2026-12-19). Tool
  `dart run wo_docx:roundtrip [--mode copy|xml|edit|all] [--out DIR] FILE|DIR ...`
  (`bin/roundtrip.dart`): `copy` reads and saves (every part byte for
  byte), `xml` rewrites every XML part from its tree (equal as XML, same
  byte order mark), `edit` goes through the model (every run bold, the text
  of every text-only run set again, paragraph ids added): same body text,
  every run bold, all ids valid and unique, all parts the model did not
  change byte for byte. `--out` keeps the written files. New in the
  library: `woComparePackages(original, written, changedXml:)` (differences
  as lines: missing/new parts, order, bytes, first XML difference) and
  `woIsXmlPartName`. Tests (102 in the VM, 27 also in Chrome): compare
  (`compare_test.dart`), the corpus with all subfolders in the three modes
  (`corpus_roundtrip_test.dart`, uses the tool's `roundTrip()`).
  - Found and fixed: the setter `WoRun.text` wrote `\f` (page break) as a
    control character into `w:t` (invalid XML) and U+2011/U+00AD as
    characters; it is now the reverse of the getter (`w:br w:type="page"`,
    `w:noBreakHyphen`, `w:softHyphen`) and refuses characters XML 1.0 does
    not allow, `\r` and U+FFFC (nothing changed then).
  - Checked with LibreOffice 24.8 (headless, convert to text): all 30
    written files (10 corpus files × 3 modes) give the same text as their
    originals.
  - Proof in Word (Microsoft Word for Mac, now installed; opened by
    AppleScript from Word's own documents folder, so no access dialog): all
    10 originals and 30 written files open without a repair message, and
    every written file gives the same text (`content of text object`) and
    paragraph count as its original. This includes the LibreOffice files
    with the paragraph ids added by `ensureParaIds()` (open question of
    M1.4). Not checked in Word: formatting (bold) of the edit files beyond
    the text; LibreOffice and the tool's own check cover it.
- ☑ M1.6 File → Open and Save in the app, all ports (2026-12-19).
  Decision (user, 2026-12-19): both ways, the file chooser of the system
  and the "other places" of `WxFileStoreDialog` (documents folder, browser
  storage, cloud). Backstage: Open and Save as are pages with "Browse"
  and "Open from other places" / "Save to other places". Commands
  `file.open` (Cmd+O), `file.open_other_places`, `file.save` (Cmd+S; Save
  as if the document has no file), `file.save_as` (Cmd+Shift+S),
  `file.save_other_places`; a name without `.docx` gets it.
  `WoDocumentSession` holds the `WoDocument` (a new document is
  `WoDocument.blank()`) and its file as a `WxFileStoreFile`; title, status
  bar (words) and document information (location, paragraphs, words,
  characters) show it. An opened document takes the place of an untouched
  new one, otherwise: windows/pages model a new window, browser tabs and
  single model in place of the current document (a new browser tab cannot
  receive the file). Errors are shown in a message box.
  - wo_docx: `WoDocument.blank()` (smallest package Word opens: content
    types, package relationships, `word/document.xml` with one empty
    paragraph with id, A4, margins 1 inch); opened by Word and LibreOffice.
    The `xml` constraint is now `^7.0.0` (wxDart Flutter's `flutter_svg`
    allows at most 7.0.1); names with a namespace URI are created with
    `XmlName.parse(name, namespaceUri:)`, the same in 7.0.1 and 7.2.0
    (`XmlName(name, namespaceUri:)` exists only from 7.2). Tests pass with
    both versions (103 VM, 28 Chrome).
  - wxDart (for a wxDart PR): `WxFileDialog.getStoreFile()` and
    `getStoreFiles()` in all ports: the chosen file as a `WxFileStoreFile`
    (Web: reads the picked file, writes as a download, store name "This
    device"; Flutter and Native: the local file), so that both dialogs give
    the same type. New `WxLocalFileStore.fileOf(path)` (throws in a
    browser). wxDart Flutter's `WxFileDialog` had an empty `getPath()`:
    now `getPath`, `getPaths`, `getFilename`, `getFilenames`,
    `getDirectory`, `getWildcard` as in Web, filters in the form
    "Description|*.docx", bytes when compiled for the web, and an error of
    the file picker is logged and reported as wxID_CANCEL (before: an
    unhandled exception, no callback). Native: `getStoreFile(s)` by hand
    (NATIVE_CHANGES.md).
  - wxDart fix (for a wxDart PR): wxDart Flutter never sent
    wxEVT_CHAR_HOOK, so the shortcuts of wxoffice did not work in Flutter.
    Now a `HardwareKeyboard` handler (installed by `WxApp`) sends it before
    the key down event to the top level window of the focused window, or
    of the window in front if nothing has the focus (as in Web); a handled
    event is ignored by the focus handlers of the windows.
  - wxDart Native fix: shortcuts failed with "Handle does not exist in
    wxKeyEventHandlerList" when a child had the focus; the bridge passed
    the event object instead of the bound handler. First a Dart
    workaround; on 2026-12-19 fixed in the generator (key events bind with
    `wxTargetEventHandlerHolder`, see NATIVE_CHANGES.md, Done) and the
    workaround removed. Checked in Native: Cmd+O (also after closing the
    Open dialog), Cmd+O/Cmd+B/Cmd+A and typing with focus in the font box.
  - wxoffice macOS: entitlement `com.apple.security.files.user-selected.read-write`
    (needed by `file_picker` in wxDart Flutter, also without sandbox).
  - Checked: Web (Open by Cmd+O and Browse, Save as download with all
    parts equal to the original by CRC, Save as with a name without
    `.docx`, Save to / Open from the browser storage, Close), Native and
    Flutter on macOS (Open through the system panel, Save as with the
    overwrite question, Save by Cmd+S, parts equal; Flutter: Cmd+B once,
    typing in the font box). Not checked: cloud stores, "other places" on
    the desktop (documents folder), Linux, Windows, mobile, wxDart Flutter
    compiled for the web (writing is not supported there yet).
  - Open: the modified flag
    after saving (with editing, M4).

Goals:
- Open the ZIP (`archive`) and parse `word/document.xml`, styles, numbering, settings (`xml`)
- Document model: sections, paragraphs, runs, tables; everything unknown kept as opaque nodes
- Paragraph IDs: use/assign `w14:paraId` (8 hex digits, unique in the document)
- Save: unchanged parts and nodes stay XML-identical; tests over the whole corpus
- Proof: saved files open in Microsoft Word without repair messages

## M2 — Fonts and deterministic layout ☑
- Tool that extracts compact metric tables (advance widths, kerning) from Liberation, Carlito, Caladea
- Layout engine in twips: runs → words → lines → pages; paper sizes (A4, Letter, Legal, …), margins
- Paragraph properties: alignment, indents, spacing, line spacing, keep-with-next basics
- Hyphenation with existing pattern files (Liang)
- Golden tests: layout results as text/JSON, identical on all platforms

### Steps (one per session)

- ☑ **M2.1 Font metrics** (2026-12-19). `wo_fonts`:
  - `WoTrueTypeFont` (`src/truetype.dart`, pure Dart): reads names,
    `head`, `hhea`, `OS/2`, `post`, `hmtx`, `cmap` (format 4 and 12) and
    pair kerning of the `kern` feature of `GPOS` (pair positioning format 1
    and 2, also inside extension lookups; first subtable per lookup wins,
    lookups add up), or the old `kern` table. Also meant for M11 (local
    fonts).
  - `WoFontMetrics` (`src/metrics.dart`): advances per character, kerning
    per character pair, win/hhea/typo vertical metrics, x and cap height,
    underline and strikeout; `widthOf(text, kerning:)` in font units,
    `unitsToTwips(units, halfPoints)` (integer, halves away from zero).
    Compact binary form (LEB128, zigzag; advances in runs of code points;
    kerning as left/right character classes of equal rows/columns plus a
    sparse matrix). Carlito has about 130 000 kerned character pairs, as
    classes 12–16 KB per style.
  - `tool/extract_metrics.dart` writes `lib/src/metrics.g.dart` (base64,
    142 KB binary, 215 KB source) for Liberation Sans/Serif/Mono, Carlito,
    Caladea in four styles from LibreOffice's fonts, and checks every
    advance and every kerned pair after decoding. `woFontMetrics(family,
    bold:, italic:)` resolves Microsoft names (Calibri → Carlito) and
    decodes on first use.
  - Licenses (from the fonts' name tables): Liberation and Carlito SIL OFL
    1.1 (Carlito with Reserved Font Name "Carlito": web subsets in M3 need
    another name), Caladea Apache 2.0. The tables hold only measurements;
    the notice is in the generated file.
  - Tests: 11 in the VM (with the font files: bundled tables up to date),
    8 in Chrome. Values checked against the known metrics of Arial
    (A = 1366, space = 569, AV = −152) and Courier New (1229).
  - Note for M2.2: Word kerns only when `w:kern` is set (font size
    threshold in half points); recent Word templates set it in the
    document defaults.
- ☑ **M2.2 Lines** (2026-12-19).
  - `wo_docx` `WoDocument.formats` (`WoFormats`, `src/model/format.dart`):
    effective `WoParagraphFormat` and `WoRunFormat` from document defaults,
    the paragraph style chain (`basedOn`, default style), the character
    style chain and direct formatting; theme fonts (`minorHAnsi` → the
    theme's latin font), `w:family` of the font table, `defaultTabStop` and
    `autoHyphenation` of the settings. Toggles (bold, italic, caps, …):
    paragraph style XOR character style, direct formatting wins. `w:ind`
    taken as a whole per level for first line/hanging; tabs merged from
    the lowest level up, `clear` removes. Without styles part: Word's
    defaults (Times New Roman 10 pt, single spacing, widow control).
  - `wo_layout` (now depends on `wo_docx` and `wo_fonts`):
    `woLayoutParagraph` / `woLayoutDocumentParagraph` → `WoParagraphLayout`
    of `WoLayoutLine`s of `WoLayoutBox`es (kind, text, offset in the
    paragraph text, format, metrics, size, x, width, baseline shift);
    `describe()` gives a text form for tests. Greedy breaking after
    spaces, `-`, `–`, `—` and soft hyphens (shown as `-` where the line
    breaks); trailing spaces hang; over-long words broken between
    characters; tabs left/right/center/decimal, default stops, the
    hanging indent as a stop, a tab beyond the right edge starts a new
    line; alignment left/center/right/both/distribute (spaces after the
    last tab); line spacing auto (extra space above the text; below
    it since M7.3), exact,
    atLeast; single = win ascent + descent; capitals, small capitals (4/5),
    super/subscript (2/3, shifted), hidden text skipped, character
    spacing, scale, kerning when `w:kern` ≤ size. Widths: font units of a
    fragment converted to twips once (rounded), then spacing and scale.
  - Fonts without metrics (Aptos in the whole corpus) are measured with
    Liberation Sans/Serif/Mono by the font table's kind; the viewer must
    draw with the same font.
  - Tests: wo_docx 108 VM / 33 Chrome (5 new on formats), wo_layout 27 VM
    / 17 Chrome (15 rules with hand-computed values, every corpus
    paragraph lays out within the width).
  - Assumptions to check in M2.5 against Word: extra space of multiple
    line spacing above the text; where a tab beyond the right edge goes;
    soft hyphen width not counted when deciding the break; per fragment
    rounding.
  - Not yet: paragraph spacing between paragraphs (M2.3), numbering
    (indents, tabs and labels of list levels), tables, drawings (object =
    one em), right-to-left and East Asian text, `w:position` in line
    height.
- ☑ **M2.3 Pages** (2026-12-19). `wo_layout` `woLayoutDocument(document)`
  → `WoDocumentLayout` of `WoPage`s (number, section, size, margins,
  `WoPlacedLine`s with page position, `WoPlacedCell`s); `describe()` for
  tests. `WoSectionProperties.startType` new in `wo_docx`.
  - Sections: `nextPage`, `oddPage`/`evenPage` (empty page in between
    where needed), `continuous` (same page; new left/right margins at
    once, page size and bottom margin with the next page). Without
    section properties: Letter with margins of one inch (Word's defaults).
  - Paragraph spacing: after + before added (Word); contextual spacing
    between paragraphs of the same style; the space before kept on the
    first page and after a page or section break, dropped where text
    flowed onto a new page; the space after the last paragraph on a page
    does not push anything.
  - Breaks: a line fits if its bottom is inside the text area; at least
    one line per page; widow control (two lines at least on each side),
    keep lines, keep with next (chains, plus the first lines of the next
    paragraph), page break before, `\f` in the text. Keeps that cannot be
    met on an empty page are dropped.
  - Tables (simple, for M3; M7 does them properly): rows one after
    another, not split; widths from the grid; text 108 twips inside the
    cell (Word's default cell margin), the table 108 twips left of the
    text; row height = highest cell or `w:trHeight`; cells of vertical
    merges (`continue`) empty.
  - Tests: wo_layout 38 VM / 28 Chrome (11 new on pages with built
    documents: page filling, orphans, widows, keep lines, keep with next
    incl. chains and impossible keeps, page breaks, spacing, sections,
    even page, tables, describe; the corpus: Doc_03 two pages, the others
    one, every line inside the text area).
  - Not yet: headers and footers (text starts at the top margin),
    text columns, footnotes, floating objects, splitting table rows, cell
    margins/table indents of the file, `w:position`.
- ☑ **M2.4 Hyphenation** (2026-12-19), after the user chose among
  proposals (source, languages, loading, Word's rules).
  - New package `wo_hyphen`: `WoHyphenator` (Liang's algorithm,
    patterns and exceptions in TeX notation, `leftMin`/`rightMin`,
    offsets in UTF-16), `woHyphenationPatternsFor(language)` (`de-*` →
    de-1996, `en`/`en-US` → en-us, other `en-*` → en-gb, `fr-*` → fr).
  - Patterns of hyph-utf8 (GitHub tex-hyphen, taken 2026-12-19), one file
    per language in `data/hyph-<id>.woh` (text: the original licence
    header word for word, `wo-hyphen 1`, id, hyphen minimums, patterns,
    exceptions), made by `tool/build_patterns.dart DIR`; sources and
    licences in `data/README.md`. Sizes (gzip): de-1996 36 709 patterns,
    274 KB (122 KB), en-gb 59 KB (30 KB), en-us 34 KB (18 KB), fr 13 KB
    (6 KB). Text instead of the binary form of the proposal: as small
    once the server compresses it, and readable; parsing German takes
    about 30 ms in the VM.
  - `wo_docx`: `WoRunFormat.language` (`w:lang/@w:val` through styles and
    defaults), `WoParagraphFormat.suppressAutoHyphens`, `WoFormats`
    `hyphenationZone` (360), `consecutiveHyphenLimit`,
    `doNotHyphenateCaps`.
  - `wo_layout`: `WoHyphenation` (hyphenator per language, zone, limit,
    capitals; `WoHyphenation.of(document, lookup)` is null without
    `w:autoHyphenation`), parameter of `woLayoutParagraph`,
    `woLayoutDocumentParagraph` and `woLayoutDocument`. A word that does
    not fit is hyphenated at the last allowed place where the part and a
    hyphen fit, if wrapping would leave more than the zone free; only
    words of letters (leading/trailing punctuation allowed) in one run;
    hyphen box of kind `hyphen` with length 0.
  - Tests: wo_hyphen 9 VM / 6 Chrome (Liang's example, minimums,
    exceptions, file format, languages, real words in four languages),
    wo_layout 46 VM / 35 Chrome (zone, limit, capitals, punctuation,
    offsets, a German justified paragraph with the real patterns).
  - Not yet: loading the files in the app (web: on demand, Flutter and
    Native: assets) — with M3, when the app lays out; words across runs;
    hyphenating a first word that is longer than the line (it is broken
    between characters); documents without `w:lang` (Word would use the
    editing language) are not hyphenated. Results can differ from Word,
    whose dictionaries are not open.
- ☑ **M2.5 Golden tests and comparison with Word** (2026-12-19).
  - Golden tests: `tool/golden.dart` lays out every corpus document and
    writes `test/golden/<name>.txt` (`describe(boxes: true)`: per line
    top, left, height, text, baseline and every box as `x+width`) and
    `test/golden/corpus.g.dart` (documents in base64 and the expected
    text), so that `test/golden_test.dart` runs in the VM and in Chrome;
    `golden_files_test.dart` (VM) checks that both are up to date with
    the corpus. After a deliberate layout change: run the tool and read
    the diff of the .txt files.
  - Comparison with Word (Word for Mac, export as PDF by AppleScript):
    `tool/word_compare.dart make OUT.docx` writes a test document (Calibri,
    Cambria, Arial, Times; left, justified, centred, right; kerning; 1.5,
    double and exact spacing; indents; tabs of all kinds; 30 paragraphs
    for page breaks), `swift tool/pdf_lines.swift FILE.pdf` reads the
    lines of the PDF (PDFKit, by character positions),
    `tool/word_compare.dart compare DOC LINES` reports differing line and
    page breaks and the vertical offsets. Result after the fixes: all 225
    lines and 6 pages as in Word, line tops within 0–34 twips (the PDF
    gives glyph boxes, not line tops).
  - Found and fixed with measurements in Word:
    - Line height: win ascent + win descent + GDI's external leading
      (hhea ascender − descender + line gap beyond the win height, above
      the text): Times New Roman 10 pt 230 instead of 221, Arial 230
      instead of 223; Calibri and Cambria unchanged.
    - Between paragraphs Word takes the larger of space after and space
      before, not the sum (in compatibility modes 15, 14, 12 and without
      one). M2.3 had the sum.
    - Justified text in compatibility mode 15 (Word 2013 and later): a
      word that does not fit stays on the line if the spaces shrink by at
      most a quarter and the word overhangs by at most 0.341 of its width
      with the space before it (fits 401 of 402 measured breaks, 3 twips
      off in the other); the spaces then shrink evenly. Not in mode 14,
      12 or without mode, nor for other alignments.
      `WoFormats.compatibilityMode`, `woLayoutParagraph(compressSpaces:)`.
  - Confirmed: per fragment rounding (no line differs), kerning with `w:kern`.
    (Extra space of multiple spacing was taken as confirmed above the text
    here; that was wrong, see M7.3.)
  - Corpus against Word: the line breaks of plain paragraphs agree;
    differences only where layout is not done yet: list labels (Doc_04),
    header and footnotes (Doc_07, LO_07), tab leaders (Doc_08), tables
    (the comparison reads table rows as lines), and Aptos (Doc_03, the
    default font of current Word), for which there is no metric
    compatible free font; it falls back to Liberation Sans, which is
    wider.
  - Not done: comparison with LibreOffice (Word is the reference);
    soft hyphen width and a tab beyond the right edge are still
    unchecked; Aptos stays on the fallback font (see Decisions).
  - Tests: wo_layout 60 VM / 48 Chrome, wo_docx 108 VM / 33 Chrome,
    wo_hyphen 9 VM.

## M3 — Viewer ☑
- Pages in a WxScrolledWindow, word-wise drawing with WxGraphicsContext, zoom, smooth scrolling
- Fonts in the web loaded lazily (`@font-face` with `unicode-range` subsets), never whole fonts at start
- Tables drawn simply; content that is not supported yet shown as a placeholder box
- Same documents look identical in all three ports

### Steps (one per session)

- ☑ **M3.1 Page view** (2026-12-19).
  - `app/lib/view/document_view.dart`: `WxDocumentView`, a
    `WxScrolledWindow` in place of the empty document panel of the main
    window. Lays out the document with `woLayoutDocument` when it is
    shown (`setDocument`, also after Open and New), puts the pages one
    below the other, centred, 20 px apart, with a shadow; draws only the
    pages in view. Every text box is drawn on its own with
    `WxGraphicsContext.drawText` at its position in twips / 15 (96 px per
    inch at 100 %), the top of the text at the baseline minus the ascent
    the port measures (`getTextExtentEx`). Font: the face of the metrics
    (Carlito for Calibri, Liberation Sans for Arial and Aptos, …) with
    the generic family as fallback, size in pixels, bold, italic, text
    colour.
  - wxDart change (for a wxDart PR): `WxFont` gets a face name as in
    wxWidgets — `faceName` in the constructors, `getFaceName()`,
    `setFaceName()` — in Web (first in the CSS font list) and Flutter
    (font family, the generic family as fallback); Native generated by
    the user (`NATIVE_CHANGES.md`: two remarks open, UTF-8 in the
    constructor and `setFaceName` returning `void`).
  - Tested: Web (Doc_03 on two pages, scrolling, bold, italic, colour,
    centring; the compare document of M2.5), Flutter and Native on macOS
    (the compare document). Not tested: Windows, Linux.
  - Seen: in the browser neither Carlito nor Calibri is available, so the
    fallback is wider and words run into each other (M3.2); Flutter on
    this Mac finds Calibri. Platform kerning and ligatures inside a word
    are not those of the layout yet (M3.5).
  - Not yet: status bar page count, zoom, decorations, tables.
  - wxDart Native fix (for a wxDart PR, bridge `core.cpp`): Quit (Cmd+Q,
    Dock) crashed every wxDart Native app on macOS; now it closes the
    windows as their close buttons do (details in `NATIVE_CHANGES.md`).
- ☑ **M3.2 Fonts** (2026-12-19).
  - The 20 font files (Liberation Sans/Serif/Mono, Carlito, Caladea, each
    regular, bold, italic, bold italic; 7.1 MB) in `app/lib/assets/fonts`,
    unchanged from LibreOffice 24.8.4.2, the files `wo_fonts` measured;
    licences `OFL.txt` and `Apache-2.0.txt`, sources in `README.md`. The
    hyphenation patterns as `app/lib/assets/hyphen`, a link to
    `packages/wo_hyphen/data` (one copy; Flutter and `web_build.sh`, with
    `cp -RL`, follow it). Assets in `pubspec.yaml`; `web_build.sh` copies
    `lib/assets` to `build/html/assets`.
  - `app/lib/view/resources.dart`: `WxBundledResources` — the font file of
    a metric family and style, `loadFont()`, `hyphenatorFor(language,
    onLoaded)`. Each file is loaded once for the app, only when a document
    needs it. `WxDocumentView` loads the fonts of the boxes after the
    layout and drops its fonts and ascents measured with the fallback when
    they have arrived; it passes `WoHyphenation.of` to the layout and lays
    the document out again when patterns arrive (`_layoutDocument`).
  - wxDart change (for a wxDart PR): `WxFont.addPrivateFont(filename)` as
    in wxWidgets, and `WxFont.loadPrivateFont(filename)` (a Future: Web
    and Flutter load in the background and refresh all windows when the
    font can be used). A relative name is in the assets. Web: download,
    `FontFace` with family, weight and style read from the file
    (`common_non_native/gdi/font_file.dart`), `wxc.js` `fetchBytes`,
    `addFont`. Flutter: `rootBundle`/file, `FontLoader`. Native: bridge
    `core.cpp` `wxFontAddPrivateFont` — Core Text on macOS, because
    wxWidgets only takes files from `Contents/Resources/Fonts` there;
    `wxFont::AddPrivateFont` elsewhere (`NATIVE_CHANGES.md`).
  - Tested on macOS in all three ports: the compare document of M2.5 and a
    copy with `w:autoHyphenation` (en-US patterns loaded, lines laid out
    again, "jus-tified", "typog-raphy"). Web loads only the five files the
    document uses. Not tested: Windows, Linux (Native there uses
    `wxFont::AddPrivateFont`).
  - Not done: smaller files for the web (WOFF2, `unicode-range` subsets;
    needs fonttools, not installed) — Carlito is 0.6–0.8 MB per style;
    Aptos still falls back to Liberation Sans.
- ☑ **M3.3 Zoom and navigation** (2026-12-20).
  - Zoom: `WxDocumentView.setZoom(percent)` keeps the text at the top of
    the view in place (page and offset on it in twips). View tab: combo,
    zoom in/out, 100 %, fit page and fit width (toggles; they follow the
    size of the view until another zoom is chosen, `WoZoomFit` in
    `WoEditorState`). Status bar: zoom out, a slider as in Word (100 % in
    the middle, 10–100 % left, 100–500 % right), zoom in, percentage.
    Range 10–500 % (`woZoomMin`, `woZoomMax`); zoom out goes below the
    first step to 10 %.
  - Status bar: "Page n of m" (the page in the middle of the view, from
    scroll events and every scroll of the view itself; "m…" while the
    layout runs); the page count also in the document information.
  - Keys (the view takes the focus when clicked): Page Up/Down by the
    height of the view, Up/Down by 20 px, Home/End to the top or bottom
    of the current page, Cmd/Ctrl+Home/End to the start or end of the
    document. Handled by the view itself (M4 replaces them with caret
    movement).
  - Layout in the background: `WoLayoutJob` in `wo_layout`
    (`step(blocks)`, `pages`, `isDone`; `woLayoutDocument` runs a job to
    the end), with paragraph layouts made when first needed, so the
    result is identical (test `layout_job_test.dart` on the corpus, in
    steps of one block). The view lays out in slices of 12 ms from a
    timer, shows the pages as they come and loads their fonts.
  - Measured on macOS with 1001 pages (Doc_03 a thousand times, 1.2 MB),
    release builds:

    | Port | first page | layout in all | slices | longest slice | reading the file |
    | ---- | ---------- | ------------- | ------ | ------------- | ---------------- |
    | Web (-O2) | 15 ms | 724 ms (1118 ms until done) | 60 | 15 ms | one block of 4.5 s (reading and everything before the layout) |
    | Flutter | 12 ms | 507 ms (594 ms) | 42 | 15 ms | 1691 ms |
    | Native | 16 ms | 469 ms (578 ms) | 39 | 16 ms | 1629 ms |

    The layout never blocks the window for more than about 16 ms. What
    blocks is `WoDocument.read` (Dart VM: 1.6 s read, 0.3 s layout):
    open, to be looked at with the document model (M4 at the latest).
  - wxDart fix (for a wxDart PR), wxDart Flutter `WxScrolledWindow`:
    `getViewStartPixels()` threw before the window had been built (no
    scroll position attached); now it returns the position set so far,
    and `scroll()`/`scrollPixels()` before the first build are applied
    after it (wxWidgets allows both at any time).
  - Tested on macOS with a document of 101 pages (Doc_03 a hundred
    times) in Web, Flutter and Native: page count, Page Down, fit page,
    fit width, slider, zoom keeping the page; Web also resizing with fit
    width and Cmd+Home/End. Not tested: Cmd+Home/End in Flutter and
    Native (the test tool sent the keys without the Command key), Windows,
    Linux.
- ☑ **M3.4 Decorations and objects** (2026-12-20): underline (kinds), strike,
  highlight, shading, tab leaders, table cell borders and backgrounds,
  placeholder boxes for images and drawings, list labels as far as the
  layout has them.
  - Model (wo_docx): `WoRunFormat.underlineColor` and `.shading`,
    `WoParagraphFormat.shading` (`w:shd`: fill, or the colour of a solid
    pattern); `WoBorder`/`WoBorders` records, `woBorderVisible`;
    `WoFormats.tableBorders(table)` (direct `w:tblBorders`, then the table
    style chain); `WoTableCell.borders` (`w:tcBorders`, `start`/`end` as
    left/right) and `.shading`; `WoRun.objects`: one `WoObject` (kind,
    width, height in twips, floating) per U+FFFC, sizes from `wp:extent`
    (635 EMU = 1 twip) or the VML style (`width:72pt`). Tests in
    `test/decoration_test.dart`.
  - Layout (wo_layout): inline drawings are as wide as given and raise the
    line's ascent to their height (`WoLayoutBox.object`, `.objectHeight`);
    floating drawings take no space (not placed yet); objects without a
    size stay one em. Tab boxes carry the leader of their stop
    (`WoLayoutBox.leader`). `WoPlacedCell.borders`: per cell the cell's own
    edges, else the table's outer edge or `insideH`/`insideV`. Golden of
    Doc_06 changed deliberately (two 3000×2250 twip images: line height
    from 321 to 2675 twips). Tests in `test/decoration_layout_test.dart`.
  - View: backgrounds first (cells, paragraphs from indent to indent, text
    shading and highlight over ascent+descent of the font), then text, tab
    leaders, object placeholders (grey box with a cross, the size of the
    drawing), underline and strike, cell borders last. Lines are filled
    rectangles (wxPen has integer widths only), at least 1 px; underline
    position and thickness, strike position and size from the font's
    metrics; neighbouring boxes with the same underline are joined so
    patterns run on; `words` leaves out spaces, trailing spaces are not
    decorated. Leader dots and hyphens are small rectangles at the advance
    of `.`/`-`/`·` from the metrics (Flutter drew `·` narrower than the
    metrics say, and whole-pixel text extents made dots drift).
  - Fixed on the way: the ascent for drawing text is now height − descent −
    externalLeading. wxWidgets on macOS (wxDart Native) includes the
    leading in the height, so Native drew all text a few pixels too high;
    Web and Flutter report 0 leading and are unchanged. Not a wxDart bug
    (wxWidgets behaves that way).
  - Open: images themselves, floating drawings and text wrap, paragraph
    borders, conditional table style formatting (first row, banding),
    conflicts between neighbouring cell borders (both are drawn; Word picks
    one), list labels (the layout has no numbering yet).
  - Tested with a generated document (all underline kinds, strike, double
    strike, highlight, text and paragraph shading, four leaders, an inline
    image, a table with style-less borders, a cell with own red dotted
    borders and shaded cells) in Web, Flutter and Native on macOS. Not
    tested: Windows, Linux.
- ☑ **M3.5 The same in all ports** (2026-12-20): screenshots of the corpus in Web,
  Flutter and Native compared; text drawn glyph by glyph where the
  platform's kerning or ligatures differ from the layout; touch devices
  (wxDart Web enlarges fonts there); Windows and Linux.
  - Cause of the differences, measured in the browser: with
    `fontKerning = 'none'` the canvas gives exactly the widths of the
    layout (must 30.06 / 30.1 px, To 14.87 / 14.9, Tokyo 35.91 / 35.9);
    the ports kern by default, the layout only where the run has
    `w:kern`. Ligatures (ff, fi) change a word by about 0.4 px.
  - `WxDocumentView._drawBox`: a word is drawn whole unless
    `_drawnAsLaidOut` says no — character spacing or scaling (`w:spacing`,
    `w:w`, which drawText cannot do), or no kerning in the layout while
    the font's kerning pairs in the word add up to half a pixel or more at
    the current zoom. Then each character is drawn at its position from
    the metrics (advance, kerning if the run kerns, scale, spacing).
    Decided from text and metrics only, not from extents measured by the
    port (whole pixels, Web truncates 29.89 to 29), so all ports decide
    alike: the compare document of M2.5 draws 483 words whole and 49 one
    character at a time (To, AV, Tokyo, Wa, …) in Web, Flutter and Native.
  - Compared: the compare document and the decoration document of M3.4 in
    all three ports on macOS: same line breaks, the first line 572–573 px
    long in each; Doc_03 in Web.
  - Touch devices: the page text keeps the size of the layout because
    wxDart no longer enlarges text drawn with `WxDC`/`WxGraphicsContext`
    (see the wxDart change below). On a
    touch device the window starts with fit width (`WoZoomFit.width` in
    the `WxMainFrame` constructor; `setDocument` refits for the pages of
    the new document). The status bar hides language, word count and then
    the zoom slider when it is too narrow (phone). Tested in Web with the
    mobile viewport (375×812).
  - wxDart change (for a wxDart PR): text scaling alike in Web and
    Flutter. Controls enlarge their text, text drawn with `WxDC` and
    `WxGraphicsContext` keeps the size of its font. Web: the touch
    enlargement (15/13) applies only to DOM controls (`WxFont._css`), the
    canvas uses `_canvasCss` without it. Flutter: `Text` widgets follow
    the text size of the system as before; the size estimates of controls
    (`WxWindow.getTextExtent`, `_wxThemeTextSize`) now include it. New
    `double WxApp.getTextScale()` in all ports, like `isTouch()`/`isDark()`:
    Web 15/13 on finger devices or 1, Flutter the system's text scaler,
    Native 1. The controls of wxDart that draw their labels with a DC
    (ribbon, `WxHeaderCtrl`, data view renderers and tile list, the menu
    bar of wxDart Flutter) scale their fonts with it (`_wxControlFont`,
    `lib/common/control_font.dart`). Not part of wxWidgets (there the
    system does it). Tested on macOS in Web (desktop and mobile viewport),
    Flutter and Native; a large system text size in Flutter on iOS or
    Android was not tested.
  - Not tested: Windows and Linux (no such machine in this session) — see
    the open item below.
  - Found, not done:
    - wxDart: `WxGraphicsContext.getTextExtent` returns an integer
      `WxSize`; wxWidgets gives doubles (`GetTextExtent(text, &w, &h,
      &descent, &leading)`, `GetPartialTextExtents` with `wxArrayDouble`).
      Native is generated (generator change). Not needed by wxoffice now.
    - wxDart: `WxSizer.show(window)` exists only in Web; Flutter and
      Native lack it (the API is not identical). wxoffice uses
      `WxWindow.show` instead.
    - wxoffice on a phone: the File tab (backstage) is cut off on the
      right.

## M4 — Editing ☑
- Caret, selection with mouse and keyboard, typing with WxTextInputClient (IME, on-screen keyboards)
- Split/merge paragraphs, delete; all through model operations
- Undo/redo on the same operation units that will later become CRDT updates
- Save edited documents: only edited nodes change

### Steps (one per session)

- ☑ **M4.5 Saving edited documents, asking on close** (2026-12-20).
  M4 is complete; cut, copy and paste come with M5 (clipboard).
  - Proof that only edited paragraphs change:
    `wo_docx/test/corpus_save_test.dart` types (character by character,
    through `WoHistory`) into every third paragraph of every corpus file,
    splits every second of them, saves and compares the zip:
    - every part that is not a story part keeps its bytes;
    - every other story part is equal apart from the paragraph ids that
      saving adds (decision of M1.4);
    - in the main part every block that was not edited is equal and in
      order, root attributes and existing paragraph ids are kept;
    - the edited paragraphs read back with the typed text.
  - Word (Microsoft Word for Mac, AppleScript): all 10 written files open
    without a repair message. Without the typed markers their text equals
    the original's, and the paragraph count is the original's plus the
    splits.
  - Asking on close:
    - `_closeCurrentDocument(then)` asks "Do you want to save the changes
      to …?" with Save, Don't save, Cancel; `then` runs only after Don't
      save or a successful save.
    - Saving waits for the file dialog and the write (`_save` returns
      whether it was written). Cancel in the file dialog, or a failed
      write, keeps the document.
    - Every way of closing goes through it: the close button, Close in
      the File tab, Cmd/Ctrl+W, a new or opened document in place of the
      current one (phones, browser tabs).
  - Quitting:
    - The app binds `wxEVT_QUERY_END_SESSION`: Quit on macOS, logging off,
      and in wxDart Web leaving the page (reload, tab closed).
    - With unsaved changes it vetoes, and every window with changes asks
      as above. In the browser, the browser asks first whether to leave;
      after "Stay" the question of wxoffice is waiting.
    - Without changes nothing is vetoed. In wxDart Web this also fixes a
      bug: before, leaving the page with an untouched document made the
      browser ask, because closing replaced the document and vetoed.
  - Found and fixed in wxDart:
    - Web, Flutter: `bindQueryEndSessionEvent()`/`bindEndSessionEvent()`
      were missing (only the event types existed).
    - Web: leaving the page now sends `wxEVT_QUERY_END_SESSION` to the app;
      without a handler the main window gets a close event as before (as
      `wxApp::OnQueryEndSession` does). Flutter does not send it yet.
    - Web, Flutter: the No button of a `WxMessageDialog` with Yes, No and
      Cancel did nothing; now it ends the dialog with `wxID_NO`, as
      `wxGenericMessageDialog`.
    - Flutter: `setYesNoCancelLabels()` and the other label setters of
      `WxMessageDialog` did not change the buttons.
    - My first attempt reported leaving the page through
      `WxCloseEvent.getLoggingOff()`; wxWidgets asserts on that call for a
      close event (only end-session events have it), so it was replaced
      by the end-session event.
  - Found in wxoffice: `uses-material-design: false` in the pubspec left
    the Flutter build without the Material icon font, so the dialog icons
    of wxDart Flutter were "?" boxes; it is true now.
  - Tested on macOS:
    - Web (Chrome): the question; Cancel; Don't save (new empty
      document); Save then Cancel in the file dialog; leaving the page
      with and without changes, simulated with a `beforeunload` event.
    - Flutter: the question with icon and labels; Save into a new file,
      then the window closes; Don't save.
    - Native: the question as a macOS sheet; Cancel; Cmd+S then Cmd+W
      without a question; Quit with changes asks, then the app ends.
  - Not tested:
    - Saving in Web (a download; only Cancel was tried).
    - Several windows with changes at Quit (all of them are asked to
      close at once).
    - Quit in wxDart Flutter.
    - Windows, Linux, phones.
  - Limits:
    - wxDart Flutter sends no end-session event, so Quit (Cmd+Q) will
      not ask there (not tried).
    - After the questions at Quit, windows without changes stay open;
      Quit again ends the app.

- ☑ **M4.4 Typing** (2026-12-20).
  - Layout: `WoLayoutJob(document, reuse: oldJob, changed: paragraphs)`
    takes the lines of every paragraph from the old job that is not in
    `changed` (cache by paragraph and width, also in table cells); edits
    put new paragraphs in place of changed ones, so after an edit only
    they are broken into lines and the pages re-paginated. Style or
    hyphenation changes must lay out without reuse. Test in
    `layout_job_test.dart`: edits and undo on every corpus file, each
    result equal to a fresh layout. 3000 paragraphs (173 pages), one typed
    character: 5 ms instead of 135 ms (Dart VM).
  - Command `edit.insert_text` (parameter `text`), executed by the char
    events of the view; typing replaces the selection. Typing undoes as
    one step as long as the caret stays where the last character left it
    (moving it, or a save, starts a new step); a page break is a step of
    its own. Keys: Shift+Enter line break, Cmd/Ctrl+Enter page break, Tab
    a tab (the view has `wxWANTS_CHARS`, without it wxWidgets moves the
    focus in Native), Option/Ctrl+Backspace and +Delete delete words
    (commands `edit.delete_word_backward`/`_forward`; forward to the word
    end on Apple, to the next word start elsewhere, as in Word).
  - `WxDocumentView` implements `WxTextInputClient`: the text the input
    method sees is the caret paragraph; the composition is drawn over the
    page (white box, underlined, generic font, not part of the layout)
    and confirmed text arrives as char events. A click during a
    composition ends it. The statistics in the status bar are counted
    400 ms after the last change, not on every key.
  - Tested on macOS: Web (Chrome: typing, umlauts, emoji, Tab, Shift+Enter,
    Cmd+Enter, word delete, typing over a selection, merged undo, a
    composition simulated with DOM events), Native and Flutter (typing,
    Tab, dead keys, Option+Backspace, undo/redo). Not tested: a real IME
    (Japanese, Chinese), Windows, Linux, touch and on-screen keyboards.
  - Limits: Native gets no compositions (only char events, wxDart Native
    has no text input client yet); the composition is not laid out with
    the text, so the text after it does not move aside.

- ☑ **M4.3 Undo, redo and the first editing keys** (2026-12-20).
  - `WoHistory` (`wo_docx/lib/src/model/history.dart`): `transact(label,
    body, selection:, mergeKey:)` runs edits applied with
    `history.apply(edit)` as one `WoTransaction` (the unit that will be
    sent to other editors, M8); a transaction that throws is undone at
    once. `undo()` returns the selection before the transaction (as the
    caller gave it), `redo()` the caret after it. Transactions with the
    same merge key that follow each other merge (Backspace pressed again
    and again undoes as one, as in Word; typing will use it in M4.4), but
    never across a save. `version` names the state; `isModified` is
    `version != saved version`, so undoing everything since the save
    makes the document unmodified again; `markSaved(version)` takes the
    version from before the asynchronous write. Listeners for every
    change of the history.
  - App: `WoDocumentSession.history`; `isModified` comes from it (the
    question on closing is M4.5). Commands `edit.undo` (Cmd/Ctrl+Z) and
    `edit.redo` (Cmd/Ctrl+Y), enabled only when there is something to
    undo or redo; the ribbon follows the history through
    `notifyStateChanged`. The editing keys of the view execute commands
    (Backspace `edit.delete_backward`, Delete `edit.delete_forward`, Enter
    `edit.new_paragraph`; no shortcuts, which would take these keys from
    the text fields of the ribbon); `commands/text_edits.dart` turns the
    selection of the view into transactions (a selection is deleted, at a
    paragraph boundary the paragraphs are joined, Enter deletes the
    selection and splits). Where the model refuses (a selection from the
    body into a table cell) the status bar says so and nothing changes.
    `WxDocumentView.showChange(selection)` lays the document out again,
    300 ms at once so that the view does not jump, then in slices; the
    whole document for now (M4.4: only from the changed paragraph).
  - Found and fixed: disabled small tools of the ribbon looked enabled.
    `WxBitmapBundle.makeDisabled` only takes the colours away (as
    `wxBitmap::MakeDisabled` in wxWidgets, `ConvertToGreyscale`), and the
    lines of our icons are grey anyway. `wxArtBitmap(disabled: true)`
    draws the lines lighter (darker in dark mode); the ribbon sets it as
    the disabled bitmap of every tool. Not a wxDart bug: the ports do what
    wxWidgets does.
  - Tests: `history_test.dart` (6, also in Chrome): transactions of
    several edits, rollback on an exception, merging and the saved state,
    redo dropped by a new edit, listeners, no nesting; all 143 tests of
    wo_docx pass. Tested in wxDart Web (Chrome), Flutter and Native on
    macOS with Doc_03: Enter, Backspace across the paragraph end and
    within text, Delete of a word selection and of a character, undo of
    each step with the selection restored, redo; Undo/Redo greyed out and
    enabled as they should be (in Native also checked by the missing
    hover highlight of the disabled tool). Not tested: Windows, Linux,
    touch, long documents (the whole layout after every key), dark mode
    icons.
  - Not yet: "Undo Typing" style labels in a tooltip or menu, an undo
    limit, the modified state shown in the window (macOS: the dot in the
    close button; there is no wxDart call for it yet), Cmd+Shift+Z as
    Redo on macOS (the registry knows one shortcut per command).

- ☑ **M4.2 Model operations** (2026-12-20), `wo_docx/lib/src/model/edit.dart`.
  - `WoDocument.apply(WoEdit)` with `WoInsertText` (formatting of the
    run of the character before; of the first run at the start; in a
    paragraph without runs a new run with the formatting of the paragraph
    mark, without its revision marks; `\t \n \f` U+2011 U+00AD as with
    `WoRun.text`), `WoDeleteText` (within a paragraph, or across
    paragraphs of the same container: everything between them, tables
    too, goes, the paragraphs are merged; the merged paragraph keeps the
    properties of the first, the section break of the last) and
    `WoSplitParagraph` (new paragraph after it with a new `w14:paraId`
    and a copy of the properties; a section break moves to the new
    paragraph; runs and wrappers (hyperlink, smart tag, inserted
    revision, custom XML) are split, a simple field or content control
    stays whole in the first part; bookmarks and other content without
    text at the point stay in the first paragraph). Merging is
    `WoDeleteText` from the end of one paragraph to the start of the
    next. `WoTextPoint` = (paragraph, offset), the offset as in
    `WoParagraph.text` (and `WoTextPosition` of `wo_layout`).
  - Edits work at the level of the children of runs: `w:t` is cut or
    split, a tab, break or drawing is one character; neighbouring `w:t`
    are joined, `xml:space="preserve"` added where needed. A run that
    loses all its text goes (with a hyperlink that loses all its runs),
    but a paragraph keeps its last run, for the formatting of what is
    typed next. Wrong offsets, text that cannot be run text and
    deletions across containers throw `WoDocxException` before anything
    changes.
  - Undo: `WoChange` (returned by `apply`) keeps the nodes of the changed
    paragraphs before the edit and the nodes after it, and swaps them on
    `undo()`/`redo()`: the XML is restored exactly (the edit itself works
    on copies). `caret` gives the caret position in the current state,
    `paragraphs` the changed paragraphs (to lay them out again). Changes
    are undone in reverse order (an undo stack, M4.3). Decision: the
    inverse is a snapshot of the paragraphs, not an inverse operation;
    exact and simple, and paragraphs are small. For the collaboration
    (M8) the edits themselves are the operations sent; undo of remote
    changes is to be designed then.
  - Fixed on the way: `WoDocument.newParaId()` gave every paragraph
    without an id one (it called `ensureParaIds()`), a change outside the
    edit; it now only collects the ids in use, and `save()` gives the
    missing ones as before. A split still declares the w14 namespace on
    the root of the part where needed (stays after an undo; harmless).
  - Tests (137 in the VM, `edit_test.dart` also in Chrome): insert,
    delete, split, merge in many cases (formatting, tabs, breaks, empty
    paragraph, drawings, hyperlinks, bookmarks, tables between, section
    breaks, refused input), undo and redo to the exact XML;
    `corpus_edit_test.dart`: in every paragraph of every corpus file
    insert, split, merge, delete, then undo everything (body XML equal to
    the original), redo, save and read again (same text). Round trip tool
    unchanged (30 passed).
  - Checked with LibreOffice 24.8: all 10 corpus files with an insertion
    and a split in every paragraph, saved and converted to text, give the
    expected paragraphs (apart from how LibreOffice writes bullets, table
    cells and footnote references). Not checked in Word yet (M4.5).
  - Not yet: next style after a split at the end of a heading (Word's
    `w:next`, with M5 styles), numbering of split list paragraphs is kept
    as copied properties (as in Word), edits in headers, footers and
    footnotes (the model covers the body only).
- wxDart Flutter fix found with M4.1 (2026-12-20, `lib/flutter/windows/window.dart`,
  for the wxDart PR): two clicks within 500 ms anywhere in a window gave a
  LeftDClick (now only near the first click, 4 px with a mouse, with the
  same button); the release of the right or middle button was reported as
  LeftUp (Flutter gives no buttons on release; now the pressed ones);
  captureMouse()/releaseMouse() rebuilt the whole app on every click (now
  only the flag; Flutter sends the events of a drag to the window anyway).
  The rebuild did not lose drag events in a test; the false double click
  was the cause of the drag ending early in M4.1. Tested in Flutter macOS
  (drag, double click, two quick clicks at different places); the header
  control and drag source, the other users of captureMouse, not tested.

- ☑ **M4.1 Caret and selection** (2026-12-20).
  - wo_layout, `src/caret.dart`: `WoTextPosition` (paragraph and UTF-16
    offset in `WoParagraph.text`; `upstream` for the end of a wrapped
    line, ignored by `==`), `WoTextMap` over the pages of a layout (grows
    with a `WoLayoutJob` through `update()`; paragraphs in the order of
    their first line, table cells row by row): `caretRect` (page, x, top
    and height of the line's fonts), `positionAt` (hit test: the line in
    the column or cell at x first, then the nearest; the nearest boundary
    on it, x from the shared metrics of the box, justified spaces share
    their width), `selectionRects` per page (paragraph marks and line
    breaks get a quarter of the line height), moving by character
    (surrogate pairs as one), word (start of the next word, end of the
    word as on macOS, start of the word), line start and end, paragraph,
    `lineAbove`/`lineBelow` with a goal x (next line in the column at the
    goal, also across pages), `wordAt` for double clicks. Lines without
    boxes (empty paragraphs) have the caret at the indent or the centre
    or right edge as aligned. 12 tests (`test/caret_test.dart`), also in
    Chrome.
  - App, `WxDocumentView`: caret at the start of a new or opened document
    (the view gets the focus); blinks every 530 ms while focused; a line
    of one pixel (more from 200 %). Selection light blue behind the text,
    grey without focus. Click, Shift+click, drag (also above and below
    the view, which scrolls), double click (word with its spaces). Keys:
    Left/Right, word with Ctrl or Option, line with Cmd (macOS), Up/Down
    keeping the column, paragraph with Ctrl/Option+Up/Down, document with
    Cmd+Up/Down, Home/End and Ctrl/Cmd+Home/End, Page Up/Down (the view
    scrolls by its height and the caret keeps its place in the view); with
    Shift they extend the selection, without it Left/Right collapse a
    selection. The modifiers are read from the keys (Cmd is `metaDown`),
    not from the platform, because `wxIsMac()` is false in wxDart Web on a
    Mac. The caret is scrolled into view. Command `edit.select_all`
    (Cmd+A, ribbon) selects the text laid out so far. A new layout of the
    same document (patterns loaded) keeps caret and selection.
  - Tested on macOS with Doc_03 in Web, Flutter and Native: click,
    Shift+End, double click, drag across paragraphs, Up/Down, word moves,
    Cmd+A, Cmd+End onto page 2, blinking. Not tested: Windows, Linux,
    touch devices (a tap places the caret; dragging on touch scrolls or
    selects as the port sends it), tables beyond the unit tests, long
    documents while the layout still runs.
  - Fixed on the way: wxDart Flutter may not send the last motion before
    the button is released, so the release also sets the end of a drag;
    a double click ends the drag of its first click.
  - wxDart change (for a wxDart PR): `WxApp.usesCommandKey()` in all
    ports (user's decision: a method of `WxApp`, not a global function;
    `wxIsMac()` stays false in a browser): whether shortcuts use the
    Command key. Web: the platform of the browser (Mac, iPhone, iPad);
    Flutter: macOS and iOS, also in a browser; Native: macOS and iOS
    (`NATIVE_CHANGES.md`). The ribbon tooltips use it: in wxDart Web on a
    Mac they showed "Ctrl+B" for Cmd+B, now "⌘B" (checked in Web; Flutter
    and Native analyzed only, they gave the same as `wxIsMac()` before).
  - Found, not done (wxDart): `WxWindow.refreshRect` is missing in wxDart
    Flutter (Web has it as a full refresh). The caret blink repaints the
    visible pages; fine so far, `refreshRect` would limit it in Native.

## M5 — Formatting ☑
- Character and paragraph formatting from the ribbon, styles gallery, page setup
- Clipboard and drag & drop of plain UTF-8 text (later RTF and the own format)

### Steps (one per session)

Proposed 2026-12-20 (may change as the work shows):
- ☑ M5.1 Character formatting (2026-12-20)
  - Model (`wo_docx`, `format_edit.dart`): `WoCharacterFormat` (bold,
    italic, strike, underline, verticalAlign, font, fontSize in half
    points, color `RRGGBB`/`auto`, highlight name; null = unchanged) and
    the edit `WoFormatText(start, end, format)`. It splits the runs at the
    ends, formats the runs in between (also in hyperlinks and other
    wrappers, in tables between the ends) and the paragraph marks inside
    the range, and joins neighbouring runs with equal properties again
    (only runs of plain text, tabs and breaks; field runs stay apart).
    Values describe the result: direct formatting is written only where
    the styles do not give the value already (bold in a heading writes
    nothing; not bold there writes `w:b w:val="0"`; back to the style's
    value removes it). Toggles write both `w:b`/`w:bCs` etc., sizes
    `w:sz`/`w:szCs`, a font all four `w:rFonts` attributes (theme fonts
    removed), a colour drops theme attributes. Elements are inserted in
    schema order. Invalid values throw `WoDocxException` before a change.
  - App: the commands of the Font group (font, size, grow/shrink in Word's
    steps, B/I/U, strikethrough, super/subscript, highlight with Word's 16
    highlight colours, font colour, clear formatting) call
    `formatCharacters()` of the window; one undo step "Format" per command
    (`woFormatText` in `text_edits.dart`). With nothing selected the format
    is kept for the text typed next (in the typing transaction, as Word);
    it goes when the caret moves. Typed text otherwise takes the
    formatting of the run before it (unchanged from M4.4).
  - The ribbon shows the formatting of the selection (`woFormatOf`): a
    toggle is pressed where all selected text has it; font name and size
    are empty where the selection is mixed; with nothing selected the
    formatting of the character before the caret (in an empty paragraph,
    of the paragraph mark). `WxDocumentView.onSelectionChanged` reports
    caret moves; the ribbon is updated only when the shown values change.
  - Clear formatting takes away bold, italic, underline, strikethrough,
    super/subscript, colour and highlight; font and size stay (Word also
    removes the rest of the direct run formatting and character styles).
  - Tests: `format_edit_test.dart` (11: split and join, schema order, style
    values, theme colour, font/size/highlight/superscript, across
    paragraphs with marks, tables between, hyperlinks and fields, refused
    values, typing after formatted text); `corpus_edit_test.dart` formats
    every corpus document as a whole and a third of every paragraph, undoes
    to the exact XML, redoes, saves and reads back. wo_docx 175 tests (also
    in Chrome for the edit tests), analyze clean in all packages and the
    app (Web, Flutter, Native).
  - Checked by hand in Web, Flutter and Native (macOS): Cmd+B while typing,
    italic/underline/strikethrough of a selection, font colour, highlight,
    grow font, undo/redo and the ribbon state at the caret. Not tested:
    Windows, Linux, phones; the paragraph formatting commands still only
    change placeholder state (M5.2).
  - Limits: change case is not implemented yet; colours other than the
    menu's, character styles, complex script and East Asian fonts apart
    from setting all four font attributes; no font dialog yet.
- ☑ M5.2 Paragraph formatting (2026-12-20)
  - Bullets and numbering were taken out of this step: the layout draws
    no list labels and does not know the indents of list levels yet, and
    switching a list on needs a numbering part; they are now M5.3.
  - Model (`wo_docx`, `paragraph_edit.dart`): `WoParagraphSettings`
    (alignment, indentLeft/Right, indentFirstLine (negative: hanging),
    indentSteps, spaceBefore/After, lineSpacing with lineRule, shading;
    null = unchanged) and the edit `WoFormatParagraphs(start, end,
    settings)`. It formats every paragraph of the range (in tables between
    too; the paragraph of the caret for an empty range). A range that ends
    at the start of a later, non-empty paragraph leaves it out, as Word
    (an empty last paragraph is in: Select all ends there). As with
    characters, values describe the result: direct formatting only where
    the style gives another value, removed where it gives the same.
    Setting a value removes what would win over it in Word (`leftChars`,
    `firstLineChars`/`hangingChars`, `beforeLines`, `beforeAutospacing`,
    …); firstLine and hanging exclude each other; theme attributes of a
    shading go; an emptied `w:ind`/`w:spacing`/`w:pPr` goes. Increase and
    Decrease indent (`indentSteps`) move each paragraph's own left indent
    to the next multiple of the default tab stop, not below 0.
    `_paragraphsFromTo()` and `_orderedEnds()` are shared with
    `WoFormatText`.
  - App: alignment (Ctrl/Cmd+L/E/R/J; a second Cmd+E/R/J goes back to
    left, as Word), Increase/Decrease indent, line spacing menu (in lines,
    rule auto), shading, and the four spin buttons of the Layout tab
    (indents, spacing before/after) format the paragraphs of the selection;
    one undo step "Paragraph". The ribbon shows the alignment where all
    paragraphs agree (no button pressed otherwise); the spin buttons show
    the values, those of the first paragraph where they differ
    (`woParagraphFormatOf`).
  - Formatting that changes nothing makes no undo step (character and
    paragraph formatting; the spin button sent its value twice, once on
    typing and once on Enter). Selections of more than 5000 runs or
    paragraphs count as mixed in the ribbon.
  - Tests: `paragraph_edit_test.dart` (9: alignment with undo/redo, style
    values, indents and hanging in schema order, indent steps per
    paragraph with the left-out last paragraph, spacing that wins over
    twips, empty last paragraph, shading, tables between, refused values);
    the corpus test formats all paragraphs of every corpus document too.
    wo_docx 184 tests (the edit tests also in Chrome); analyze clean in all
    packages and in the app for Web, Flutter and Native.
  - Checked by hand in Web, Flutter and Native (macOS): centre and Cmd+E
    twice, increase indent of two paragraphs, shading, line spacing 2,
    spacing after from the spin button, undo. Not tested: Windows, Linux,
    phones.
  - Limits: no paragraph dialog yet (first line indent, exact line
    spacing, keep options have no control); borders are not implemented;
    shading of neighbouring paragraphs is drawn per paragraph.
- M5.3 Lists: bullets and numbering on/off (numbering part, abstract and
  concrete numberings), list labels and level indents in the layout,
  numbering of the list levels
  - ☑ Done (2026-12-20).
    - wo_docx: `WoDocxPackage.addPart()` and `addRelationship()` (fixed
      the same day: the cached relationships of the source were not
      renewed, so a part added in the same session was not found).
      `numbering.dart`: `WoListLevel`, `WoListLabel`, `WoFormats.listOf()`,
      `WoDocument.listLabel()`. Labels are counted over the body and kept
      until the next change; formats decimal, letters, roman, decimalZero,
      circled, bullet, none; start overrides, restart of deeper levels,
      shared abstract numberings continue; Symbol/Wingdings bullets mapped
      to Unicode. The level's `w:pPr` (indents, tabs) is part of
      `paragraphFormat` (style < level < direct).
    - wo_docx: `list_edit.dart` with the edit `WoSetList(start, end, kind)`
      (`WoListKind.bullet`, `number`, null for off) and `woListKindOf()`.
      On: continues the list of the paragraph before (same kind) or of the
      first paragraph, otherwise defines a new list (abstractNum with nine
      levels as Word: bullets Symbol •, Courier New o, Wingdings ▪; numbers
      `%n.` decimal, lowerLetter, lowerRoman; indents 720·(n+1), hanging
      360), making `numbering.xml` with its relationship and content type
      where there is none (`WoDocument.blank()`). Keeps a paragraph's
      level, removes direct left and first line indents. Off: removes
      `w:numPr`, or `numId` 0 where the style gives a list.
    - wo_layout: the label as `WoBoxKind.label` at the start of the first
      line (lvlJc, then tab, space or nothing); caret after the label in an
      empty item; a paragraph layout is reused only with the same label;
      golden of Doc_04 regenerated (bullet at 360, text at 720). The view
      draws the label.
    - App: `para.bullets` and `para.numbering` (on, or off where all
      paragraphs of the selection are in a list of that kind; checked
      state from the selection), `woToggleList()`,
      `woListKindOfSelection()`. Enter continues the list (the split
      paragraph keeps `w:numPr`).
    - App fix: after a button, tool or menu item of the ribbon, the focus
      stayed in the ribbon (Web), so arrow keys and Enter did not reach the
      document while typed text did and replaced the selection. Now the
      focus goes back to the document after `edit.`, `format.` and `para.`
      commands (not Find/Replace), as in Word (`WxMainRibbon.onClicked`).
    - Tests: `numbering_test.dart` (7: labels, indents, mapped bullet,
      labels after edits, a new part with relationship, a new list with
      undo/redo/save/read, continuing and off, numId 0 for a style list);
      wo_docx 191, wo_layout 95, numbering also in Chrome; analyze clean.
    - Manual checks: Web (numbering on two paragraphs, Enter continues to
      3., off ends the list, bullets start a new one, undo), Flutter and
      Native on macOS (paste three lines, select all, numbering, bullets,
      off).
    - Limits: Enter in an empty list item does not end the list yet (Word
      does); no
      list gallery or restart/continue numbering; numbering definitions
      added are not undone (harmless, unused; collaboration will need
      part operations).
  - ☑ List levels (2026-12-21): `indentSteps` of `WoParagraphSettings`
    (Increase and Decrease indent) changes the level of a list item, also
    Tab and Shift+Tab at the start of an item or with several paragraphs
    selected. New numbered lists count 1. / 1a. / i. (the second level
    with the number it belongs to, not Word's plain a.); lists of existing
    documents keep their definition. Tests in `numbering_test.dart`.
- M5.4 Styles gallery: apply paragraph styles (layout without reuse)
  - ☑ Done (2026-12-20).
    - wo_docx: `style_edit.dart` with the edit `WoSetParagraphStyle(start,
      end, name)`: finds the style by `w:name` (case ignored, so "Heading 1"
      finds Word's "heading 1" and a German document's "berschrift1");
      the default style is applied by removing `w:pStyle`; direct
      formatting stays. A style the document lacks is added with Word's
      definition if it is one of `woBuiltInParagraphStyles` (Normal, No
      Spacing, Heading 1–3, Title, Subtitle, Quote; based on the
      document's Normal), making `styles.xml` with relationship and content
      type where there is none (`WoDocument.blank()`), with widow control
      in the defaults so that plain paragraphs keep their format.
      `WoFormats.paragraphStyleName()`, `nextParagraphStyleName()` (`w:next`),
      `paragraphStyleId()`. `WoDocument.formats` is made again after styles
      were added.
    - App: `format.style` applies the style (`woSetParagraphStyle()`); the
      gallery marks the style of the selection (`woParagraphStyleOf()`),
      none where the paragraphs differ or have another style; a gallery
      click returns the focus to the document. Enter at the end of a
      paragraph gives the new one the style's `w:next` (Heading → Normal),
      as Word.
    - The layout needed no change: a paragraph's layout is reused only
      when its XML is unchanged, and new styles make a new `WoFormats`.
    - Tests: `style_edit_test.dart` (5: built-in style in a blank
      document with undo/redo/save, a style of the document by name and
      Normal, a missing style based on the document's Normal, unknown
      name refused, w:next); wo_docx 196, wo_layout 95, style tests also in
      Chrome; analyze clean.
    - Manual checks: Web, Flutter and Native on macOS (Heading 1 on a
      line, Enter continues in Normal, Normal back, gallery follows the
      caret).
    - Limits: no character styles, no "Styles" pane or style dialog (new,
      modify, update to match), no style previews in the document's own
      fonts (the gallery shows fixed pictures), the gallery lists fixed
      styles, not the document's quick styles (`w:qFormat`); styles added
      are not undone (unused, harmless). wxDart: `WxRibbonGallery` (Native,
      as wxWidgets) needs a mouse move over an item before a click.
- M5.5 Clipboard: cut, copy, paste of plain text, drag & drop. Decision
  (2026-12-20, by the user): an own `WxClipboard` in wxDart, not the
  package super_clipboard.
  - ◐ Part done on 2026-12-20 (before M5.3 was finished, as asked):
    - wxDart (for a wxDart PR): `WxClipboard` and `wxGetClipboard()` for
      Web and Flutter in `lib/common_non_native/misc/clipboard.dart` (the
      wxWidgets API: open, close, flush, clear, setData, getData,
      isSupported), the system clipboard per port in
      `lib/web/misc/clipboard.dart` and `lib/flutter/misc/clipboard.dart`.
      New in all three ports: `Future<bool> getDataAsync(WxDataObject)`,
      since browsers and Flutter read the clipboard only asynchronously
      (Native: an extension in the hand-written `utils.dart`, see
      `NATIVE_CHANGES.md`). `getData()`/`isSupported()` of Web and Flutter
      know only the data the app put there itself. Formats: Web text and
      PNG, Flutter text; other formats stay within the app as long as the
      system clipboard still has the same text. Web (`wxc.js`): writing
      text goes synchronously through a `copy` event (no permission);
      reading during a key down (Ctrl/Cmd+V) lets the browser paste and
      takes the data from its `paste` event (no permission prompt),
      otherwise the asynchronous Clipboard API (may ask the user).
    - wxDart Web fix (for a wxDart PR, `wxc.js` `onScrollBar()`): a click
      on a scroll bar reached the window, so dragging the thumb selected
      text. Overlay scroll bars (macOS) take no space, so the old check
      `offsetX >= clientWidth` never matched; now a click within 15 px of
      the edge of a direction that can scroll counts as the scroll bar's
      (deviation: such clicks never reach the window).
    - wxoffice: `edit.cut`, `edit.copy` (enabled with a selection),
      `edit.paste` (always enabled) as plain text: `woSelectedText()`
      (paragraphs and line breaks as `\n`, objects, page breaks and soft
      hyphens left out) and `woPasteText()` (a paragraph per line, one
      undo step) in `text_edits.dart`. Fix: the ribbon state compared with
      a value taken after the selection had changed, so Cut/Copy stayed
      disabled; it now keeps the state last notified.
    - Tested: Web (built-in browser: copy and cut write the text, paste
      through the paste event, undo; the browser pane refuses the
      Clipboard API and its synthetic Cmd+V fires no paste event, so paste
      was checked with a dispatched paste event; scroll bar drag no longer
      selects), Flutter and Native on macOS (paste from the system
      clipboard, copy and cut checked with `pbpaste`). Not tested: Windows,
      Linux, phones, Safari and Firefox.
    - Left: rich text (formatting, a docx or HTML fragment, a private
      format), images, drag & drop of text.
  - ☑ Second part done on 2026-12-20: formatted text and drag & drop.
    - Decision (2026-12-20, by the user): the formatted text is kept by the
      app for now, not in a clipboard format of its own; wxDart lacks
      `WxDataFormat` with an id of its own, `WxCustomDataObject` and
      `WxDataObjectComposite` (all three ports; Native is generated code
      and needs the generator). To do later, so that formatted text also
      goes to other programs and other instances.
    - wo_docx: `fragment.dart` with `WoFragment` (`copyFragment(start,
      end)`, `text`, `toXml()`, `WoFragment.fromXml()`) and the edit
      `WoInsertFragment(paragraph, offset, fragment)`. A fragment keeps
      paragraphs with their properties and runs with text, tabs, breaks,
      hyphens and symbols; hyperlinks, fields, content controls and
      inserted revisions give their runs; pictures, notes, bookmarks,
      comments, deleted text, section breaks and tables between are left
      out. Inserted as in Word: one paragraph goes into the line; several
      split the paragraph, the first takes the copied paragraph mark, the
      last is continued by the rest (with its own properties); new
      paragraph ids. Into another document styles are found by name (else
      dropped) and lists dropped; within the same document both stay.
      `WoRun._textOf()` factored out for it.
    - App: Copy and Cut also keep the fragment of the selection with the
      text put on the clipboard (`WxMainFrame._copied`, shared by all
      windows); Paste uses it while the clipboard still holds that text
      (`woSelectedFragment()`, `woPasteFragment()`), plain text otherwise.
    - App: drag & drop of the selection in the view: a press in the
      selection and a move of 4 px start the drag (arrow cursor, a grey
      drop caret), the release moves the text there, Alt (Option) or Ctrl
      copy it; a click without moving puts the caret there. Command
      `edit.drop_text` (mode move or copy; the place comes from
      `WxDocumentView.dropTarget`), `woDropText()`: one undo step, the
      text is selected at its new place.
    - Tests: `fragment_test.dart` (6: into the line, several paragraphs
      with undo, the middle paragraph whole, the paragraph mark at the
      end, what is left out, another document via XML); wo_docx 202,
      fragment tests also in Chrome, wo_layout 95; analyze clean.
    - Manual checks: Web, Flutter and Native on macOS (bold a word, drag
      it to another line, select all, copy, paste: the bold stays bold).
      In the browser pane paste was checked with a dispatched paste event,
      as before.
    - Limits: no formatted text to or from other programs (HTML, RTF,
      docx), no images; smart spaces only for drag & drop (2026-12-23, see
      the top), not for cut and paste; drag & drop only within a
      view, not between windows or from other programs; no scrolling while
      dragging beyond the view except at its upper and lower edge; tables
      in the selection are not copied.
- ☑ M5.6 Page setup: paper size, orientation, margins (`w:sectPr`)
  (2026-12-22)
  - Model (`wo_docx`, `page_setup_edit.dart`): `WoPageSetup` (page width
    and height as for portrait, landscape, four margins; null =
    unchanged) and the edit `WoSetPageSetup(section, setup, caret:)`. It
    replaces the `w:sectPr` of the section (in the properties of its last
    paragraph, or at the end of the body; created with Word's defaults
    where missing), writes `w:pgSz` (width and height swapped to fit the
    orientation, `w:orient`) and `w:pgMar` (with the attributes the schema
    requires) in schema order, keeps everything else. Refused when less
    than half an inch is left for the text or a value is outside
    1..31680 twips. `WoChange` got a fixed caret for changes outside the
    text (the caret stays). `WoDocument.sectionIndexOf(paragraph)`.
    Tests: `page_setup_test.dart` (4); wo_docx 209 tests pass.
  - App: Layout → Margins (Normal, Narrow, Moderate, Wide as in Word, and
    Custom margins… with a dialog in cm), Orientation, Size (A4, A5, A3,
    Letter, Legal, Executive) through `setPageSetup()` of the window:
    `woSetPageSetup()` in `text_edits.dart` changes the sections from the
    anchor's to the caret's, one undo step "Page setup". Margins that
    leave no room give a message.
  - Tested: Web (landscape, Wide, undo, A5, custom left margin of 6 cm,
    no console errors), Native macOS (custom margins dialog, landscape;
    the ribbon's popup menus need full-screen computer use). Flutter
    analysed only.
  - Limits: no check marks for the current choice in the menus; no page
    setup dialog with paper size and "apply to"; columns, line numbers
    and the other buttons of the group are still placeholders.
  - ☑ (2026-12-23) The margins turn with the orientation as in Word
    (`WoSetPageSetup`; measured in Word for Mac: top, bottom, left, right
    40, 50, 60, 70 pt become 70, 60, 40, 50 in landscape, and the old ones
    again in portrait). The gutter and the header and footer distances
    stay. Test in `page_setup_test.dart`; wo_docx 210 tests pass; checked
    in Web (Wide, landscape). Pure Dart, so the same in Native and
    Flutter (not run there).

- M5 is complete with M5.6 (2026-12-22).

- ☑ Fixes for Mobile Chrome (2026-12-21, reported on a Samsung S24)
  - Backstage: the sidebar takes at most a third of the width in touch mode
    (`WxRibbonBackstage`, shared by all ports), its labels are one word there.
  - On-screen keyboard: Chrome moved the whole page up and back
    (`interactive-widget=resizes-content` in `web_html/index.html` makes the
    window smaller instead); `wxc.js` repaints in the frame of the new size
    and keeps the focus in the text input element; the view keeps the caret
    visible (`_onSize`).
  - Fingers (Web only, `enableTouchEvents(wxTOUCH_PRESS_GESTURES)`): moving
    scrolls, a tap places the caret when the finger is lifted, a press of one
    second (`LONG_PRESS` in `wxc.js`) selects the word and opens a menu with
    Cut, Copy, Paste, Select all. The menu opens with a right click in all
    ports.
  - Bottom sheets with buttons in the title bar show no title (`WxDialog`,
    Web and Flutter; full screen dialogs keep it).
  - Status bar in touch mode: three large buttons (fit width, smaller,
    larger) instead of the zoom slider; messages appear in an info bar
    (`WxFrame.showInfoBar`) for 2.5 seconds.
  - Tooltips in wxDart Web are an own element (`setToolTip` in `wxc.js`), not
    the `title` attribute: browsers often missed the changing tooltips of the
    ribbon. Open: wxDart Flutter shows them below the middle of the window
    (the whole tool bar), not at the mouse.
  - Welcome dialog at the start with links, licence and contributors.
    Replaced by the start page in M6 (2026-12-22).
  - Checked in the Android emulator (Chrome 124, Android 15) with the
    on-screen keyboard, not on a real phone.
  - Open: the same gestures in wxDart Flutter (`enableTouchEvents` switches
    off the mouse events there and has no press gestures); changing the
    selection with the finger (handles), see M12.

## M6 — Refactor for second app  ☐
- Aim is to prepare folder layout and build system for more than 1 app
- Decisions (2026-12-20, by the user): the project moves into its own
  folder and repository `wx_office` next to `wx_dart` (the `ports/`
  folders stay in wx_dart; paths `../../../wx_dart/ports/…`); the `Wo`
  prefix stays; layout: `packages/` with wo_core, wo_docx, wo_fonts,
  wo_hyphen, wo_layout (pure Dart, as now), wo_image (model of the paint
  program), wo_shell (shared UI: main frame base, ribbon builder,
  commands, status bar, window model, icons, resources), wo_writer (word
  processor UI), wo_paint; `apps/office/` the one program with the
  platform folders, web page and build script (document types loaded with
  deferred imports on the web); `art/`, `test/corpus/`, `docs/`, `tool/`.
  The brand name is still open. First the restructuring (tested in all
  ports), then the first commit of the new repository, then WoPaint.
- ☑ Restructuring done (2026-12-22):
  - `app/` is now `apps/office/` (platform folders, `lib/main.dart` with
    `WxOfficeApp`, `lib/assets/`, `web_html/`, `web_build.sh`,
    `tool/port.dart`). The app depends only on wx_dart, wo_shell and
    wo_writer.
  - New package `wo_shell` (exports art, ribbon spec and `WxMainRibbon`,
    `WxBundledResources`, welcome dialog, `WoWindowModel`; the icon tool
    is now `packages/wo_shell/tool/gen_icons.dart`).
  - New package `wo_writer` (`WxMainFrame`, commands and edits of the UI,
    `WxDocumentView`, status bar, `WoDocumentSession`, ribbon content).
  - `tool/port.dart` writes `pubspec_overrides.yaml` for the app and both
    packages that use wxDart (all two folders deep, so the same relative
    paths) and runs `flutter pub get` in each; `pubspec_overrides.yaml` is
    ignored everywhere.
  - Paths updated in CLAUDE.md, README.md, wx_dart_port/README.md,
    art/README.md, the hyphenation READMEs, test and tool;
    `.claude/launch.json` serves `apps/office/build/html`.
  - Checked: package tests (wo_core 13, wo_docx 204, wo_fonts 11,
    wo_hyphen 10, wo_layout 95), analyze of wo_shell, wo_writer and the app
    in all three ports; Web (built-in browser), Flutter and Native on macOS
    started, welcome dialog, typing/paste and bold. Not tested: Windows,
    Linux. The bridge library had to be linked again (`make -f
    makefile.osx`; it was missing from wx_bridge).
  - Left for M6: deferred loading of document types on the web (once
    there is a second one), WoPaint.
- ☑ Minimal WoPaint (2026-12-22):
  - `packages/wo_image` (pure Dart): `WoImage` (RGBA, `readPng` for RGB,
    RGBA, grey, palette, 16 bit; `writePng`; package:image), `WoColour`,
    `WoImageRect`; edits `WoDrawLine` (Bresenham, square brush of n px,
    no anti-aliasing) and `WoDrawRectangle` (outline inside the rectangle,
    fill, or both); `WoImageHistory` (each step keeps the pixels it
    changed; undo, redo, isModified/markSaved(savePoint), listeners).
    8 tests.
  - `packages/wo_paint` (wxDart): `WxPaintFrame` with ribbon (Home: Undo,
    Shapes: line, rectangle, filled rectangle; Colour menu; Line width
    menu 1–12 px), backstage (New image in four sizes, Open, Save, Save
    as, Close; PNG), status line (message, pixel under the mouse, size),
    shortcuts, save question on Close, window models as in the writer;
    `WxPaintView` (100 %, grey margin, preview while dragging drawn with
    the DC, then one edit; the bitmap is made again from the pixels after
    every edit; in wxDart Flutter the last ready bitmap stays until the
    new one is ready).
  - The writer's New page shows "Blank image" (`woNewDocumentKinds` in
    wo_shell, registered by the app). wxDart Web: a new browser tab
    `?app=paint`, wo_paint is a deferred library (own `main.dart.js_1.part.js`,
    165 KB; `apps/office/lib/paint_loader.dart`, conditional import).
  - `WxMainRibbon` now always shows the tab row (`alwaysShowTabs`), so that
    a ribbon with one tab still has File.
  - Icons `art/paint.svg`: image, line, rectangle, filled_rectangle,
    colour, width.
  - Tested: Web (built-in browser: start with `?app=paint`, from the
    writer's New page, drawing, colour, width, undo/redo, backstage),
    Flutter macOS (as a page over the writer: drawing, width, undo),
    Native macOS (own window: drawing, Close asks to save). Not tested:
    saving/opening through the file dialogs in the app (PNG round trip
    only in the unit tests), Windows, Linux.
  - Found:
    - wxDart Native: `loadLibrary()` of a deferred import never completes
      (probably the engine's message loop does not run under the wx main
      loop) — hence the conditional import; relevant for flutter_zero.
    - wxDart Native: Quit with an unsaved image is vetoed but the save
      question does not appear (Close asks correctly; the writer's own
      quit question works). To investigate.
    - wxDart Flutter sends no QueryEndSession yet: Quit only asks the
      first window; pages above it (a second document, an image) are not
      asked.
    - Status bar API (checked 2026-12-22): `index:` vs `number:` is the
      same in all ports (`WxFrame.setStatusText(text, number:)` as
      wxFrame::SetStatusText, `WxStatusBar.setStatusText(text, index:)`);
      the earlier note here compared the two classes by mistake. Real
      difference: `WxStatusBar.setFieldsCount` is
      `({int count = 1, List<int>? widths})` in Web and Flutter but
      `(int count)` in Native. WoPaint uses its own status line.
  - Next for WoPaint: text (needs glyphs drawn into pixels: via a
    `WxMemoryDC` and reading the bitmap back, or with wo_fonts), copy the
    whole image and insert it into the writer, how an embedded image is
    edited (suggestions wanted), zoom, custom size, selection later.
- ☑ Start page (2026-12-22):
  - Decisions (2026-12-22, by the user): the app starts with a start page
    instead of the writer and the welcome dialog; on the desktop the
    welcome text on the left and the programs on the right, in touch mode
    the programs on top (same 700 px limit as the ribbon); the start page
    closes when a program is chosen and comes back when the last document
    is closed; the name shown is "WxOffice" until there is a brand name;
    once there are real templates, the start page gets a button for them.
    wxDart Flutter has one window: there New and Open replace the
    document (after closing it, with the save question), and the
    programs offer no way to another program; that goes through the start
    page.
  - wo_shell: `WoAppKind` / `woAppKinds` (a program: id, title, icon, file
    types and extensions, `newDocument`, `openFile`; replaces
    `woNewDocumentKinds`), `WxStartFrame` (`showStart`; Writer, Paint, Open
    for .docx and .png by extension; rebuilt when touch mode changes;
    closing it hides it while documents are open), `WxWelcomePanel` (the
    text of the old dialog, scrolled), `woShowLicence`;
    `woDocumentWindowOpened/Closed` count the document windows and show
    the start page after the last (not while the session ends:
    `woSessionEnding`, set by the app's QueryEndSession).
  - `WoWindowModel`: `pages` removed; wxDart Flutter uses `single` on the
    desktop too; Close always closes the window (no new empty document in
    its place any more).
  - Writer and paint: `WxMainFrame.openFile`, `WxPaintFrame.openFile` for the
    start page; the writer's New page offers the other programs (a new
    browser tab `?app=paint` in Web, a window in Native, not in Flutter).
  - App: no query → start page; `?app=writer` (also an old `?doc=N`) →
    writer; `?app=paint` → paint. In Web the writer and paint are shown as
    a page above the hidden start page (back button of the
    browser = Close).
  - ☑ (2026-12-23) No bar with a back arrow above the ribbon in Web: it took
    52 pixels, the title is in the browser tab, the way back is File →
    Close or the back button of the browser. Writer and paint call
    `WxFrame.enableBackHeader(enable: false)`. wxDart changes (for a wxDart
    PR): this method (Web; no effect in Flutter and Native), and the browser
    tab shows the right title again after going back (Chromium took the
    one stored with the history entry). Checked in the browser, also at
    phone width; Safari and Firefox not checked.
  - ☑ (2026-12-23) Start page in Web: New and Open in this window or in a
    new browser tab, as the user likes ("Writer in a new tab", "Paint in a
    new tab", "Open in a new tab"). The last one starts the tab with the
    Open page (`?page=open`), the file is chosen there: handing it over
    would lose where it is saved to, and the browser may block a tab that
    does not follow a click at once. `WoAppKind.newPage`; only with
    `WoWindowModel.browserTabs` (`woOffersTabs`).
    - The same choice on the File pages of the writer and paint, for the
      other program too (Paint in place of the writer). In this window the
      document is replaced, after the question whether to save. New
      commands `file.new_in_window` (writer) and `file.open_in_tab`. The
      shortcut of New still opens a tab.
    - Native: always a new window, as before (decided 2026-12-23).
    - ☐ Flutter: not decided; at the moment New and Open replace the
      document in the only window.
    - Checked in the built-in browser with `window.open` intercepted; real
      new tabs in Chrome and Safari not checked.
  - ☐ Web: a document started from the start page has no focus, one must
    click into it before typing (found 2026-12-23; `setFocus()` is called
    in the constructor, while the frame is still hidden).
  - wxDart Flutter: `WxWindow.centre()` and `WxWindow.fitInside()` were
    missing (Web and Native have them); added in
    `flutter/windows/window.dart` (wxDart PR, not committed by Claude).
  - Tested: Web (built-in browser: start page, desktop and touch layout,
    Writer and back with the save question, Paint loaded on demand,
    `?app=writer&doc=2`, no new console errors), Native macOS (start
    page, Writer, its New → Paint in a window, closing both brings the
    start page back, Quit). Flutter macOS: builds and shows the start page;
    clicks could not be tested (the window was on another desktop where
    computer use could not reach it). Not tested: Open through the file
    dialog, Windows, Linux.
  - Open: templates button; in
    Web the old `?doc=N` numbering of new documents stays.
- ☑ Start page as an always shown backstage (2026-12-22):
  - Decision (2026-12-22, by the user): the start page looks like the
    backstage of the programs, for a consistent design, and is adaptive:
    on the desktop the sidebar is always there (as if File were always
    pressed); in touch mode there is a hamburger button in the app bar,
    the drawer slides in with the sidebar, and choosing an item shows its
    page. The first item does not go back or close anything: it shows the
    landing page (the welcome text).
  - wo_shell: `WxStartFrame` is now a `WxAdaptiveFrame` (app bar in Web
    and Flutter only; wxDart Native would show it as a tool bar) with a
    standalone `WxRibbonBackstage` (`WxRibbonMSOArtProvider`, as the
    ribbons): Start (`WxWelcomePanel`), New (a list with the programs),
    Open (Browse, Open from other places), Licence and contributors.
    `WxWelcomePanel` wraps its text and draws its picture for its width
    (at most 560 px).
  - wxDart (shared ribbon code, all three ports; wxDart PR, not committed
    by Claude): `WxRibbonBackstage.standalone(parent, {id, art})`,
    `getSidebar()`, `isStandalone()`. The sidebar is now a window of its
    own (in a panel, as in `WxDataViewBook`), so that it can go into the
    drawer (`setDrawerFromWindow`); a standalone backstage in a
    `WxAdaptiveFrame` in touch mode gives the page the whole width and
    `hideBackstage` closes the drawer. wxDart Web (`wxc.js`): measuring
    the drawer slot no longer lets the closed drawer slide visibly at the
    start.
  - Tested: Web (desktop and phone width, drawer with hamburger, New →
    Writer, the writer's own File backstage still works, back to the start
    page, no console errors), Native macOS (sidebar always shown, New →
    Writer, closing it brings the start page back, Quit). Flutter macOS:
    builds and shows the desktop layout; clicks and the drawer not tested
    (the window opens on another desktop where computer use cannot reach
    it). Not tested: Windows, Linux, a real phone.
- ☑ File tab as a hamburger in touch mode (2026-12-22, wish of the user):
  wxDart `WxRibbonArtProvider.getBackstageTabWidth/drawBackstageTab`
  (shared ribbon code, all ports; wxDart PR, not committed by Claude) draw
  three bars instead of the label in touch mode, 48 px wide; on the
  desktop the label stays. Tested in Web (phone width: hamburger, opens the
  backstage; desktop width: "File" again); Native and Flutter analysed
  only (Native has no touch mode on the desktop).
- ☑ Paste twice quickly, and Quit with the start page (2026-12-22):
  - Bug (reported by the user, Linux): a second Paste before the first
    was done opened the clipboard again while it was still open (open()
    and close() lie around the await of `getDataAsync`), and wxWidgets
    asserts. Fix: `WxMainFrame.paste()` queues the pastes of all windows
    (`_pasting`), `close()` is in a `finally`. Tested in Native macOS
    (three quick pastes give the text three times, nothing in the log;
    whether wxMac has the assert at all is not known); not tested on
    Linux, where it was seen.
  - Bug found while testing: Quit (Native macOS) with changes did nothing.
    wxDart Native's Quit closes all windows one after the other and stops
    at the first veto, and the hidden start page vetoed first. Now the
    hidden start page, when asked to close while documents are open,
    takes it as Quit: `woQuitPending`, `woCloseDocumentWindows()` (the
    windows with changes ask), and the application ends after the last
    document window (`woDocumentWindowClosed` destroys the start page).
    Cancel or a failed save clears it (`woQuitCancelled`). The same for a
    vetoed `QueryEndSession` (all document windows close, also those of
    the other program). `woDocumentWindowOpened/Closed` take the window.
    Tested in Native macOS (Quit → Cancel → Quit → Don't save ends the
    app) and Web (Close returns to the start page); Flutter analysed only.
  - wxDart gap: `WxWindow.close()` exists in Native but not in Web and
    Flutter (only `WxTopLevelWindow.close()`); wxWidgets has it in
    `wxWindow`. Noted for a wxDart PR, not changed.
  - wxDart (for a wxDart PR, not committed by Claude; Native in the
    hand-written `utils.dart`): `wxLoadBytesFromResource(filename,
    returnBytes, {subdir})` in all three ports, the bytes of a resource
    (for the font files of the text tool of WoPaint, next). Not used yet;
    compiled in Web, analysed in Native and Flutter.
- Before the new repository is cloned on another computer: update the
  bridge libraries for Linux and Windows on
  https://wxdesigner-software.com/downloads/ to 0.9.39 (older as of
  2026-12-21); let wxDart Native look for the bridge next to the
  executable (`lib/native/core.dart` opens it relative to the current
  directory)
- We probably want everything to be one software, unless that slows down start-up on web
- ☑ Minimalist skeleton for WoPaint (see above)
- New image with size, saving, loading, draw a line, rect (done) and raw
  text (open; skipped on 2026-12-22 by the user's wish, back to the
  writer; plan: glyph outlines in wo_fonts, a rasterizer in wo_image,
  `wxLoadBytesFromResource` for the font files is already in wxDart)
- ☑ Copy whole --> test how to insert into word processor main app
- ☑ Need suggestions how image embedded into word precessor could be edited (M9.7)
- ☑ M6.2 WoPaint: selection, clipboard, crop, New from clipboard (2026-12-28;
  the order was set by the user)
    - The tool Select (`paint.select`): a drag selects a rectangle, a drag in
      it moves the part, with Ctrl (Command) a copy; arrow keys move it by one
      pixel, with Shift by ten. Select all, Escape, Delete, Crop (`paint.crop`).
    - What was moved or pasted stays a piece of its own until something else is
      done: moved on, it shows again what was below, all in one undo step
      (`WoImageHistory.replaceLast`). So the image is always complete, also
      when it is saved in between.
    - Paste puts the picture at the top left of what is visible; an image too
      small for it is enlarged. A place that was emptied is white, transparent
      if the image has transparent pixels.
    - New from clipboard (`file.new_from_clipboard`, File > New image): not
      saved yet, so Close asks.
    - On the clipboard: a bitmap, in Native on Windows and macOS also a PNG
      file (keeps the transparency). wxDart Flutter has no pictures on the
      clipboard of the system: only within wxoffice.
    - Edits that change the size of the image: `WoCropImage`, `WoPlaceImage`;
      `WoImageHistory.image` is another image then. A picture of a document
      whose image was cropped gets smaller with it (`WoReplacePicture`; not
      for old VML pictures).
    - Tests: `image_test.dart`, `paint_selection_test.dart`,
      `picture_test.dart` of wo_docx.
      Checked by hand in Web, by a program in Native (Windows). Not
      tried: macOS, Linux, a picture copied from another program.
    - wxWidgets for Windows gives PNG files it receives its own format
      (`wxDF_PNG`); a format made from the name "PNG" did not match, and
      asking for its name showed an error message. Hence `woPngFormat` and
      `woIsSameFormat` in wo_shell, used by the word processor too.
- ☑ WoPaint: a piece is dragged without making the bitmap of the image again
  (2026-12-29)
    - Before, every movement of the mouse converted the whole image to a
      `WxBitmap`: 82 ms at 4000 × 3000 in Native on Windows.
    - `WxPaintView` keeps the piece in a bitmap of its own above that of the
      image without it (`_Picture`) and repaints only where it was and is. The
      image changes when the button is released, or before when something else
      is done.
    - Fixed: a piece moved wholly out of the image was no step any more, and
      moving it on took the step before it out of the history
      (`WoImageHistory.replaceLast`).
    - Native on Windows: 7 ms from the mouse to the screen for any size of the
      image (96 ms before at 4000 × 3000); what is seen after dragging is the
      same as after a full repaint. Web tried by hand, Flutter by
      `paint_selection_test.dart`. Not tried: macOS, Linux.
- ☑ WoPaint: every edit writes only its rectangle into the bitmap (2026-12-29)
    - New in wxDart, all three ports (for a wxDart PR, not committed by
      Claude): `WxBitmap.updateRGBA(rect, rgba)`, which the pencil and the
      eraser of M6.3 need, and `WxBitmap.fromRGBA` (was in Web only).
      **wxDart Native needs a new `libwxdart` from `../wx_bridge`**: without
      it the app does not start. For the generator: `NATIVE_CHANGES.md`.
    - `WxPaintView._updateBitmap`: drawing, undo, redo and picking up a part.
    - Native on Windows, 4000 × 3000: an edit 1.4 ms, picking up a part 22 ms
      (138 before), the whole bitmap 47 ms (85). `updateRGBA` of 440 × 340
      pixels: 0.2 ms in Native, 0.1 in Web, 0.7 in Flutter.
    - Flutter cannot change its images: it draws a new one on the GPU. With
      Skia instead of Impeller, and in a browser, the change is seen a moment
      later. With 4000 × 3000 pixels it needs about 670 MB, also after many
      changes. For drawing without a pause on large images (M6.3) tiles may be
      needed there.
    - Tests: `bitmap_rgba_test.dart`, `paint_selection_test.dart`. Compared
      with a full repaint by a program in Native (Windows), by hand in Web.
      Not tried: macOS, Linux.
- ◐ M6.3 WoPaint: zoom, pencil, eraser, fill, ellipse, picking a colour. Done in
  wo_image, with tests: `WoDrawPath`, `WoDrawEllipse`, `WoFloodFill`,
  `WoImage.zoomed` (only the visible part, the same in all ports),
  `WoImageHistory.preview` (draws the edit itself while dragging). Open in the
  view and the ribbon: zoom, fill, ellipse, picking a colour from the image.
    - ☑ Pencil and eraser (2026-12-29, before the filters by wish of the user):
      they change the image while the mouse moves (`WoImageHistory.extendPreview`,
      piece by piece), one `WoDrawPath` and one undo step when the button is
      released. The eraser has a width of its own (16), and its outline is shown
      at the mouse. Keys P and E.
    - ☑ Foreground and background colour. **The eraser always paints the
      background colour, and that may be "Transparent"**: no mode of its own to
      choose. Deleting and moving a part leave the same colour. At the start the
      background is white, or transparent if the image has transparent pixels.
      Key X exchanges the two colours. Transparent places show a chequered
      ground; saved as JPEG (images of a document) they become white.
    - ☑ `WxColourDialog` (wo_shell, `colour/colour_dialog.dart`), drawn by itself
      with wxDart only: field of saturation and brightness, strip of hues, table,
      the colours chosen last, numbers. A click on a colour button of the ribbon
      opens it, the arrow beside it the common colours. On a touch device it
      fills the screen, with the pages Mixer, Palette, RGB and HSV of a
      `WxNotebook` (proposal of the user). The colours before and now and the
      hexadecimal number are always visible: above the pages, or on their left
      if the screen is low (a phone held sideways, also turned while it is open).
    - ☐ To be moved into wxDart (all three ports, `lib/generic/`; only `woTr` has
      to go), then with `WxColourPickerCtrl` if wanted; alpha is not offered yet.
      The writer can use it for the colours of text.
    - Found in wxDart Flutter and corrected there (not committed by Claude):
      the windows of a modal dialog were disposed while it still faded out. In
      debug builds every dialog with a text field failed on closing
      (`dialog.dart`, `toplevel_window.dart`: the dialog has a `_route` now, as
      the frames). The pages of a `WxNotebook` on a touch device no longer follow
      a finger that moves something in a window with the mouse captured
      (`notebook.dart`, `_BookPagePhysics`). A window with the focus is disposed
      after its children (`window.dart`): the focus went to a child that was no
      longer in the tree, an error in debug builds.
    - The same in wxDart Web: an open dialog on a touch device is fitted to the
      screen again when the phone is turned; it kept its old width
      (`dialog.dart`, `toplevel_window.dart`, `_onScreenResized`).
    - Open in wxDart Flutter: a dialog that fills the screen gets no size event
      (the dialog uses a panel instead).
    - Ribbon on a phone: the popup of a small group closes before a command
      opens its dialog; it covered the OK of the dialog (`WxMainRibbon._click`).
      On a touch device it closes after every choice, also Bold or Pencil; with
      a mouse it stays open (wish of the user). Only the number fields with
      arrows keep it open, for several steps.
    - Tests: `image_test.dart`, `paint_draw_test.dart` (`PICTURES=DIR` saves
      pictures of the windows, also in the sizes of a phone). Tried by hand
      in Native (Windows) and Web, there also in the size of a phone, upright
      and turned. Not tried: with a real finger, macOS, Linux; the pages of the
      dialog, which came last, not in Native.
- ◐ M6.4 WoPaint: selections of any shape and filters (proposal of the user,
  2026-12-28); the filters (2026-12-29), lasso and magic wand (2026-12-30) are done
    - ☑ Filters, tab "Filters": brightness, contrast and saturation, greyscale,
      invert, blur, pixelate, for the selected part or else the whole image, one
      undo step each. Commands `filter.*` with numbers, also for agents, and
      `filter.choose_*` for the user. Model: `WoImageFilter` and the edit
      `WoFilterImage` in wo_image (`filter.dart`).
    - The settings are in a panel below the image (`WxFilterPanel`, described by
      `woFilterKinds`), not in a dialog, which would cover the image; it can be
      scrolled meanwhile, but not drawn on. Enter is OK, Escape is Cancel.
    - The preview is drawn by `WxPaintView` above the image, for the visible
      part only; it is equal to the result, a blur looks at a margin around the
      part. Not `WoImageHistory.preview`, as proposed before: the image does not
      change, so that saving, the backup and agents never get a preview.
    - The filters work on the bytes and do not use those of package:image. That
      is not faster in general (JavaScript, 3000 × 2000 pixels, package against
      own): greyscale 0.08 s and 0.07 s, blur of radius 3 1.4 s and 1.5 to
      1.9 s; brightness and contrast alone are faster in the package (a table,
      0.06 s and 0.28 s). It is much faster with saturation (3.1 s and 0.28 s):
      the package then converts every pixel to HSV and back (another formula,
      so another result), through pixel objects, which alone cost 0.8 s. And
      with a large radius (20: 6.4 s and 1.6 to 2.8 s): three means in place
      of a true Gaussian, nearly the same picture. Pixels that are mixed count by
      their alpha: a transparent one has no colour.
    - Measured on the weak Windows computer, 3000 × 2000 pixels, and in brackets
      a preview of 1200 × 800 (milliseconds, two or three runs, no other load):

      | Filter | AOT (as Native) | JavaScript (V8) | WASM (V8) |
      | --- | --- | --- | --- |
      | colours | 80 (14) | 245 (35) | 730 (19) |
      | blur, radius 20 | 665 (120) | 1420 (235) | 2540 (440) |
      | pixelate | 50 (7) | 115 (17) | 92 (7) |

      The WASM numbers are of one run; the first call of a filter is slow there.
      The simple filters are up to twice as fast as in JavaScript after that,
      the blur is slower: no reason to change the target for the filters.
    - Tests: `filter_test.dart` (wo_image), `paint_filter_test.dart` (app).
      Tried by hand in Web, also in the size of a phone, and in Native
      (Windows). Not tried: with a real finger, macOS, Linux. Sideways on a
      phone the three sliders and the ribbon leave little of the image.
    - ☐ Later: sharpen, sepia, edges, vignette, noise and more.
    - ☑ Lasso (`paint.lasso`, key L; 2026-12-30): a drag selects what the way of
      the mouse encloses, closed from its end to its beginning; the pixels of the
      line belong to it, and where it crosses itself all that it goes around. A
      press inside the shape moves it, beside it (also in the rectangle around
      it) selects anew. Copy, move, Delete and the filters with their preview
      take only the shape; Crop leaves the rectangle around it, with all pixels.
    - The selection has a mask, `WoImageMask` in wo_image (`mask.dart`), if it is
      no rectangle: `selectionMask` of `WxPaintView`, `mask` of `WoClearRect` and
      `WoFilterImage`, `clearMask` of `WoPlaceImage`. A pixel is in it or not: the
      edges are not smooth. The dashed line around it is a bitmap. For a lasso
      around nearly all of 3000 × 2000 pixels each step takes at most 0.3 s in
      JavaScript, and none of them is repeated while the part is dragged.
    - Tests: `mask_test.dart` (wo_image), `paint_lasso_test.dart` (app). Tried by
      hand in Web. Not tried: Native, macOS, Linux, a finger.
    - ☑ Magic wand (`paint.wand`, key W; 2026-12-30): a click selects the area
      around it with nearly the same colour, a drag in it moves it.
      `paint.tolerance` (0 to 255, 32 at first) says how much red, green, blue and
      alpha may differ from the pixel clicked; changed right after the click it
      selects anew from there. `WoImageMask.similarTo`, used by `WoFloodFill`,
      too; 0.3 s for 3000 × 2000 pixels in JavaScript.
      Tests: `mask_test.dart`, `paint_wand_test.dart`. Tried by hand in Web only.
    - The ribbon stretches a control that is alone in its group, so
      `WoRibbonCombo` can show its label (`hasLabel`).
    - wxDart Web (for a wxDart PR, not committed by Claude): `WxComboBox` did not
      send the text enter event, so that Enter did nothing in the combo boxes of
      the ribbon (`dispatch.dart`, `combo_box.dart`).
    - ☐ Selecting: adding to the selection and taking away from it.

## M7 — PDF export ☑
- European scripts first
- fonts embedded as subsets (in wxDart); CJK: see M11
- ☑ **M7.1 Embedded fonts in wxDart** (2026-12-23, for a wxDart PR, not
  committed by Claude): `lib/common/pdf/pdf_truetype.dart`, shared by the
  three ports. `WxPDFTrueTypeFont.parse(bytes)`, `WxPDFFont.trueType()`,
  `WxPDFGraphicsContext.registerFont()` (for `WxFont` by face name, also
  in place of another font: Arial → Liberation Sans). Subset with the
  characters used, text searchable (`/ToUnicode`).
  - Tests and sample in `../wx_dart/samples/pdf_fonts` (7 tests); the
    same bytes in Web, Flutter macOS and Native macOS; text and picture
    checked with macOS PDFKit, also with 156 fonts of the system.
  - Liberation has no U+2011, Carlito neither U+00A0 nor U+2011: wxDart
    draws the normal space and hyphen (wo_fonts measures them so since M7.2).
  - Not yet: kerning (the layout measures with it), CFF fonts (`.otf`),
    fallback fonts, shaping. Not tested in Acrobat, on Windows and Linux.
- ☑ **M7.2 Pages to PDF** (2026-12-23): `woExportPdf(pages, output)` in
  wo_writer (`export/pdf_export.dart`), with progress and cancel; no command
  yet.
  - `WxPagePainter` (`view/page_painter.dart`) draws a page for the view
    and for the PDF: shading, decorations, leaders, borders. Only the text
    differs: the view with the fonts of the port, the PDF with the embedded
    bundled fonts and every character where the layout put it.
  - New in wxDart (for a PR): `WxPDFGraphicsContext.drawTextWithOffsets()`
    (kerning, character spacing, stretched text). wx_office needs this
    wxDart from the sources until it is published.
  - wo_fonts: U+2011, U+00A0 and the like are measured as the normal hyphen
    or space if the font lacks them (before: as the replacement glyph).
  - Checked: the 225 lines of the document of `word_compare.dart` read
    back from the PDF as in the layout; all documents of the corpus
    (`apps/office/test`); a document with all decorations looked at in
    the PDF and in the view of the three ports (macOS, browser). The
    contents are the same in all ports, the compressed size differs a
    little in Web.
  - Differences and gaps: the view does not stretch text with `w:w`, only
    its positions (the PDF does). As in the view: drawings are placeholders;
    header row shading from table styles was missing (done in M8.1).
    Characters the fonts lack (CJK) are boxes in the PDF.
- ☑ **M7.3 Export command** (2026-12-23): backstage page "Export" with
  "Browse" and "Export to other places", commands `file.export_pdf` and
  `file.export_pdf_other_places`.
  - The file is chosen first, then the pages are written from the state at
    that moment; the user can go on typing. The file is written at the end:
    a cancelled or failed export, or closing the window, leaves no file (and
    keeps an old one).
  - `WxProgressPanel` (`window/progress_panel.dart`): a row above the
    status bar with text, gauge and Cancel, shown after 0.3 s. Not a modal
    dialog, because wxDart Native runs no asynchronous Dart code behind one.
  - `WxDocumentView.finishedPages()` waits for a layout that still runs.
  - Found on the way:
    - wxDart Native: what waits for a future after an event of wxWidgets
      runs only with the next message to Dart (a timer, the blinking
      caret). In a window without the caret, Save and Export stood still
      after the file dialog. The result of the dialogs now comes from a
      timer.
    - wxDart Flutter on macOS: a chain of `Duration.zero` timers starves
      mouse clicks, so Cancel did nothing until the export was done.
      `WxPDFGraphicsContext.generate()` (for a wxDart PR) and the layout
      of the view now pause for 1 ms.
  - Compared with PDFs of Word for Mac (positions read with PDFKit):
    - `word_compare.dart` document: 225 of 225 lines and 6 pages the same,
      left and right edges within 10 twips (except the decimal tab below).
    - Corrected in wo_layout: the extra space of multiple line spacing is
      below the text, not above; below single, ascent and descent shrink in
      proportion; with `exact` the baseline is at 4/5 of the height.
      Baselines were up to 275 twips off, now at most 30, mostly below 10.
    - Differences left (table styles were one, done in M8.1): headers,
      footnotes (Doc_07), leaders of the table of contents (Doc_08) are M8;
      Aptos is replaced by Liberation Sans, which is wider.
    - Decimal tabs: Word takes the decimal separator of the system (a
      German Word aligns "333.8" as text to the left of the stop); we take
      the point. Left so, the layout must not depend on the computer.
  - Checked: export, cancel and typing meanwhile in the browser (also at
    phone width), export, cancel and closing the window in Native macOS,
    export and cancel in Flutter macOS; 334 and 1667 pages. Not checked:
    Windows, Linux, phones, Acrobat.

## M8 — Tables, headers/footers, table of contents ☐
Split into steps on 2026-12-23; the order may change.

- ☑ **M8.1 Table formats** (2026-12-23): tables look as in Word.
  - wo_docx, `model/table_format.dart`: `formats.tableFormat(table)` (indent,
    alignment, borders) and `formats.cellFormat(cell)` (borders, shading,
    margins, vertical alignment) from the table style with its conditional
    formats, the table and the cell. Paragraphs and runs in tables take the
    formats of the table style as well. Theme colours with tint and shade.
  - wo_layout: borders take height, merged cells, vertical alignment, row
    heights (at least, exact), left edge of the table, border conflicts.
  - Painter (view and PDF): text of automatic colour is white on a dark
    background; corners of thick borders are closed.
  - Rules of Word, measured in PDFs of Word for Mac:
    - A row is as high as the border above it (the widest of its top
      borders and the bottom borders of the row before) and its content.
      "At least" does not include that border, "exact" does. The border
      below the last row takes height too. The highest top margin of a row
      counts for all its cells. A merged cell that needs more height
      makes its last row higher.
    - From compatibility mode 15 the outer edge of the border is at the page
      margin, before that the text of the first cell.
    - Conditional formats: corner cells, first row, last row, first
      column, last column, vertical bands, horizontal bands, whole table.
      They go before the borders set on the table itself. Without a band
      size in the style there are no bands.
    - Bold and the like in the table style and in the paragraph style
      cancel each other.
    - A theme colour goes before the RRGGBB stored with it; tinted colours
      are rounded down.
    - Between two cells the wider border wins, for the same width that
      of the lower or right cell.
    - Automatic text colour is white on 0000FF and 111111, black on FF0000
      and lighter ones. We switch at a brightness of 60 of 255 (assumed,
      between the measured colours).
  - Compared with Word (five test documents, modes 14 and 15): all lines
    within 3 twips, except a line that Word cuts off at the end of an exact
    row and we leave out; Doc_05 within 20 (other font). Looked at in the
    browser and in PDFs; the views of Native and Flutter not looked at.
  - Gaps: nested tables only as their text (done in M8.2), exceptions of a row
    (`w:tblPrEx`), cell spacing, the compatibility setting
    `overrideTableStyleFontSizeAndJustification`. Not checked: whether
    bands are right at once when rows are inserted or removed (there is no
    command for that yet, see M8.7).
- ☑ **M8.2 Tables over pages** (2026-12-23): rows go on on the next page,
  header rows are repeated, tables in cells are real tables.
  - wo_docx: `WoTableRow.cantSplit`, `isHeader`; `WoCellFormat.breakTop`,
    `breakBottom` (the borders of a cell at a page break).
  - wo_layout: `src/table_layout.dart` (a part of `page_layout.dart`)
    measures a table as a whole and cuts it into parts for the pages;
    nested tables are cut the same way. `WoPlacedLine.order` (place in the
    document) and `repeated` (copy of a header row).
  - Text map: paragraphs in document order, also where one cell goes on on
    the next page and its neighbour does not. The copies of header rows
    take no caret: a click there goes to the nearest line below.
  - Rules of Word, measured in PDFs of Word for Mac in modes 14 and 15:
    - A row is split between the lines of each cell on its own. The cell
      margins count on both pages. The bottom border of the table (or the
      cell's own) closes the page and needs its room there, the top border
      starts the next page; vertical alignment counts in each part.
    - The row moves as a whole if a cell cannot start on the page, if its
      least height does not fit, if it has an exact height or `cantSplit`.
      A `cantSplit` row higher than a page is split in mode 15 and runs over
      the end of the page before that.
    - Widow control, keep lines and keep with next work inside cells in
      mode 15 only. Between rows keep with next counts, in all modes, if
      the first paragraph of the first cell has it; the same for page break
      before. A page break in the text of a cell does nothing.
    - The space after a paragraph has to fit on the page in cells. At the
      top of the next page only that part of a space before stays by which
      it is larger than the space after of the paragraph before.
    - Merged cells: the rows go on normally, the text fills the space
      beside them on each page. On the next page the vertical alignment is
      that of the cell which starts there.
    - Header rows count from the first row on and are repeated also above
      the rest of a split row, not in nested tables, and not where a row then
      has no space. In mode 15 they do not stay alone at the end of a
      page.
    - A nested table starts with its border at the edge of the cell's
      text, in all modes. The empty paragraph after it at the end of the
      cell takes no height.
  - Found on the way and corrected, outside tables too: widow control is on
    unless a style or paragraph switches it off (we took it as off in files
    with a styles part); an empty paragraph that only holds a section break
    does not start a new page.
  - Compared with Word (twelve test documents, about 120 cases): the same
    lines on every page within 7 twips and the same horizontal borders,
    except the gaps below. A test lays out 300 random tables: every line is
    placed once. A table of 4000 rows (267 pages) takes 0.3 s in the Dart
    VM. Looked at in the browser (typing into a split row, selecting over the
    page break, clicking a repeated header); PDFs only compared by
    numbers, the views of Native and Flutter not looked at.
  - Gaps: after a table whose header rows and next row do not fit on one
    page together, Word put the next paragraph on a page of its own in one
    case (mode 15), we do not. Rows of exact height that reach over the end
    of a page: Word draws the border at the end of the text area, we at the
    end of the row. Keep with next between the rows of nested tables is not
    looked at.
- ☑ **M8.3 Headers and footers** (2026-12-23): shown in the view and the PDF,
  with page numbers.
  - wo_docx: `WoDocument.headerFooter`, `WoHeaderFooter`,
    `WoSectionProperties.titlePage`, `pageNumberStart`, `pageNumberFormat`,
    `WoFormats.evenAndOddHeaders`; `WoParagraph.fields` with `WoField` (simple
    and complex fields, fields in fields). List labels also in headers and
    footers, each counted for itself.
  - wo_layout: `src/header_footer_layout.dart`. `WoPage.header` and `footer` are
    `WoPlacedContent` (lines and cells) of their own, so that the caret and the
    text map only see the body; `pageNumber` (shown) besides `number`
    (counted). Pages with the same header share its layout. NUMPAGES and
    SECTIONPAGES are filled in at the end of the layout; until then the
    count of the layout before is shown.
  - The view draws headers and footers paler, as Word; PDF and print do not.
  - Rules of Word, measured in PDFs of Word for Mac in modes 14 and 15:
    - The header starts at its distance from the edge (720 if not given), with
      the space before its first and after its last paragraph; the footer
      ends at its distance. One higher than the margin moves the text; a
      negative margin stays.
    - Header and footer together may take four fifths of the page. If they need
      more, two fifths of each are shown.
    - A type (default, first, even) a section does not give is that of the
      section before; without any the page has none, also where a default
      exists. A continuous section has its first page where it starts, so
      its first page header is not seen, and its number start counts from
      there.
    - Start and format of page numbers count for one section only. A section
      for odd or even pages takes the next fitting number, also after its own
      start. An empty page comes before it if the numbers go on; with
      headers for even and odd pages always between two odd or two even
      numbers.
    - A field's result has the formatting of its instruction, with
      `\* MERGEFORMAT` that of the old result.
  - Compared with Word (eight test documents, about 50 sections): the same
    lines on every page within 4 twips, except the gaps below. 1000 pages with
    "page / pages" are laid out again in less than 3 s (test limit). Looked
    at in the browser (display, page numbers, click on a header, typing); the
    views of Native and Flutter not looked at.
  - Gaps: other fields (DATE, STYLEREF, IF, formulas) show their stored result,
    also page number fields in the body text. Numbers as words or
    ordinals are shown as digits. Where a high header and footer leave no
    space for the text, Word puts it below the page or on more pages; here
    it takes the free space. Pictures in headers are placeholders, as in the
    text. An empty page is shown in the view, too (Word only prints it).
- ☑ **M8.4 Footnotes and endnotes** (2026-12-23), shown, not editable yet
  - wo_docx: `src/model/notes.dart` (`WoDocument.note`, `noteSeparator`,
    `noteReferences`, `noteReferencesOf`; `WoNoteReference` with its number
    as text; `WoSectionProperties.noteSettings`). wo_layout:
    `notes_layout.dart`; `WoPage.footnotes` and `endnotes`, both in
    `contents`, so that the view and the PDF draw them. A reference is a text
    box of length 1; deleting one numbers the others again.
  - Rules of Word, measured (compatibility modes 14 and 15):
    - Notes stand at the bottom of the text area or `beneathText`. A line with
      references needs the start of each of its notes on the page (mode 14:
      of the first), else it goes to the next page. The last note is split;
      then no more text goes on the page. The rest comes first on the next
      pages, which may hold notes only, and before a section on a new page.
    - Widow control, keep lines and the space after count in notes (mode 14:
      the space after need not fit). Text kept with the next paragraph takes
      the start of its notes into account, in mode 14 the whole notes.
    - Table rows take the notes of their lines; repeated header rows do not
      repeat the note. In mode 14 a continuous section starts a new page if
      the page has footnotes.
    - Numbers: continuous, by section or page; the start is an offset to the
      count; custom marks do not count; `chicago` is * † ‡ § ** …. From
      settings.xml only the position counts.
    - Endnotes follow the text of the document or section (`sectEnd`), with
      their separator on the page of the first line; on the next pages with
      the continuation separator. Footnotes always have the short line.
  - Compared with Word: ten test documents, about 260 pages, the same lines on
    every page within 4 twips, except the gaps below. 1000 pages with 1000 notes: 0.3 s in the VM. Looked at in the browser
    (display, click, deleting a reference, undo); the views of Native and
    Flutter not looked at.
  - Gaps: inserting and editing notes (since M13.1); keep with next in notes is ignored
    (Word 2013 and later puts text and note on pages of their own); numbers
    by page are not counted by page for references in tables; list labels
    and page number fields in notes; the continuation notice.
- ☑ **M8.5 Breaks and columns** (2026-12-23)
  - wo_docx: a column break is U+000E in the text; `WoInsertBreak` (page,
    section, `sectionAfter`), `WoContinueSection`, `WoPageSetup.columns`,
    `WoSectionProperties.columnsIn` and `columnSeparator`. wo_layout: columns
    in `page_layout.dart`, `WoPage.columns` and `columnLines`. The caret goes
    from the end of a column to the next one (`lineBelow`, `positionAt`).
  - Commands: `insert.break`, `insert.blank_page`, `layout.columns`;
    Cmd/Ctrl+Enter page break, Cmd/Ctrl+Shift+Enter column break. Written as
    Word does: a page break in a paragraph of its own without formatting, a
    column break at the start of a new paragraph, a section break in the
    paragraph before it. Columns for selected text make it a section of its
    own on the same page.
  - Rules of Word, measured (compatibility modes 14 and 15):
    - Columns fill from left to right. Only where a continuous section or
      endnotes follow, the last page is balanced: the least height at which
      all fits (the space after the last paragraph counts, unless it has
      begun in the column before). A column break in the columns of the page
      turns that off.
    - The text below starts under the longest column; a column whose last
      paragraph ends in it has the space after that, too.
    - A paragraph that goes on in a column of another width breaks its lines
      for that width; a table keeps its width.
    - A page break at the end of a paragraph leaves no line on the next page
      (a column break does), and at the end of a section makes no page.
    - `nextColumn` works with the same number of columns, else it is a new
      page.
    - Footnotes stand in one block below all columns, in as many columns as
      the first section of the page has, balanced. If a note needs space
      where a column to the left has text, the page is laid out again; if its
      reference then leaves the page, it goes to the next one without the
      space. In mode 14 every column has its own notes.
    - The line between columns is 0.75 pt thick, as high as the highest
      column, only between columns with text.
  - While a layout runs, a page with columns may still change
    (`WoPage.isChanging`): the caret map takes it in when it is settled.
  - Compared with Word: 15 test documents, 227 pages, the same places
    within 6 twips on all but 7 pages (gaps below); the documents of M8.4 as
    before, now without the page break line. 5000 random documents with
    sections, columns, breaks, tables and notes: nothing lost, doubled or
    endless (200 of them in the tests). 700 pages in columns: about 1 s in the
    VM. Looked at in the browser; the views of Native and Flutter not
    looked at.
  - Gaps: in mode 14 the space below balanced columns is up to 200 twips
    too large where the text has space after it, and one case with space
    before is balanced differently; endnotes that go on in columns on the
    next page have the separator above all columns (Word: above the first);
    page and section breaks in tables; a dialog for more columns, unequal
    widths and the line between them; breaks are not shown as marks.
    Word splits paragraphs that are selected in part for columns, here
    the whole paragraphs get them.
- ☑ **M8.6 Editing headers and footers** (2026-12-23)
  - A double click in the space above or below the text, or Insert > Header &
    footer, begins editing: the body text gets paler, dashed lines and labels
    ("First page header – section 2") mark the headers. A click into the
    header of another page goes there; a double click in the text, Esc or
    Close goes back to the selection in the text. Undo and redo go to the
    header or the text they change.
  - Contextual tab "Header & footer": page number (at the cursor, or top and
    bottom in three alignments), number of pages, different first page,
    different odd and even pages, link to previous, distances from the edge.
    Breaks and columns are disabled in headers.
  - wo_docx: `header_footer_edit.dart` (`WoInsertHeaderFooter`,
    `WoLinkHeaderFooter`, `WoClearHeaderFooter`, `WoSetEvenAndOddHeaders`,
    `WoInsertField`), `WoPageSetup.titlePage` and the distances,
    `WoDocument.partOf`. wo_layout: `WoTextMap.story`, the text of one header
    on one page; page number fields are one step for the caret. wo_writer:
    `header_edits.dart`, `WxDocumentView.story`.
  - As Word: a header made where there is none belongs to the first section,
    so that all show it; "Link to previous" off makes a copy, on removes the
    reference; removing leaves an empty paragraph. Other than Word, only the
    one part needed is made, not all six.
  - Tab stops behind the end of the line, measured (the right one of the
    style Header is 46 twips behind the text of A4 with 1440 margins). Word
    2013 and later: a stop in the right indent counts, and the line goes up
    to the edge of the text; at a stop behind that edge the text after a
    right, center or decimal tab ends at the end of the line, and a left one
    wraps. Before (mode 14): every stop counts, the text goes over the edge.
    Centered text ends at the end of the line at the latest.
  - Compared with Word: 2 documents made with our commands (9 pages) open
    there and are the same within 7 twips; 4 more with tab stops too, but
    for the gap below. Looked at in the browser; the views of Native and
    Flutter only analyzed.
  - Gaps: page number fields in the body text show their stored result; no
    formats of page numbers (i, a, "Page X of Y") and no start number; an
    empty header stays after entering and leaving it; undoing leaves an
    unused style or part in the file; if two tabs in a line go to stops
    behind the edge, Word breaks the word between them, here it stays whole.
- ☑ **M8.7 Inserting and editing tables** (2026-12-23, before M8.4 to M8.6)
  - wo_docx: `src/model/table_grid.dart` (`WoCellRange`: a block of cells,
    `WoDocument.cellRange`, `cellOf`) and `table_edit.dart` (`WoInsertTable`,
    `WoEditTable` with rows, columns, merge, distribute, clear; `WoSplitCell`,
    `WoSetColumnWidths`, `WoFormatCells`). `WoChange.moved` finds a place in
    the changed table again. Fragments (copy, paste, drag) carry tables.
  - Writer: `commands/table_edits.dart`; Insert → Table with sizes and a
    dialog; the Table tab of the ribbon is shown while the caret is in a
    table (`WoRibbonTab.isShown`); the same commands in the context menu.
    Tab and Shift+Tab go from cell to cell (after the last a new row),
    Ctrl+Tab types a tab. Dragging the border between two columns changes
    both, that at the right edge the table.
  - A selection from one cell to another selects the block of cells. Text and
    paragraph formatting, lists, styles, Delete, typing and copying as text
    work on it. Backspace and Delete do not join cells. A click in an
    empty part of a cell stays in the cell.
  - Rules of Word, measured with the commands of Word for Mac: new rows copy
    the row beside them (height, header, cell and paragraph formatting); one
    inside merged cells joins them. New columns have the width of the column
    beside them. Merging joins the paragraphs without the empty ones; rows
    merged as a whole become one. Splitting makes equal widths.
  - On purpose not as Word: a table that would get wider than the text by a
    new column is made narrower; a cell that spans the place of a new column
    gets wider; between two tables stays an empty paragraph; new cells get no
    list and no page break.
  - Tests: 21 for the model and 7 for the commands
    (`apps/office/test/table_commands_test.dart`, Flutter port). A table with
    merged, split and formatted cells opened in Word: the same structure.
    Tried in the browser (dialog, typing, Tab, block of cells, merge, colour,
    dragging a border, context menu, undo); the views of Native and Flutter
    were only analyzed, not looked at.
  - Gaps: columns do not get wider with their text while typing; copied
    cells are pasted as paragraphs or text, not as cells; no row heights by
    mouse, no moving of rows, no text to table.
  - Found on the way and corrected: `WoDocument.blank()` had neither styles nor
    settings, so Word showed new documents in Aptos and laid out tables
    differently. It now has the styles, settings (mode 15) and theme of Word
    2013 to 2021 (`src/model/blank_parts.dart`): Calibri 11 pt, 8 pt after a
    paragraph, 1.08 lines; `bare: true` gives the smallest package. The
    language is not set. Calibri Light (headings) is measured and shown with
    Carlito instead of Liberation Sans (same heights, widths within 1 %).
    A new document with headings, title, quote and a table looks the same in
    Word and in the browser.
- ☑ **M8.8 Table of contents** (2026-12-23)
  - New tab "References": Table of contents ▾ (with title, without title,
    custom: levels, title, page numbers, links; remove), Add text ▾ (the
    level of a paragraph), Update ▾ (entire table, page numbers only), Link.
    In a table the context menu has the updates too. Ctrl/Cmd+click on an
    entry, or on a link inside the document, goes to its target.
  - wo_docx: `toc.dart` (`WoTableOfContents`, `WoTocOptions`: the switches of
    the field, `WoDocument.tablesOfContents`, `linkTargetAt`), `toc_edit.dart`
    (`WoInsertTableOfContents`, `WoUpdateTableOfContents`,
    `WoUpdateTocPageNumbers`, `WoRemoveTableOfContents`). wo_layout:
    `toc.dart` (`woInsertTableOfContents`, `woUpdateTablesOfContents`) lays
    out and sets the page numbers until they stay the same. wo_writer:
    `toc_edits.dart`, `toc_dialog.dart`. Icons: `art/references.svg`.
  - Entries, their formatting, tabs and bookmarks as Word makes them,
    measured by letting Word update the same documents. On purpose other
    than Word: page numbers are always those of the finished layout (Word
    computes them once, so they may be off after inserting); existing
    `_Toc` bookmarks are kept.
  - Corrected in the layout, measured in Word: after a section break only
    that part of a space before stays by which it is larger than the space
    after before the break, and since Word 2013 none after "page break
    before"; a chain of paragraphs kept with the next ends at a page break;
    a page break at the start of a paragraph with text needs no space at the
    end of a page.
  - Tests: 12 for the model, updating all corpus documents, 4 for the layout,
    3 for the commands (Flutter port). Tables made and updated by our
    commands open in Word; same pages, lines within some 30 twips but for
    `w:position` (known gap). Doc_08: leaders as in Word, in the font we have
    for Aptos. In a document of 1000 pages inserting takes 0.16 s (Dart VM,
    not measured in the browser). Tried in the browser; the views of Native
    and Flutter only analyzed.
  - Gaps: the leader cannot be chosen, and updating makes it dots again (as
    Word does); tables with `\c`, `\b`, `\f` or `\s` get only new page
    numbers; tables as `w:fldSimple` are ignored; names of built-in styles in
    `\t` are not known in other languages; long documents are laid out
    in one go while updating; undo leaves the added styles in the file;
    footnotes and captions of the References tab are not built.
- ☑ **M8.9 Move to page and search** (2026-12-23)
  - Find and replace is a row above the status bar, shown only while it is
    needed: it never covers the text that was found, and works the same in
    all ports and on phones. It searches while typing, marks all matches
    yellow and the current one orange, and shows "2 of 6". Enter: next,
    Shift+Enter: previous, Escape: closes; Enter in the second field
    replaces and goes to the next match. "Replace all" is one undo step.
  - Page in the status bar: a button, opens "Go to page".
  - Shortcuts: Ctrl/Cmd+F; replace Ctrl+H, on macOS Cmd+Shift+H (Cmd+H hides
    the application); next and previous F3 and Shift+F3, on macOS Cmd+G and
    Cmd+Shift+G; go to page Ctrl+G, on macOS Cmd+Alt+G. Commands with
    parameter: `view.go_to_page`.
  - wo_docx: `search.dart` (`WoSearch`, `WoDocument.find`,
    `WoHistory.replaceMatch`). wo_writer: `find_edits.dart`,
    `find_panel.dart`, `page_dialog.dart`, `showMatches` and `goToPage` in
    the view. Icons: `art/edit.svg`.
  - Rules measured in Word: a space finds a no-break space, `-` a no-break
    hyphen, a straight apostrophe a curly one (not the other way round);
    soft hyphens are skipped; accents and ß are exact; hidden text is not
    found; for whole words only letters and digits are word characters. The
    replacement has the formatting of the first replaced character and,
    without "Match case", the capitals of the text found. On purpose other
    than Word: a straight double quote finds all curly ones (Word: only some),
    and hyphens are the same as characters and as elements.
  - Fixed on the way: the view captured the mouse twice when the release of
    the button was lost (assert in Native).
  - Tests: 5 for the model, replacing and undoing in all corpus documents, 3
    for the commands (Flutter port). A text of 6000 long paragraphs is
    searched in 30 to 70 ms, 72000 replacements take 5.6 s (Dart VM, not
    measured in the browser). Tried in Web (desktop and phone width) and
    Native (macOS); Flutter only analyzed.
  - Gaps: headers and footers are searched only while they are edited,
    footnotes not at all; no search across paragraphs, no special codes
    (`^p`, `^t`), wildcards or search for formatting.
  - wxDart: `WxSpinCtrl` has no `setSelection` (wxWidgets has it), so the
    dialog has a text field; for a wxDart PR.

## M9 — Drag and Drop and complex Copy/Paste ☐

- wxDart first (for a wxDart PR), 2026-12-23: `WxCustomDataObject`,
  `WxHTMLDataObject`, `WxDataObjectComposite`, `WxDataFormat.fromId()`,
  in `lib/common_non_native/misc/data_object.dart` for Web and Flutter.
  `WxClipboard`, `WxDropSource` and `WxDropTarget` work with them.
    - Web: text, HTML, PNG and custom formats on the system clipboard (copy
      and paste events, or the Clipboard API with a bitmap); HTML and other
      types dropped from outside. Flutter: only text on the system clipboard,
      the other formats within the application.
    - Native: generated and built by the user on 2026-12-23. The clipboard
      and drag and drop are tested on macOS. With `wxDRAG_ALLOW_MOVE` the
      result there is wxDRAG_RESULT_MOVE, in Web and Flutter COPY. Linux needs a change of
      `MyTextDataObject`.
    - Sample with tests: wxDart `samples/data_objects`.
- ☑ M9.1 Own clipboard format (2026-12-23): formatted text between windows,
  browser tabs and running programs.
    - `wo_writer/lib/src/window/clipboard_data.dart`: `woFragmentFormat`
      (`org.wxoffice.fragment`, `WoFragment.toXml()` in UTF-8),
      `woTextData()` (fragment and plain text in a composite),
      `WoTextReceiver`; replaces `WxMainFrame._copied`. Text copied by this
      program gives the fragment itself, so lists stay in the same document.
      A fragment of another version falls back to the plain text.
    - `WoFragment.fromXml()` now cleans what it reads (the data may come
      from any program) and refuses incomplete tables.
    - Fix: `paste()` read the clipboard only after the key event, so Web
      asked the Clipboard API (permission, text only) instead of taking the
      paste event. It now reads at once if no other paste is running.
    - Tests: `fragment_test.dart` (also in Chrome), `clipboard_test.dart` in
      apps/office. Checked in Web (Chrome, Ctrl+V between two tabs) and
      Native on macOS (two windows, two processes). Not tested: Safari,
      Firefox, Windows, Linux.
    - Limits: pictures are left out. Web: the Paste button in another tab
      gets no own format from the Clipboard API (HTML since M9.3). Flutter: the own
      format only within the program.
- ☑ M9.2 Drag and drop with these formats, also pictures (2026-12-23): from
  other windows and programs into the text, and out of the view.
    - The view starts a `WxDropSource` with the data of copy
      (`onDragData`) and has a `WxDropTarget` with
      `WoTextReceiver(formats: WoTextFormats.dropped)`: own format, picture
      files, picture, HTML, text.
    - Within a view the text is moved, with Ctrl (Option on the Mac) copied
      (`edit.drop_text`). From another window or program it is always
      copied (new command `edit.drop_data`, `woDropData()`): the source
      keeps its text, as a reported move is no proof that it arrived.
      Spaces as with paste, one undo step, the new text is selected.
    - Scrolls at the upper and lower edge during the drag.
    - Native: no Dart timers run while a drag of its own goes on, so the
      repeated drag events scroll. After a drop from another program, code
      after an `await` ran only at the next event (the text appeared at the
      next click); a `Timer.run` in `dropData()` wakes it.
    - wxDart (for a wxDart PR): `wxDRAG_DEFAULT_MOVE` in Web and Flutter;
      `WxDropEvent.setResult()` of the target counts in all ports (Native:
      `core.cpp`, see `NATIVE_CHANGES.md`).
    - Tests: `drop_test.dart` in apps/office. Tried in Web (Chromium: within
      the page, HTML and picture files from outside), Native on macOS (within
      the text, from TextEdit, into an AppKit text view and the Finder,
      between two windows, undo, scrolling) and Flutter on macOS (within
      the text, undo, scrolling). Not tested: Safari, Firefox, Windows, Linux,
      Escape during a drag, pictures in Native and Flutter. TextEdit refused
      text in the test, also from a plain AppKit window; reason not found.
    - Limits: Web: dragging out works only within the page (a browser wants
      a `draggable` element before the mouse is pressed). Flutter: only
      within the program. HTML that has only the address of a picture gives
      no picture.
- ☑ M9.3 HTML (2026-12-23): copy to and paste from other programs.
    - `wo_docx/lib/src/html/`: `WoFragment.toHtml()` (styles resolved to CSS;
      headings, lists, tables as such; `mso-…` for tabs, spaces, highlights;
      a part of a paragraph without `<p>`) and `woFragmentFromHtml()` (tags,
      `style` attributes, simple rules of style sheets; the lists of Word;
      merged cells; white space as in browsers; hostile input tested).
      Headings take the style, not the look of the page.
    - New dependency `html` (dart-lang, MIT), only its parser. In Web it is
      deferred (`html_loader.dart`, 310 KB, 90 KB compressed, at the first
      paste of HTML); the start got 56 KB larger. If it cannot be loaded,
      the plain text is pasted.
    - Lists in fragments of other documents become new lists of the same
      kind (`wo:list` in the fragment XML; not the number format or the
      first number). Built-in paragraph styles are added where missing;
      Heading 4 to 6 are new built-in styles.
    - Clipboard: own format, HTML, text. New command `edit.paste_text`
      (Ctrl+Shift+V, context menu): text only.
    - Tests: `html_test.dart` (also in Chrome), `clipboard_test.dart`. Checked
      with a document exchanged with LibreOffice (files, both directions),
      HTML of the macOS text system, Chrome (from a page into wxoffice and
      back, Ctrl+V), Native on macOS (system clipboard, both directions).
      1000 pages: copy 0.8 s, paste 6 s. Not tested: Safari, Firefox, Windows,
      Linux.
    - Checked with Word for Mac (2026-12-23), both directions: a document
      with headings, character formatting, nested lists and a table with
      merged cells, and a part of a paragraph. Fixed: border widths
      (`mso-border-alt`) and `line-height: normal` of Word, spaces at the
      edge of a part of a paragraph, headings bold in Word (it takes
      `font-weight` of headings only from a style sheet).
    - Limits: links give only their text; number formats
      and first numbers of lists are not read; Flutter: HTML only within
      the program.
- M9.4 RTF: moved to "Later" (2026-12-28, by the user).
- ☑ M9.5 Images (2026-12-23): pictures are shown, copied and pasted, and
  inserted from files. Until now they were grey placeholders. Dropping them
  into the document needs the drop target of M9.2 (files: M9.6).
    - `wo_docx/lib/src/model/picture.dart`: `WoImageData` (reads the headers
      of PNG, JPEG with Exif, GIF, BMP; makes PNG files of pixels),
      `WoPicture` (`WoObject.picture`: part, rotation, mirrored, cropped).
      `WoFragment` holds pictures with their images; `WoFragment.picture()`.
      Natural size by the resolution, not larger than the text area. Photos
      lying on their side in the file are turned in the document (`a:xfrm`),
      the file stays as it is. An image that is there already is used again;
      image parts of undone or deleted pictures are not saved.
    - View: `view/pictures.dart` decodes on demand (60 million pixels are
      kept). A click selects a picture, a second one drags it. PDF: JPEG
      images as they are, others as pixels.
    - Clipboard: a picture is taken as its file where there is one
      (`public.jpeg`, `PNG`, …), else as bitmap. HTML with `data:` images
      both ways; in Native also the temporary image files of Word. An image
      copied in a browser (HTML with an address only) comes from the bitmap.
      Nothing is loaded from the web.
    - Insert > Picture > From file. Word count: pictures and note marks are
      no words.
    - Fix: text after `mc:AlternateContent` in a copied paragraph was cut at
      the wrong place.
    - wxDart (all ports): `wxLoadBitmapFromData()`,
      `WxPDFGraphicsBitmap.fromJPEG()`; `WxClipboard.getDataAsync()` can be
      called for other formats without another question of the browser.
    - Tests: `picture_test.dart` in wo_docx (also in Chrome) and apps/office.
      Checked in Chrome (open, select, copy, paste), in Native on macOS
      (paste TIFF and JPEG, copy), the saved file in Word and LibreOffice.
      Not tested: Windows, Linux, pasting pictures from and into Word.
    - Limits: EMF, WMF and TIFF stay placeholders, SVG until M15.1 (floating
      pictures: M9b); no resizing with the mouse; not from a URL; effects are lost
      when copying; the line height ignores `wp:effectExtent`, which Word
      adds; a copied picture goes to graphics programs as a bitmap only if it
      is neither turned nor cropped, and not from Web.
- ☑ M9.6 Files dropped on the document (2026-12-28); the start page has a
  field for it since 2026-12-24.
    - Images (PNG, JPEG, GIF, BMP) go into the text where they are dropped,
      several one after the other, in one undo step (`woDropPictures()`).
    - Word documents open as with Open: here if the document is new and
      empty, else in a new window; in Web in a new browser tab, or here after
      the question whether to save, if the browser allows no tab. Where only
      one document is shown at a time, the first one is opened.
    - Other files: a message in the status bar.
    - `WoTextReceiver.files`; files come after the own format and before all
      others, so an image file is taken as it is, not as a bitmap.
    - wxDart (for a wxDart PR), Web only: an image of a page for which the
      browser announces files but gives none is taken as a bitmap as before
      (`misc/drop_target.dart`).
    - Tests: `drop_test.dart`. Checked in Native on Windows (the drop target
      called with the data object of the shell, not with the mouse) and in
      Web (Chromium, drop events made by a script). Not tested: the new tab
      after a drop in Web, macOS, Linux, Safari, Firefox.
    - Limits: not on the ribbon and the status bar; Flutter takes no files
      from outside; files copied in the file manager cannot be pasted.

- ☑ M9.7 Edit an embedded picture with the paint program (goal of the user,
  2026-12-28)
    - Double click on a picture, Edit picture in the context menu or in
      Insert > Illustrations (`picture.edit`): the image opens in a paint
      window of its own (decided by the user). Save puts it back into the
      document, as one step that can be undone; Save and close goes back
      there. New and Open are missing in that window, Save as writes a copy.
    - Where only one window can be seen (Web, phones) the paint program is
      on top of the document until it is closed.
    - `WoReplacePicture`: a new image for one picture; size, turn, mirroring
      and cropping stay, and other pictures with the same image keep it.
      `WoPictureReference` finds the picture again after changes of the
      document. If it is gone, a message says so and the image stays in the
      paint program, to be saved as a file.
    - The writer does not know the paint program: `woEditImage`,
      `WoEmbeddedImage` and `WoImageEditor` of wo_shell, set in `main.dart`.
    - A turned or mirrored picture is edited as it is shown and saved as it
      was. JPEG stays JPEG (quality 95, each saving loses a little), all
      others become PNG; of an animated GIF one picture is left.
    - Closing the document closes the paint windows of its pictures first,
      which ask whether to save.
    - A right click on a picture selects it (it set the caret beside it).
    - Tests: `picture_test.dart` of wo_docx, `image_test.dart`,
      `edit_picture_test.dart`. Checked in Native on Windows (by a program)
      and in Web (Chromium, with the mouse). Not tested: macOS, Linux, a
      phone, transparent images on the screen of the paint program, Quit
      while a picture is edited.
    - A picture that is moved in the document while the paint program is open
      (2026-12-29) stays the picture that Save changes, also if another one
      shows the same image: it keeps its number (`wp:docPr`) when it is
      inserted again and the number is free. Before, Save said that it was not
      in the document any more. Deleted: that message, and the image stays in
      the paint program; after Undo in the document Save works again. Tried in
      Native on Windows by a program, in Flutter by `edit_picture_test.dart`.
    - Limits: a cropped picture is shown whole; one turned by another angle
      than 90° is edited upright; EMF, WMF and TIFF cannot be edited; the paint
      program still has only lines and rectangles, and no zoom.
- ☑ The same for drawings (SVG): M17.4.

## M9b — Floating pictures ☑
Goal: "Evaluate free floating images, how to attach image to either page or
text."

How .docx does it: a floating object always belongs to a place in the text
(its anchor), which decides on which page it is. What its position counts from
is a separate choice for each direction: the page or its margins (it stays
where it is while the text on the page moves), or the paragraph, line, column
or character (it moves with the text). So "attached to the page" is
`relativeFrom="page"` or `"margin"`, "attached to the text" is `"paragraph"`.

- ☑ M9b.1 Show them, and the text around them (2026-12-30)
    - Model: `WoFloating` (`WoObject.floating`, null if the object is in the
      line): position, wrapping, distances, order; from `wp:anchor` and from
      VML shapes (`w:pict`).
    - Layout: `WoPlacedContent.floats` with the place of each object. A line
      can have several parts side by side. Text beside (both sides, left,
      right, the larger one), above and below, in front of or behind the
      object. Objects with a fixed place also push away the text before their
      anchor: the page is then laid out again. Also in headers and footers.
    - View and PDF: pictures behind the text first, the others last, in their
      order. A click selects a picture; one behind the text only where there is
      no text.
    - Tests: `floating_layout_test.dart` (also in Chrome), `decoration_test.dart`,
      `floating_picture_test.dart` of the app. Checked in Web (Chromium, with
      the mouse) with a made document. Not tested: Native, macOS, Linux, a
      document made by Word.
    - No Word was at hand; its rules were measured in M9b.4.
    - Limits: shapes and text boxes are not drawn (a placeholder where text goes
      around them).
- ☑ M9b.2 Change them (2026-12-30)
    - Layout > Arrange > Wrap text, also in the context menu of a picture:
      in line with text, square, top and bottom, behind or in front of the text
      (`layout.wrap_text`); move with text or fix position on page
      (`layout.attach_picture`). The menus check what is set
      (`WoMenuEntry.isChecked`). The picture stays where it is shown.
    - A floating picture is dragged with the mouse, also to another page; a
      frame shows where it goes, Escape ends it. For programs `picture.move`
      (points from the corner of the page, for the selected picture).
    - A picture that moves with the text is attached to the paragraph beside
      which it is put; one that is fixed on the page keeps its anchor unless it
      goes to another page. What its position counts from is known to the
      layout only, so it is placed, laid out and corrected until it is where it
      was put (`_placePicture()` of the main frame), as one step to undo.
    - Model: `WoPlacePicture`; the anchor keeps what is not about its place
      (outline of a tight picture, attributes of others). Copied, cut and
      dropped pictures stay floating (`w:place` in the fragment), except in
      notes.
    - Tests: `picture_test.dart` of wo_docx, `floating_picture_test.dart` of
      the app. Checked in Web (Chromium): drag, both menus, cut and paste.
      Not tested: Native, macOS, Linux.
    - Limits: pictures only, not shapes, nor pictures in the old VML format; a
      picture cannot be dragged out of a table cell, header or note; not with a
      finger; no snapping to margins.
- ☑ M9b.3 The rest of Arrange (2026-12-30)
    - Bring forward and send backward (`layout.bring_forward`,
      `layout.send_backward`; `to`: `step`, past the next object,
      or `front` / `back`), also past shapes, among the objects of the page
      that are, as the picture, in front of or behind the text. The objects
      share the numbers they have (`WoOrderObject`). A `z-index` behind the text
      counts as in Word: -251657216 is `relativeHeight` 251659264.
    - Align (`layout.align`): left, center, right, top, middle or bottom,
      between the margins of the page.
    - The selected picture, also one in the line, has handles: a corner keeps
      the proportions, an edge does not; for programs `picture.resize`
      (`WoResizePicture`). An aligned picture stays aligned.
    - Wrap text > Distance to text: the space on the four sides and on which side
      there is text (`layout.picture_distance`, for programs
      `picture.distance`).
    - Tests: `picture_test.dart` of wo_docx, `floating_picture_test.dart` of
      the app. Checked in Web (Chromium): handles, menus, the dialog. Not tested:
      Native, macOS, Linux.
    - Limits: the order cannot be changed across pages; group needs several selected objects and stays disabled;
      pictures cannot be cropped or turned here.
- ☑ M9b.4 Compared with Word (2026-12-30)
    - Over 100 made documents were opened in Word (Microsoft 365, Windows) by
      automation, and the places of the lines and objects compared with ours.
      The numbers are in `floating_layout_test.dart`. What Word does, and now we:
        - A paragraph counts from the top of its space before; the first line
          takes that space with it below an object.
        - Beside an object there is text from a quarter of an inch on (indents
          included) if the word fits. In documents of Word 2010 and before
          (compatibility mode below 15) a word that does not fit is broken.
        - An object that moves with the text and has text around it stays on the
          page, from left to right and, since Word 2013, between the margins
          above and below. If it would have to go up into its own line, that line
          goes to the next page. In front of or behind the text it stays where it
          is, also outside the page. In headers only the old modes move it.
        - An object that reaches into the text before its paragraph pushes that
          away, too, and stays where it was found.
        - Tight and through follow the outline (`WoFloating.outline`); with
          through there is text in holes. Where an outline leaves no room, the
          line goes down by its own height.
        - Table cells: `page` counts from the cell across, from the top of its
          text down; the object stays in the cell, all paragraphs of it go around
          the object, and the row grows with it.
        - A floating object does not make its line higher.
        - Bring forward and send backward pass the next object, also one that
          does not overlap.
      These were right already: fixed places with text before the anchor, sides,
      distances, objects in headers, tables below and beside objects.
    - 25 documents changed by us (moved, resized, ordered, other wrapping, copied)
      open in Word without a message, with the pictures at the same places.
    - A picture with text around it that is dragged into the top margin stops
      at the text; in front of the text it goes there.
    - Limits: in old modes a few lines beside objects break in another way (words
      in narrow gaps, a line that begins exactly at the bottom of an object), and
      a table whose first cell has margins of its own is too far left; an
      object in the middle of a justified line is up to a space too far right;
      objects in table cells of headers as before. Not measured: columns that
      are balanced, right-to-left text, objects in nested tables.

## M10 — Collaboration ☐ (after version 1.0)
Put off until after version 1.0 (2026-12-31, by the user).
- Comments from different contributors - how are they identified in MSO 365?
- Evaluate a pure Dart CRDT, map the model operations onto it
- Serverless sync (LAN sockets / WebRTC / shared folder), cursors of others (awareness)

## M11 — Local fonts, CJK and font embedding ☐
At the very end, like the collaboration features (M8).
- Use the fonts installed on the system (beyond the bundled Liberation,
  Carlito and Caladea): find them, read their metrics with the tool of M2,
  draw with them in all ports
- Chinese, Japanese and Korean (CJK), with the local fonts, as no font for
  them is bundled:
  - draw, measure and embed them in the PDF with an installed font (until
    then: a font of the system in the view, boxes or gaps in the PDF);
    embedded as subsets, in wxDart (`WxPDFFont.fallbacks` is there)
  - where none is installed, perhaps load a free one on demand (Noto
    Sans/Serif CJK, OFL: several megabytes per style, too big to bundle)
  - the height of the lines as in Word: 1.3 times that of the font
- Fonts embedded in .docx files (`word/fonts/`, obfuscated `.odttf`): read
  and use them; optionally embed fonts when saving (Word's "Embed fonts in
  the file", also subsets), respecting the embedding permissions of a font
- Optionally an installed Aptos (and other fonts without a free metric
  compatible font) instead of the fallback, see Decisions
- Keep layout deterministic: the same document must lay out identically
  wherever the same fonts are available; a clear fallback where not

## M12 — Mobile screens and touch ☐
Noted 2026-12-24, by the user; the number is not an order.
- Adapt the window to a mobile screen: ribbon, panes, status bar (what is
  there already: touch mode, M0.4, and the fixes for Mobile Chrome in M5)
- ☑ M12.1 Ribbon tabs on a narrow screen (2026-12-24, brought forward by the
  user: the tabs were cut off on a phone)
  - At most three tabs at a time, fewer if a label would be cut off. At the
    right a button with one dot per group of tabs, that of the current group
    larger; a tap shows the next group, after the last one the first. The
    active page stays until a tab is tapped.
  - Calculated in `onSize`: turned to landscape all tabs are shown if they
    fit (from 600 px), turned back the group with the active tab.
  - wxDart (shared ribbon code, all three ports; wxDart PR, not committed by
    Claude): `WxRibbonBar._layoutTabGroups()`,
    `WxRibbonArtProvider.drawTabGroupButton()`; only in touch mode. Also
    fixed in wxDart Web: an exception in the first size event when a handler
    creates child windows (`_sendSizeEventsRecursive`).
  - Tested in Web (320, 375 and 740 px wide, turned both ways, the Table tab,
    desktop width). Flutter and Native are only compiled (Native has no touch
    mode on the desktop); not tried on a real phone.
- Touch selection, different from the classical one with the mouse: select
  and change the selection with the finger (e.g. handles at both ends); in
  wxDart Flutter too, where the press gestures are still missing (see M5)
- ☑ Text size in the chat and in the list of comments (2026-12-27): both measured
  their lines with `WxWindow.getTextExtent`, which includes `WxApp.getTextScale()`,
  but drew them with a DC in the size of the font. With a larger text size (Flutter:
  that of the system, Web: 15/13 on finger devices) the lines were too small, broke
  too early and were too far apart. They are drawn with the scaled font now
  (`agent_panel.dart`, `comments_panel.dart`; `text_scale_test.dart`). Tested with
  the Flutter port at 1.5; Web and Native only analyzed, no real device tried.

## M13 — Before the MCP server ☑
Order decided on 2026-12-24, by the user.
- ☑ M13.1 Links and notes (2026-12-24): insert, change, remove and open links;
  insert and edit footnotes and endnotes
  - Links: Cmd/Ctrl+K, Insert, References and the context menu; to an address
    or to a heading; Cmd/Ctrl+click opens. Only http, https, mailto and the
    like (`woIsSafeUrl`). Text typed at the edge of a link stays outside.
    Copied with the text, also as HTML. Gap: of HYPERLINK fields and of links
    to bookmarks of another document only the text is copied.
  - Notes: `WoInsertNote`; parts, separators and styles are added where
    missing. A note goes with its reference, whatever deletes it, and comes
    back with undo; it is copied with the text (a new note where it is
    pasted; in headers and notes only the text).
  - Editing notes: `WoTextMap.notes` is the text of all footnotes (or
    endnotes) over all pages; a click into a note edits it, a double click
    goes from the reference to the note and back, Esc goes back.
  - Shortcuts as in Word for Windows: Ctrl+Alt+F and Ctrl+Alt+D.
  - Tested in the browser (footnote: insert, type, back, double click). Not
    tried: endnotes and heading links in the browser, copying links there; the
    views of Native and Flutter.
  - Gaps: no dialog for number format, start and place of notes; find and
    replace searches the text that is edited, notes only in a note
- ☑ M13.2 Automatic backup of changed documents, and recovery after a crash
  (2026-12-24), for the writer and the paint program
  - `WoBackup` (wo_shell, `recovery.dart`): written 2 s after the last
    change, at the latest 15 s after the first one; for documents that take
    long to save more rarely (at most a twentieth of the time). Deleted when
    the document is saved, unchanged again, or closed by the user.
  - Every run (in a browser every tab) has a folder of its own and holds a
    lock (Web Locks; a locked file elsewhere), which goes with it however it
    ends. Folders without a lock are what is offered (`woOfferRecovered`):
    on the start page, and in a browser tab that was reloaded.
  - Place: in a browser its own storage (hidden folder
    `.wxoffice-recovery`), on macOS `~/Library/Application Support/wxoffice`,
    on Windows `%LOCALAPPDATA%\wxoffice`, on Linux `~/.local/share/wxoffice`.
  - A recovered document is a new one, "Report (recovered).docx": it does not
    replace the original until the user saves it there.
  - wxDart: `WxBrowserFileStore(persist: false)` (no question of Firefox),
    `WxFileStoreDialog` shows no hidden files, `WxStandardPaths.getTempDir`
    and `getConfigDir` in Web, too (empty).
  - Tested: in the browser (tab closed without a question, start page, Open);
    on macOS the files and the lock (`recovery_test.dart`), Native with a
    process killed while a document was open (Open and Delete). Not tried:
    Flutter in the window, Later, several documents, the paint program,
    Windows, Linux, mobile.
  - Safari deletes what a web site has stored after about a week without a
    visit: the first time a file is saved in "This browser" there, a notice
    says so and advises a copy (`woNoticeBrowserStorage`, 2026-12-24). Tested in
    Chromium that calls itself Safari; not tried in Safari itself.
- ☑ M13.3 Comments: show, add, answer, change, resolve, delete (2026-12-24)
  - Model (`comment.dart`): `commentThreads`, `WoAddComment`,
    `WoReplyToComment`, `WoSetCommentText`, `WoResolveComment`,
    `WoDeleteComment`; answers and "resolved" are in `commentsExtended.xml`,
    as Word 2013 and later write them. A comment goes with the last character
    it is about, otherwise it stays with the rest of its text.
  - Window: tab Review, a pane at the right (`WxCommentsPanel`), the text
    marked yellow (not in the PDF); it opens by itself for a document with
    open comments if the window is wide enough. Ctrl/Cmd+Alt+M begins a
    comment on the selection or the word at the caret, Ctrl/Cmd+Enter sends.
  - The name of the author is asked for in the pane and remembered
    (`woUserName`; the first setting wxoffice keeps).
  - Tested in the browser (add, answer, resolve, delete, undo) and in Native
    on macOS (show, answer, resolve), the model
    with saving and reading; Word opens a file from here with footnote,
    endnote, comment, answer and link without repairing it. Not tried: a file
    with comments from Word in the window; the pane in Flutter and on a
    phone.
  - Gaps: comments are not copied with the text; none in headers and notes;
    comments of the text of text boxes are listed but not marked; formatting
    within a comment is not shown and lost when its text is changed
- ☑ M13.4 Command layer for programs (2026-12-24): what the MCP server will
  call
  - wo_core: `WoCommandRegistry.call(id, json)` returns data or an error with
    a code (`WoCommandResult`, `WoCommandError`) and never throws;
    `WoDataCommand` returns data, also later (`Future`); parameters have
    allowed values and limits, unknown ones are refused; `WoCommand.toJson`
    is the JSON schema for the tool list. `WoCommand.use` tells which
    commands ask the user or have no function yet; `call` refuses them.
  - New package `wo_automation` (pure Dart): `doc.…` commands. Read: info,
    outline, read, formatting, find, tables, notes, comments, styles. Change:
    insert, replace and delete text and paragraphs, format, style, list, link,
    note, comments, tables, undo and redo. Places are paragraph ids and
    offsets; every call is one undo step and changes nothing if it fails;
    with `version` an edit is refused if the document has changed since.
  - Window: `doc.selection` and `doc.select`, so that the commands of the
    ribbon can be used, too; `file.open_path`, `file.create`, `file.save_to`,
    `file.export_pdf_to` without a dialog. Other files are replaced only with
    `overwrite`, changes that are not saved are never dropped. The selection
    of the user stays on its text and the view does not scroll
    (`WoKeptSelection`).
  - Model: `WoDeleteParagraphs` (whole paragraphs; the others keep their
    formatting and id).
  - Decisions: a package of its own, so that it can be used and tested
    without a window; lengths in points and colours as #RRGGBB for programs;
    a new blank paragraph behind a table goes if text follows.
  - wxDart: `WxBrowserFileStore.exists` is false, not an error, if the folder
    is missing.
  - Fixed on the way: after opening a document in the same window the font
    box showed the wrong font.
  - Tested: random commands on the corpus with undo of all, a real window in
    Flutter (`program_commands_test.dart`), in the browser and in Native on
    macOS. Not tried: Windows, Linux, phones, cloud stores.
  - Gaps: no commands for programs for pictures, page setup, headers,
    table styles or cell formatting by id (they work after `doc.select`); no
    merged cells when a table is inserted; no list of the windows and none of
    the files in a store
- ☑ M13.5 Levels of access for programs (2026-12-24, decided by the user)
  - Level 0 `read`: reads the open document. Level 1 `edit` (what a program
    gets if nothing else is chosen): changes it, too; the user sees it, can
    undo it and saves it or not, so no change is confirmed one by one. Level 2
    `files`: opens, creates, saves and exports, only in the folders the user
    has chosen (`..` and links out of them are refused); a document may
    always be saved into its own file.
  - `WoGrant` (level and folders) is given with every
    `WoCommandRegistry.call`; `WoCommand.access` is the level a command
    needs; `commandsFor(level)` is the tool list. What is not allowed is
    refused (`not_allowed`), not only left out of the list. `file.folders`
    tells the folders; where the document lies is told from level 2 on.
  - Tested in a real window in Flutter (`program_commands_test.dart`); not
    tried in the browser or in Native.
  - The dialog to choose them says that a cloud model gets the text of the
    document (M13.6).
- ☑ M13.6 MCP server for agents, in Native (2026-12-24)
  - The agent starts `wxoffice-mcp` (`helper/`, C++ with wxWidgets as decided by
    the user, about 400 lines), which passes its calls on to the open wxoffice
    over 127.0.0.1; how it works: `helper/README.md`. Its idea, few tools and a
    folder for agents come from reading the public documentation of ArtCraft's
    apps (storytold on GitHub).
  - `WoMcpTools` (`wo_automation`): the `doc.` and `file.` commands are tools
    (`doc_find`, 25 to 40 of them), all others are reached with `find_command` and
    `run_command`. With several allowed windows a call must name one
    (`list_windows`); none is guessed.
  - `WoAgentLink` (`wo_writer`, `agents/`): the user allows agents in a window
    with File > AI agents; this ends when it is closed and is never on from the
    start. The level and the folders (default `Documents/wxoffice/Agents`) are
    remembered. The status bar shows what is allowed. A window that an agent
    opens is allowed, too. wxoffice listens only while a window is allowed.
  - `doc.page_picture`: a page as PNG (level 0), drawn as on the screen without
    caret, selection and marks. wxDart Web lacked
    `WxGraphicsContext.fromMemoryDC`, Web and Flutter `WxGraphicsContext.flush`:
    added there (wxDart PR).
  - No clicks and keys by agents: they would get around the levels.
  - Found first: wxDart Native handles network requests at once (8 ms), also
    while wxoffice is hidden in the background for 40 s.
  - Tested: the helper with a wxoffice made up (`helper/test_helper.py`: lost and
    new connections, a stranger at the port, 3 MB messages), a real window with
    the real helper in Flutter (`agent_link_test.dart`) and in Native on macOS
    (by a script, 0 to 30 ms per call). The dialog was looked at in wxDart Web
    only. Not tried: a real agent, Windows, Linux.
  - New documents without a window (2026-12-28, wished by the user): the
    checkbox "Agents may create new documents" on the page "AI agents" of the
    start window (off at first, setting `agentCreate`). wxoffice then listens as
    long as it runs, and `file_create` makes a document in a window of its own
    where the agent may read and change, whatever the level elsewhere is
    (`WoAgentDocuments`, `WoAgentLink.accessOf`); once the user chooses a level
    in that window, that one counts. Files still need level 2. Where one
    document is shown at a time (Flutter) it fails while one is open. Tested
    with a stand-in agent through the helper in Native on Windows and in
    Flutter (`agent_create_test.dart`). wxoffice itself must run: an agent does
    not start it. If two run, the first keeps the connection; when it ends the
    other does not take over.
- ☑ M13.7 Chat with an agent, with a stand-in for it (2026-12-25, idea of the
  user: buttons run the tools of MCP as if there was an agent, and the left side
  shows what happens; one day an agent takes their place)
  - First the desktop way was tried further: Claude wrote a document (title,
    headings, list, table, footnote, link, comment) in the Native app through
    `wxoffice-mcp`, choosing each call from what the tools returned, and looked at the
    page picture. Calls took 0 to 30 ms; what was not allowed, out of date or out
    of range was refused with a usable reason. The client was a script, so
    Claude Code itself as the client is still not tried.
  - Changed after that: `find_command` looks into the parameters, too
    ("landscape" found nothing); `doc_read` names styles as `doc_styles` does
    ("Heading 1", not "heading 1").
  - `WoAgent` (`wo_automation`) is what an agent in the chat has to be,
    `WoAgentChat` the messages and the calls: the same MCP messages to
    `WoMcpTools` as from outside, but within the program, so also in the browser.
    `WoDemoAgent` knows seven requests by heart; the name of a tool with JSON can
    be typed, too. "Undo your changes" stops if the user has changed something
    since.
  - `WxAgentPanel` (`wo_writer`), View > Agent chat: at the right, in place of
    the comments; every call with its result, half a second between them, Stop.
    Level `edit`, this window only.
  - For a real agent: another `WoAgent`, its own choice of level, and the notice
    that the text leaves the computer (as in File > AI agents).
  - wxDart Flutter (wxDart PR): `getVirtualSize` failed before the window
    was built, `getViewStart` divided by zero if one direction does not scroll
    (that hit the comments, too).
  - Tested: `agent_chat_test.dart`, `agent_panel_test.dart` (a real window in
    Flutter), by hand in Native on macOS and in the browser. Not tried: Windows,
    Linux, dark mode.
  - On a phone (2026-12-25, idea of the user): nothing has room beside the
    document, so the chat is a frame over it (`WxAgentFrame`, below 600 x 500
    pixels in Web and Flutter). It goes when the agent calls a tool that may
    change something (`readOnlyHint`), an info bar with Stop shows that it works,
    and at the end the bar has its last words and the way back (Chat). A question
    is answered in the frame. Opened again while the agent works, it stays. If
    there is no height for the buttons, they are in a menu.
  - The chat goes on without a view: `WoAgentSession`, shown by `WxAgentPanel`.
  - wxDart Flutter (wxDart PR): `destroy` of a frame freed its windows while the
    page still moved out ("FocusNode was used after being disposed").
  - Tested: `agent_frame_test.dart` (Flutter), in the browser at 375 x 812 and
    812 x 375. Not tried: a real phone.
- ☑ M13.8 Setting up agents from wxoffice (2026-12-25, idea of the user)
  - `wxoffice-mcp --status | --install | --uninstall` enters wxoffice in the
    settings of Claude Desktop, Claude Code and GitHub Copilot (`helper/setup.cpp`,
    how: `helper/README.md`); File > AI agents has a line with a button for each.
  - Copilot in VS Code and in the terminal share `~/.copilot/mcp-config.json`
    (documentation of VS Code, 2026-12; `mcp.json` of VS Code is outdated). For the
    Copilot of Windows and Microsoft 365 no way for a local program was found
    but the agent registry of Windows (see Later).
  - In Native nothing asynchronous goes on while a modal dialog is shown: the
    helper is run synchronously. For the same reason the line "An agent is
    connected" in that dialog does not change while it is open.
  - Tested: `helper/test_setup.py` (made up home folder: files of all kinds, links,
    rights, a made up `claude`), the dialog in Native on macOS with a made up home
    folder. Not tried: the real agents, Windows, Linux.
  - Goose, Jan (both Apache 2.0, the model is the choice of the user, also a local
    one) and ChatGPT added the same day. The ChatGPT app for the desktop starts
    local MCP servers and shares `~/.codex/config.toml` with Codex
    (documentation of OpenAI, 2026-12); in a browser it only takes servers on the
    net. The dialog has a line for each agent on this computer and names the
    others. Formats from the documentation and the sources of the agents;
    checked with other readers of TOML and YAML in `test_setup.py`.
  - The button in the status bar is always there where agents are possible
    (idea agreed with the user): "AI agents: off", and a menu to let them read, or
    read and change, or to end it. Files need folders and stay in the dialog. The
    commands behind it (`file.agents_off`, `_read`, `_edit`) are for the user alone;
    an agent that calls them is refused (`agent_access_test.dart`).
  - `helper_mcp/`: the same program in pure Dart, to compare (idea of the user).
    It passes the same tests with about a third less code and starts faster; the
    figures and what signing for macOS needs are in its README. Decided by
    the user the same day: wxoffice and the packages use the Dart one, which the
    scripts in `packaging/` compile. The C++ one stays until the Dart one has
    run on Windows and Linux. The package for macOS was built with it and the
    program in it tested; signing with a certificate was not tried.
  - Found on the way: in the packages for Linux `wxoffice-mcp` was not executable.
  - Idea for later: a small `WoAgent` in the chat pane that calls a model of the
    user's choice through the interface of OpenAI, which Jan and others offer
    locally, too.

- ☑ M13.9 Images for agents (2026-12-29, wished by the user)
  - Paint has tools of its own for agents (`package:wo_automation/image.dart`, a
    library apart so that wxDart Web loads it with paint): `image_create`,
    `image_info`, `image_picture` (to look at it), `image_draw` (many shapes in
    one call and one undo step: line, rectangle, ellipse, polygon, path, fill),
    `image_place_picture`, `image_crop`, undo and redo; `image_save_to` with
    level 2. Coordinates are pixels.
  - `doc_insert_picture`: into the text or as a paragraph of its own, size in
    points, with alternative text. The picture comes from a window of paint
    (`imageWindow`, so nothing goes through the agent), from a file (level 2,
    folders of the user) or as base64.
  - The user allows it as for documents: "Agents may create new documents and
    images" on the page "AI agents", or in the status line of a paint window
    (`WoAgentGate`: paint does not know the writer, where the link is).
    `list_windows` tells documents and images apart; the tool list has the tools
    of all windows.
  - Commands of paint that open a dialog, use files or the clipboard are for the
    user alone now (`WoCommandUse.user`): an agent could have called them.
  - `wo_core`: `WoParamType.objects`, a list of objects as a parameter.
    `wo_image`: `WoDrawPolygon`, `WoEditGroup`, `WoImage.resized`. Files by path
    (`woFileAt`, `woIsAllowed`, ...) are in `wo_shell` now, for both programs.
  - Found on the way: "AI agents: off" chosen right after a level was taken back
    when the settings had been written (`agent_access_test.dart` failed on
    Windows); `WoAgentLink.setAccessOf` looks now whether it still holds.
  - Tested: Dart tests of the packages, the tests of the app in Flutter, and in
    Native on Windows the whole way through `wxoffice-mcp`: an image made, drawn
    in, saved, inserted into a document from its window and from a file, wrong
    input and other folders refused. Web: compiled only. Not tried: macOS,
    Linux, the saved document in Word, a real agent.
  - The tests of the app keep settings, backups and the address for agents in a
    temporary folder now (`test/flutter_test_config.dart`): they had written into
    the folder of the user.
  - Every window stops its timers in `dispose` (rule of the user, 2026-12-29).
    The blinking caret, the layout and the title of a document went on after it
    was closed; `timers_test.dart`. A name typed in the settings is saved also
    when the window is closed at once.
  - `corpus_roundtrip_test.dart` has one test that fails on Windows, before this
    step too: it looks for `/libreoffice/` in a path with `\`.
  - Limits: no text in images and no smooth edges (paint has neither yet); an
    agent cannot open an image file in a window, only place it in one; pictures
    in a document cannot be listed, resized or replaced by agents.

## M14 — Tracked changes ☐
A large project of its own (2026-12-24, by the user), after the comments:
show insertions and deletions, record them while editing, accept and reject.
Best there before an AI works on important documents.
Split into steps on 2026-12-28; the order may change. After M14.1 it goes on
with M9 (M9.6, then M9.7, both done), decided by the user.

- ☑ M14.1 Read and show the changes of a document (2026-12-28)
  - `wo_docx/lib/src/model/revision.dart`: `WoRevision` (kind, author, date),
    `paragraph.trackedRuns` (also the deleted runs), `paragraph.trackedMark`,
    `paragraph.hasTrackedFrame`, `document.revisionAuthorIndex()`. Deleted text
    is still no part of `WoParagraph.text`, so all offsets, the search and the
    commands of programs stay as they are.
  - `wo_layout`: `showRevisions` of `WoLayoutJob` and `woLayoutDocument` (off
    unless asked for). Deleted text gets boxes of length 0
    (`WoLayoutBox.isDeleted`): the caret goes over it, a click into it goes to
    its place. Without the setting the layout is as before.
  - Shown as in Word: inserted text underlined, deleted text struck through,
    in a colour for each author; moved text green with two lines; a grey bar
    beside every line with a change, also for changed formatting and for
    inserted or deleted table rows; ¶ where a paragraph mark was inserted or
    deleted. In headers, footers and notes, too, and in the PDF as in the view.
  - Review > Show changes (`review.show_changes`), on at first: off shows the
    text as if all changes had been accepted.
  - Limits: paragraphs with a deleted mark are not joined when the changes are
    hidden; deleted note references and floating pictures are not shown; who
    changed something and when is shown since M14.2; where a
    paragraph goes on in a column of another width, deleted text right at the
    break is left out.
- ☑ M14.2 Accept and reject, with undo: one change, those of the selection, all
  (2026-12-31)
  - `wo_docx/lib/src/model/revision_edit.dart`: `document.trackedChanges`, the
    changes as a user sees them (`WoTrackedChange`: runs, paragraph marks and
    table rows of the same kind and author that follow each other are one),
    and the edit `WoResolveChanges(changes, place, accept: …)` or
    `WoResolveChanges.all`. Paragraphs are joined where a mark goes, table rows
    go as a whole, both halves of moved text are always done together, and
    comments and notes go with their references.
  - Review > Previous change, Next change, Accept change, Reject change, Accept
    all changes, Reject all changes (`review.…`;
    `wo_writer/lib/src/commands/change_edits.dart`). After accepting or
    rejecting one, the next one is selected. With selected text, all changes in
    it are accepted or rejected in one step.
  - Who changed something and when: in the status bar while the caret is in a
    change, and in the context menu above Accept and Reject.
  - Limits: changes in text boxes and comments only with "all"; single
    inserted, deleted or merged cells, the numbering of a paragraph and marks
    in formulas are left as they are; a selected deletion is not highlighted
    (it has no length), only the caret stands there; in touch mode who and
    when is shown only in the context menu.
- ☑ M14.3 Record while editing (2026-12-31)
  - `wo_docx/lib/src/model/revision_record.dart`: `document.isTracking`
    (`w:trackRevisions`, kept in the document) and the edit `WoSetTracking`,
    which can be undone. While it is on, `WoDocument.apply` marks what the edits
    do as changes of `document.editorName` (the window sets `woUserName`). A
    document that asks for tracking is now edited with it.
  - Recorded: typing, deleting, Enter, pasting, replacing, dragging (as a
    deletion and an insertion), fields, notes, the text of links, page and section breaks,
    new tables, inserted and deleted table rows, emptied cells, and the
    formatting of text and paragraphs (`w:rPrChange`, `w:pPrChange`, also
    styles and lists). What one has inserted oneself is really removed when
    deleted, and its formatting is not recorded. Formatting set back to what it
    was is no change any more.
  - Text typed into an insertion of somebody else splits that one and gets the
    name of who typed it (it went under the other name until now).
  - Offsets stay as without recording. A paragraph end that is only marked as
    deleted does not join the paragraphs: Delete goes over it, Backspace too.
  - Review > Track changes (`review.track_changes`, Ctrl+Shift+E); turning it on
    also shows the changes. The status bar shows "Track changes: on"; a click
    there ends it.
  - Tests: `revision_record_test.dart` (with random edits: rejecting all gives
    the text and formatting from before, accepting all the text as edited
    without recording, undo the same XML), the random edits of
    `commands_test.dart` also with recording, `change_commands_test.dart`.
  - Limits, just done without being recorded: columns and merged cells, the
    formatting of tables, changes of pictures (inserting and deleting is
    recorded), page setup, tables of contents, links on text that is there.
    `w:documentProtection` is not evaluated. Files were not opened in
    Word yet.
- ☐ M14.4 Agents: their changes as suggestions, if the user wants that. Until then
  they are recorded under the name of the user while recording is on.

## M15 — SVG drawings in documents ☑
Wanted by the user (2026-12-29); in the order of version 1.0 since 2026-12-31.
- ☑ M15.1 Show them in the writer, on the screen and in the PDF (2026-12-31)
  - Word keeps a PNG beside the SVG (`asvg:svgBlip` in the `extLst` of `a:blip`).
    That PNG was shown until now, blurred when enlarged; only pictures without one
    were placeholders. `WoPicture.svgPart` is the drawing, `WoPicture.part` the
    PNG, or the drawing if there is none.
  - `WoSvgImage` (wo_docx) reads the size and brings the drawing into the form that
    all ports know: style sheets with simple selectors, which Word writes and
    flutter_svg ignores, become `style` attributes; scripts and references to other files
    are left out. The document itself is not changed.
  - Drawings with text, filters, masks, patterns, markers, nested `svg` or anything
    unknown (`isPortable` is false) are shown as the PNG beside them; without
    one the SVG is drawn as well as the port can.
  - `WoPictureCache` makes a bitmap for the size on the screen and a new one
    after zooming; until it is there, the one before is enlarged. In the PDF it is
    an image with 300 pixels per inch, at most 16 million pixels; as vectors
    only with M16 and M17. wxDart was not changed.
  - The three renderers compared with a style sheet, gradients, `clipPath`, `use`,
    opacity and dashes: flutter_svg and Chromium differ in 0.6 % of the pixels
    at most (the ends of the dashes); LunaSVG (Native on Windows) by eye.
  - Tests: `svg_image_test.dart` (also in Chrome), `picture_test.dart` of the app.
    Looked at in Web and Native on Windows at 100 % and 300 %, and in the PDF.
    Not tried: files written by Word itself, Safari, macOS, Linux.
  - Limits: Paint edits the PNG and the SVG is dropped then. In Native a turned picture has jagged
    edges.
- ☑ M15.2 Insert them, from a file and by agents (2026-12-31)
  - Insert > Picture and files dropped on the document take `.svg`. As Word does it,
    both are written: the SVG as it is (only namespaces that are not declared
    are added) and a PNG of it with four times its size in CSS pixels, at most 2000
    pixels long. `woReadPicture` (wo_writer) draws the PNG with the port;
    `WoImageData.withSvg` holds both, so the edits of the model stay as they were.
  - Copying keeps the drawing within wxoffice, also one without a PNG
    (`WoImageFormat.svg`); other programs get the PNG in the HTML.
  - Agents: `doc_insert_picture` has the parameter `svg` with the text of a drawing; `path`
    and `data` take SVG files too. A `note` in the result says when WxOffice shows the
    PNG because the drawing is not portable (see M15.1).
    `WoPictureHost.decodePicture` makes the PNG; without a window SVG is refused.
  - Tests: `svg_image_test.dart` (also in Chrome), `picture_test.dart` of
    wo_automation and of the app. Checked: files dropped in Web, the command for
    agents in a window of Native on Windows, and the written file in Word, which
    takes the drawings as graphics, draws them alike and keeps both files when
    saving. Not tried: the file dialog, macOS, Linux, Safari.
  - Limits: SVG on the clipboard of other programs and in pasted HTML is not taken;
    `.svgz` is not read.

## M16 — Curves and gradient fills in wxDart ☑
Required for wxDart 1.0 and WxOffice 1.0 (2026-12-31, by the user). In all three
ports with the names of wxWidgets, and in `WxPDFGraphicsContext`; for a wxDart
PR, Native through `NATIVE_CHANGES.md`.
- ☑ M16.1 Bézier curves in `WxGraphicsPath` (2026-12-31): `addCurveToPoint`,
  `addQuadCurveToPoint` in all three ports; until then only `WxPDFGraphicsPath`
  had them.
  - Native: exported by the hand-written `utils.cpp`, an extension in `utils.dart`
    (`WxGraphicsPathCurves`), nothing generated was changed; it passes calls on to
    the path of a PDF. Needs a new bridge library: built for Windows, **still to
    be built on macOS and Linux**, where wxDart Native does not start without it.
  - Found and fixed: Flutter and the PDF ignored the `fillStyle` of `fillPath` and
    `drawPath` (Flutter always filled by the winding rule, the PDF by odd-even). In
    Flutter a line or curve without a current position began at 0,0; now at its
    first point, as in wxWidgets.
  - Tests: `graphics_path_test.dart` of the app. The same drawing in Web, Flutter,
    Native (Windows) and as PDF compared: Flutter differs from Web in 0.04 % of the
    pixels, Native in 1 %, along the edges (half a pixel).
  - Open: with `setPen` corners are round in Native, as in wxWidgets, and pointed in
    Web, Flutter and PDF. `setPenWithConstantColour` has the same default in all
    three ports; Draw should use it and name the join.
- ☑ M16.2 Linear and radial gradients as brushes, with several colour stops
  (2026-12-31): `setBrushWithLinearGradient`, `setBrushWithRadialGradient` and
  `WxGraphicsGradientStops` in all three ports and in the PDF.
  - PDF: shading patterns, for pens too (until then one colour); colours of
    different opacity through a soft mask.
  - A radial gradient may begin beside the centre (`fx`, `fy` of SVG). Direct2D of
    wxWidgets takes the wrong centre for that; the bridge makes up for it,
    wxWidgets was not changed. A gradient without length or radius is the last
    colour, as in SVG.
  - Tests: `gradient_brush_test.dart` of the app. The same drawing in Web, Flutter,
    Native (Windows) and as PDF compared: the same except for the edges, which are
    half a pixel apart in Native.
  - The bridge has to be built again on macOS and Linux, as for M16.1. Not looked at
    there, nor in Safari.
  - Found, open: the *pen* with a radial gradient has its two colours exchanged in
    Native (generated code, see `NATIVE_CHANGES.md` of wxDart).
- Not required for 1.0 so far: clipping with a path (now only rectangles). Draw
  does without dashes of any length and a transformation of gradients in wxDart
  (M17.2): it cuts the path into dashes, and transforms the context for the brush.

## M17 — WxOffice Draw ☑
An editor for SVG drawings, as Paint is for PNG; before Present (2026-12-31, by
the user). One program: Write gets no drawing editor of its own, it opens Draw
as it opens Paint for a picture (M9.7).
- ☑ M17.1 `packages/wo_drawing` (pure Dart, no UI): model, reading and writing
  SVG, edits with undo, hit testing. Elements of foreign files that it does not
  know are kept (2026-12-31).
  - `WoDrawing` is the tree of the SVG file; an edit changes only the attributes it
    has to. Undo keeps the former state of the changed elements, which stay the
    same objects, so that a selection survives it.
  - `WoDrawing.items`: what is painted, from the back to the front, with matrix,
    computed style and clip paths; `use`, `symbol`, nested `svg` and `switch`
    resolved. The view (M17.2) and the PDF (M17.3) draw from it.
  - Moving and resizing changes the numbers of the shapes where possible, so
    that lines keep their width; turning, and resizing of texts and pictures, go into
    `transform`.
  - Colours and other properties are set where they count: in `style` if the element
    has them there or a style sheet sets them, otherwise as attributes.
  - Tests in the VM and in Chrome. `tool/check_files.dart` with 129 files (those of
    flutter_svg, wxWidgets and our icons): each came back unchanged, was moved,
    resized, turned, coloured, and undone. Outline, matrix, fill, stroke of their
    1001 shapes, and 45840 points inside or outside, are the same as in Chrome.
  - Limits: style sheets only with selectors for elements, classes and ids;
    masks, filters, patterns and markers are kept but not in `items`; clip paths
    do not contain texts; texts are measured roughly until the view sets
    `WoDrawing.measureText`; `textPath` is kept but not shown. An element that
    a `use` shows takes its copies along when it is moved.
- ☑ M17.2 `packages/wo_draw`: window, ribbon and view as in `wo_paint`; select,
  move, resize, turn; lines, rectangles, ellipses, paths, text; fill and stroke
  (2026-12-31). wxDart was not changed.
  - `WxDrawingPainter` draws `WoDrawing.items`, the same in all ports: dashes of any
    length (`WoDrawingPath.dashed`), `gradientTransform`, `spreadMethod` and lines
    that are resized unevenly are made from what wxDart has. Texts have the bundled
    fonts and are measured as they are drawn.
  - `WxDrawView`: click, Shift+click and a frame select; handles resize (Shift keeps the
    proportions) and turn (Shift: steps); the ends of a line can be moved. A path is
    clicked (a drag makes a curve), the pencil smooths what is drawn. A text is
    written in a dialog; a double click changes it.
  - Fill, line colour, width, dashes, opacity and font apply to the selection and to what is
    drawn next; the ribbon shows those of the selection. The fill of a selected shape is only
    shown, not taken over, and texts have a colour of their own.
  - The clipboard holds SVG text with the definitions it needs (`woCopyElements`), so
    it also works with other programs and between windows.
  - The program is on the start page and opens `.svg` files; in wxDart Web it is loaded
    when it is needed (`?app=draw`).
  - Tests: `draw_test.dart` of the app draws with the mouse. A file with gradients, dashes,
    clip paths, texts and pictures was compared in Web and Native (Windows) with Chrome.
  - Limits: clip paths only as the rectangle around them; a line with a gradient has one
    colour; the outline of texts is not drawn; the opacity of a group applies to each of its
    elements; that of pictures is not shown. Sharp corners of lines are cut off in Native on
    Windows (Direct2D gets no miter limit from wxWidgets). No zoom with Ctrl and the wheel, as in
    Write. Not looked at on macOS, Linux and in Safari.
  - `WxDrawFrame` repeats a part of `WxPaintFrame`; a common base in `wo_shell` would
    be better.
- ☑ M17.3 Order, groups, align and distribute, gradients; PDF; commands for agents
  (2026-12-31). wxDart was not changed.
  - Tab Arrange: to the front or back, one step forward or backward; group (Ctrl+G) and
    ungroup (Ctrl+Shift+G); align and distribute (`arrange.dart` of `wo_drawing`).
  - Fill > Gradient: linear or radial, with a direction and any number of colours
    with place and opacity (`WxGradientDialog`). `WoSetGradient` writes them into
    `defs`, one for each shape, and takes away its own that are not used any more.
  - `woExportDrawingPdf`: one page of the size of the drawing; shapes stay shapes,
    texts can be searched, the bundled fonts are embedded.
  - Agents: `lib/drawing.dart` of `wo_automation` (`drawing.info`, `picture`, `read`, `insert`,
    `set`, `set_text`, `gradient`, `transform`, `arrange`, `delete`, `resize`, `undo`, `redo`),
    the tool `drawing_create`, and `drawing.save_to` / `export_to` with access to files.
    The picture of a drawing window is inserted into a document as SVG.
  - Tests: `arrange_test.dart` (VM and Chrome), `drawing_test.dart`, and
    `draw_arrange_test.dart` of the app. Dialog, picture for agents and PDF were looked at in
    Web and Native (Windows), the PDF not in Web (only that it is written).
  - Limits: gradients only for the fill; JPEG pictures go into the PDF as pixels; texts
    in the PDF are stretched a little to their width on the screen. `WxPDFGraphicsContext` writes
    the numbers of a transformation with four decimals, too few for small scales: the
    painter avoids them, wxDart should write more. Not tried with an agent outside
    of the tests, and not looked at on macOS, Linux and in Safari.
- ☑ M17.4 From Write: Insert > Drawing, and a double click on a drawing; saving
  writes SVG and PNG into the document, as one step that can be undone (2026-12-31)
  - Insert > Illustrations > Drawing (`insert.drawing`) opens Draw with an empty drawing of
    480 × 320. It gets into the document with the first Save, where the caret is then; text
    that is selected stays. Closed without saving, the document is as it was.
  - A double click, or Edit picture, opens a picture that has an SVG in Draw, all others in
    Paint as before. The window is as that of Paint (M9.7): Save, Save and close, Save as
    writes a copy, New and Open are missing; closing the document closes it first.
  - `woEditDrawing` of wo_shell, beside `woEditImage`; `WoEmbeddedImage.replace` can take time
    now, as the PNG has to be drawn. Draw makes it, so that texts look as they did there (a
    drawing with text is shown by its PNG): drawn once on white and once on black, from which
    `WoImage.fromTwoGrounds` gets the transparency in all ports. Four times the size, at most
    2000 pixels.
  - `WoReplacePicture` writes the SVG of the new image; the picture grows with the size of the
    drawing, not with the pixels of the PNG. A picture with an SVG alone gets its PNG.
  - Tests: `svg_image_test.dart` of wo_docx, `image_test.dart` of wo_image,
    `edit_drawing_test.dart` of the app. Checked in Native on Windows (by a program) and in Web
    (Chromium, with the mouse).
  - Limits: a turned or mirrored drawing is edited as it was drawn; a cropped one is shown
    whole. Not tried: macOS, Linux, Safari, a phone.
  - Word 16 (Windows, by a program) opens a new and a changed drawing without complaint, in the
    right size, and shows the SVG, not the PNG; what it saves still has the same SVG.

What Draw writes is what LunaSVG (wxDart Native), flutter_svg and the browsers
have in common. Looked up on 2026-12-31 in the sources of LunaSVG 3.5.0 and
vector_graphics_compiler 1.3.10; pictures were compared for a part of the first
row (see M15.1):

| | |
| - | - |
| Used | paths and basic shapes, groups, `use`, `symbol`, transformations, fill and stroke with dashes, opacity, linear and radial gradients, `clipPath`, embedded images, simple text (`text`, `tspan`) |
| With care | masks, patterns; filters (Flutter: only blur, offset and merge) |
| Not written | `<style>` (attributes instead), `marker` (arrow heads as paths), `textPath`, `foreignObject`, blend modes, animation |

Text is the weakest point: each renderer finds fonts in its own way.

## M18 — Shapes and text boxes of Word ◐
DrawingML (`wps`, `wpg`) and VML; until M18.1 placeholders.
- ☑ M18.1 Show them, on the screen and in the PDF, drawn with `wo_drawing` (2027-01-01).
  wxDart was not changed.
  - `WoObject.shape` of wo_docx (`shape.dart`): a `WoShape` whose `parts` are outlines (as SVG, in
    twips), pictures and texts, each in a box that may be turned and mirrored; groups are
    resolved. Only read: the file stays as it is. `shape_geometry.dart`: about 160 of the 187
    presets of DrawingML and outlines of their own (`custGeom`) with their formulas.
  - Fills (also gradients and the styles of the theme), transparency, dashes, arrow heads.
  - wo_layout: `WoLayoutBox.shapeTexts`, laid out when it is first asked for, with tables,
    floating objects and page numbers in the text. Text that does not fit is not shown, as in Word.
  - `WxPathPainter`, the part of `WxDrawingPainter` that needs no window, is in wo_shell now.
  - Measured in Word (its PDF beside ours, all presets and two documents): gradients are mixed in
    linear RGB; text in a shape mirrored top to bottom is turned by 180°; a shape on its side in a
    stretched group is stretched as it is seen; text in turned VML shapes stays level.
  - Tests: `shape_test.dart`, `shape_layout_test.dart` (VM and Chrome), `pdf_export_test.dart`, and
    `test/corpus/word/shapes.docx`, made by Word. Looked at: the PDF, and Web (Chromium).
  - Limits: ribbons, scrolls, curved and circular arrows, gears, action buttons, tabs, funnel,
    swoosh and ≠ are rectangles. Not shown: shadows and other effects, WordArt, pictures cut to the
    outline of a shape, patterns (one colour), sizes relative to the page; gradients along a rectangle
    are round. VML with an outline of its own, charts and SmartArt stay placeholders.
  - Not looked at: Native, Flutter on the screen, macOS, Linux, Safari, a phone.
  - Golden files and the tests of the corpus work on Windows now (paths with a backslash).
  - Seen on the way, not from here: `paint_wand_test.dart` fails now and then under load (wxDart
    Flutter: a bitmap tells a closed window that it is decoded). `agent_link_test.dart` failed where
    `wxoffice-mcp` is not built: a `Socket` is a `Stream<Uint8List>`, which `utf8.decoder` does not
    take without `cast`; repaired (2027-01-01), it passes with and without the program.
- ☑ M18.2 Edit the text in text boxes: it is text of the document (2027-01-01). wxDart was not changed.
  - A click into the text of a shape edits it, also in headers, footers and groups, and turned; a
    click beside it or Esc goes back to the text around it. Typing, formats, lists, tables, tracked
    changes and undo work as elsewhere; Select all takes the text of the box. What does not fit is shown
    while it is edited.
  - wo_docx (`text_box.dart`): `textBoxOf`, `shapeOf`, `withTextBoxes`. The second copy that Word keeps
    for older programs (`mc:Fallback`) is made the same with every edit. Lists count in each text box for
    itself (not measured in Word). `trackedChanges` has the changes in text boxes, too.
  - Shapes that are as high as their text (`a:spAutoFit`) grow and shrink with it, in the same undo step
    (`WoHistory.followUp`, `WoFitTextBox`): Word keeps the height of the file until the text is edited there.
    Measured in Word: the width of the line counts; rectangles agree within 0.1 pt, but for one box
    with a line of text less in Word.
  - wo_layout: `WoTextMap.textBox`, `WoPlacedTextBox`; a paragraph is laid out again when only the text in its
    shape has changed (`WoParagraph.contentVersion`).
  - Find and replace looks into the text boxes; programs read them as `part: textBoxes`, and
    `doc.replace_all` changes them.
  - Tests: `text_box_test.dart` in wo_docx, wo_layout (VM and Chrome), wo_automation and the app.
    Looked at in Web (Chromium). Word opens an edited document without repair.
  - Limits: no notes, comments, breaks and tables of contents in text boxes. Text boxes in text boxes are only
    shown. Shapes in groups, on their side or in VML keep their height; ellipses and callouts get another one
    than in Word, which goes there in steps from the height before. Text does not run on from box to
    box (`linkedTxbx`). Inserting, moving and resizing shapes is not part of it.
  - Not looked at: Native, Flutter on the screen, macOS, Linux, Safari, a phone.
  - Under load `file_locked_test.dart`, `recovery_test.dart` (30 s are not enough then) and
    `agent_frame_test.dart` failed now and then; alone they pass.
- ☑ M18.3 Captions (decided by the user on 2026-12-31): References > Caption, also in the menu of a picture
  (2027-01-01). wxDart was not changed.
  - wo_docx (`caption.dart`): `WoHistory.insertCaption` writes "Figure 1: text" with the field `SEQ`, in the style
    Caption; any label can be typed, each is counted for itself. A caption between others renumbers those after
    it. After deleting or moving one, References > Update numbers puts the numbers right (`WoDocument.captions`,
    with `\r`, `\c`, `\s` and number formats), as F9 in Word.
  - A picture in the line gets a paragraph below it, with its alignment and on the same page; a table one above
    it. Without either the paragraph of the caret gets one.
  - A floating picture gets a text box below it, as wide as the picture and as high as the text. As in Word
    the two are not grouped, so the box does not move with the picture. This was open; why: the model cannot
    group yet, and text and pictures in groups can be edited less. Grouping them belongs to Arrange > Group.
  - Programs: `doc.insert_caption`; the command `references.caption` without a label is the dialog, for users only.
  - Tests: `caption_test.dart` in wo_docx (VM and Chrome) and the app, `picture_test.dart` of wo_automation.
    Looked at in Web (Chromium) and Native (Windows; the dialog only in Web). Word opens the file without repair and
    finds the same numbers.
  - Limits: cross-references and a table of figures are not made; no captions in headers, footers and notes, nor for
    floating objects in text boxes. The box is placed when it is made: where the page has no room for it, it is not moved.
  - Seen on the way, not from here: in debug builds wxDart Flutter reports "used after being disposed" when a
    dialog with text fields is closed (also Link): it is still drawn while it fades out.
  - `draw_test.dart` (drawing with the mouse) failed once under load, too; alone it passes.
- They are not turned into SVG: in Word they would no longer be shapes.

- Before Present (decided by the user on 2027-01-01): selecting text with fingers, then text in Paint, for which
  the outlines of the glyphs are needed, as for WordArt.
- ☑ M18.4 Selecting text in touch mode (2027-01-01): a long press selects the word, the menu comes when the finger is
  lifted. Selected text has a handle at each end (`WxDocumentView.selectionHandles`), which is dragged, also past the
  other one; at least one character stays selected, and near the edges the view scrolls (both ways, for a page that
  is zoomed). Selected text is blue then also without the focus, which would open the keyboard.
  - A handle is drawn by the view; over it lies a child window (`WxSelectionHandle`) with pan gestures, so that the
    browser does not scroll there. Everywhere else a finger scrolls as before.
  - wxDart (for a PR, not committed by Claude; `web/wx_bridge/wxc.js`, comment in `web/windows/window.dart`): with
    `wxTOUCH_PRESS_GESTURES` the right up of a long press comes when the finger is lifted, no longer at once.
  - Limits: only in wxDart Web. wxDart Flutter has no long press, and there a finger that drags scrolls, too. Tested
    with touch events made by a script in a phone-sized browser window, not with a finger on a phone yet.
  - Tests: `touch_selection_test.dart` (the mouse drags the handles in the Flutter port). `recovery_test.dart` failed
    once under load; alone it passes.
- ☑ Font combo box empty after a font was chosen for selected text (2027-01-02, seen by the user in Native on
  Windows). A change of the document updates the ribbon twice: first from the history, with the font before, then with
  the new one. The combo box took both, while Windows was still closing its list, and was empty afterwards. With only
  a caret there is one update, so it did not show there. Now a combo box of the ribbon (`_buildCombo`) is left alone
  while its command runs and is compared with the state at the next idle event.
  - Tests: `ribbon_combo_test.dart`; Native on Windows with mouse and arrow keys. Not tried on macOS and in Web.
  - Open (wxDart Flutter): text fields of a window that was closed are still built once (`A FocusNode was used after
    being disposed`, in debug builds only); tests close their window as the last step because of it.
- ☐ M18.5 Outlines of glyphs and of lines of text as paths in `wo_fonts` (TrueType, the bundled fonts)
- ☐ M18.6 Paint: a text tool (font, size, colour, smooth edges)
- ☐ M18.7 Draw: text into paths

## M19 — WxOffice Present ☐
Presentations (.pptx), after Draw (2026-12-31, by the user): slides need the same
shapes, handles and alignment as Draw. To be split into steps when it begins.

## M20 — WordArt ☐
After Present (2027-01-01, by the user). First shown as Word has it, with fill and outline, then the bent
forms (`prstTxWarp`); inserting it comes last. Needs the outlines of M18.5.

## Later
- RTF on the clipboard (was M9.4; `WxCustomDataObject`: `public.rtf`, `Rich
  Text Format`, `text/rtf`). HTML and the format of wxoffice cover Word,
  LibreOffice, Google Docs, browsers and mail, and browsers hardly pass RTF on.
  Reason to do it: formatted text from the programs of macOS (TextEdit, Notes,
  Pages) may arrive as plain text; to be tried on a Mac first. Then only
  reading: bold, italic, font, colour, paragraphs, lists.
- wxDart (noted 2026-12-22, by the user): on a tablet (a large touch
  device) all touch rules apply, but dialogs should be classic centred
  dialogs, not bottom sheets (they look tiny at the bottom edge).
- Multi-window support in wxDart Flutter once Flutter itself supports
  several windows on the desktop: one window per frame, with title, size
  and position (until then: pages in one window)
- Translations (gettext-like, in wxoffice; see Decisions)
- An agent in the browser beside wxoffice (goal of the user, 2026-12-24: at
  the left wxoffice, at the right an agent). Postponed by the user on
  2026-12-24 as not yet established; Native has the MCP server instead (M13.6).
  Ways, all on the command layer (M13.4) and the levels (M13.5):
  1. The chat pane (M13.7) with a `WoAgent` that calls a model itself, with
     the commands as its tools. Needs an API key of the user (kept in the browser) or a model on
     the user's computer.
  2. The helper program of M13.6 as a bridge: the page connects to it (WebSocket
     on localhost). A page cannot read the connection file: the user confirms a
     code.
  3. WebMCP (`document.modelContext`): the page offers its tools to the agent
     of the browser. As of 2026-12 an origin trial in Chrome (since 149) with a
     changing interface. According to what was found on the web on 2026-12-28,
     Claude in Chrome does not find such tools, and Gemini in Chrome and
     ChatGPT are not named as using them. Claude Code is said to reach them
     through Chrome DevTools MCP (`--categoryExperimentalWebmcp`, Chrome with
     `--enable-features=WebMCP`), also on localhost: not tried.
  4. A relay on a public server: the page keeps a WebSocket open to it, and
     Claude or ChatGPT call it as a remote MCP server. The only way for their
     web pages. Needs a sign-in or pairing, limits against misuse, and the
     text of the documents passes through that server.
  State (2026-12-28, by the user): nothing of this is built now. The relay is
  more of a service to run than wanted. For 1, the user of wxoffice needs an
  account with credit at the provider and keeps the key in the browser, a
  hurdle for most. First step when it is taken up again: a small trial of 3,
  only with the tools that read, tested with Claude Code.
- Agents on Android and iOS (looked up on the web on 2026-12-28, nothing tried
  or built). The Claude app calls only remote MCP servers, from the cloud; no
  way was found for it or ChatGPT to reach another app on the device, and a
  helper program like `wxoffice-mcp` cannot be started by another app there.
  1. Through the assistant of the system: AppFunctions on Android 16 and later
     (Gemini, in October 2026 still a private preview; other agents need a
     permission that is hardly given), App Intents on iOS (Siri, developer beta
     in iOS 27.3; according to blogs, not checked with Apple). Needs code in
     Kotlin and Swift that calls the commands; suits short tasks.
  2. The chat pane with the key of the user, as in the browser.
  3. The relay as in the browser. The system may suspend wxoffice as soon as
     the user changes to the app of the agent, which cuts the connection.
  4. Without a connection: share the .docx with the agent, open the result.
  To be taken up when Google and Apple open 1 to all apps; first trial: make a
  new document with a given text.
- Agents: tried with Claude Code as the client (☑ Claude Desktop, 2026-12-28); two wxoffice that run
  at the same time (Windows, Linux: the one started last has the connection
  file); the helper program built and tried on Windows and Linux; registered in
  the agent registry of Windows (needs an MSIX package)
- Cloud storage: Google Drive, OneDrive (REST/OAuth); iCloud via the file system only
- Complex scripts (Arabic, Indic) with text shaping
- WASM as the web target
- Opening long documents (see M3.3: `WoDocument.read` blocks 1.6 s for
  1000 pages, 4.5 s in Web): measure whether compiling to WebAssembly
  helps enough or whether reading must become faster algorithmically
  (or run in steps like the layout)
- Test the viewer (M3) on Windows and Linux in wxDart Flutter and Native
  (only macOS so far): fonts, ascent and leading, kerning, decorations
- Modified state in the window (noted 2026-12-20): `WxTopLevelWindow
  .osxSetModified(bool)` / `osxIsModified()` in wxDart as in wxWidgets
  (`OSXSetModified`), all three ports: Native through the bridge (the
  file is generated: `NATIVE_CHANGES.md`), Flutter macOS through the
  window's `documentEdited` (until then a documented no-op that keeps the
  flag), Web keeps the flag only. wxoffice sets it from
  `WoDocumentSession.isModified`; on Windows and Linux perhaps a "*" in
  the title.
- Shortcuts with two modifier keys (noted 2026-12-20), e.g. Cmd+Shift+Z
  as Redo on macOS beside Cmd+Y: `WoShortcut` can describe them already
  (primary, shift, alt); a command needs more than one shortcut (the
  registry maps one per command), and the dispatch in `_onCharHook`,
  the labels in tooltips and menus and the keys in all three ports are
  to be checked with two modifiers (Cmd+Shift, Cmd+Option, Ctrl+Shift).
- `WxCaret` in wxDart, in all three ports with the API of wxCaret (not important,
  last in the order: decided by the user 2026-12-27). At the moment the view
  draws the caret itself and repaints all of its visible part whenever it
  blinks. In wxDart Flutter the caret gets a layer of its own
  (`RepaintBoundary`), so that only the caret is painted again; Native: wxCaret
  of wxWidgets; Web: to be decided, e.g. an element of its own above the canvas.

## Decisions
- Version 1.0 (2026-12-31, by the user): Write, Paint, Draw and Present, no Calc
  and no Base; Draw before Present (before: Present first); CRDT after 1.0;
  curves and gradient fills are required for wxDart 1.0 and WxOffice 1.0. See
  "Version 1.0" at the top.
- No floating or draggable toolbars and palettes: all functions are in the ribbon.
  Normal dialogs (paragraph, font, page setup, …) are fine; on mobile they get
  a compact or a separate layout.
- Translations are implemented in wxoffice, not in wxDart, and later (after M0).
  M0 only routes all user-visible strings through one function, so that the
  real translation can be added without touching the UI code again.
- The wxDart port of the app is chosen with the packages in `wx_dart/ports/`
  and a `pubspec_overrides.yaml` instead of copying `lib/wx_dart_*.dart`
  to `lib/wx_dart.dart` (see `wx_dart/ports/README.md`).
- A clone without a wx_dart checkout uses the packages from pub.dev through
  `wx_dart_port/native` and `wx_dart_port/web` (2026-12-21): packages named
  `wx_dart` that export `wx_dart_native` / `wx_dart_web`, so that the import
  stays the same. Checked on macOS with 0.9.39 from pub.dev (published
  2026-12-21); not tested on Linux and Windows.
- `app/lib/assets/hyphen` is a copy of `packages/wo_hyphen/data`, not a
  symbolic link any more (2026-12-21, by the user: links cause trouble on
  Windows); a test in wo_hyphen fails if the two differ.
- wxoffice was copied to its own folder `wx_office` next to `wx_dart`
  (2026-12-21); the copy in `wx_dart/wxoffice` is not changed any more and
  will be deleted. `app/pubspec.yaml` points to `wx_dart_port/web`;
  `dart tool/port.dart web|flutter|native` switches to the sources in
  `../wx_dart/ports` if they are there, otherwise to pub.dev. The lock files
  and the plugin files written by `flutter pub get` are not committed, they
  differ from port to port. The Windows manifest asks for version 6 of the
  common controls, which wxDart Native needs. Older entries of this file
  give paths relative to the old place: `../samples`, `../NATIVE_CHANGES.md`
  and `lib/` are in `../wx_dart`.
- Git: changes to wxDart itself (the repository `../wx_dart`) are committed only by
  the user; Claude never commits, stages or pushes them. All changes in
  `wx_office` are committed by Claude (decided 2026-12-21).
- M0 builds only the File, Home, Insert, Layout and View tabs of [RIBBON.md](RIBBON.md).
  References, Collaboration, Draw and Protection are added with the milestones
  that need them (e.g. Collaboration with M8).
- Aptos (2026-12-19): fonts without a metric compatible free font (Aptos,
  the default of current Word) are laid out and drawn with the bundled
  fallback (Liberation Sans for Aptos), the same in all ports, even where
  line and page breaks then differ from Word. No Aptos metrics in the
  package, no per word stretching. Using an installed Aptos where there
  is one is left to M11 (local fonts). Changed on 2026-12-24 by the user:
  the height of the lines (two numbers measured in PDFs of Word) is that of
  Aptos; the widths, and so the line breaks, stay those of the fallback.
- Names (2026-12-30, by the user): the software is WxOffice, the project is
  Dartagnan. Everything the user sees says WxOffice (titles, dialogs, properties
  of the program); files, folders of settings, ids and the entry of the MCP
  server in the settings of agents stay `wxoffice`, so that nothing is lost.
  The welcome text says that agents work in the desktop versions; the web and
  phone versions refer to these (section "Desktop versions" of README.md; to
  become the page of the releases when there are installers to download).
- Changes that are not saved (2026-12-30, by the user): an asterisk before the
  name in the title, in both programs (`woShowDocumentTitle` of wo_shell); in
  wxDart Native on macOS the dot in the close button instead. On phones no title
  is shown, so there is no sign there yet.
- Line and page breaks of paragraphs (2026-12-30, by the user): keep with next
  paragraph, keep lines together, page break before and widow control are in a
  menu of the group Paragraph (`para.flow`), which turns one of them on or off
  for all paragraphs of the selection; programs set them with
  `doc.format_paragraphs`. The layout knew them already.
- Formatting marks (2026-12-30, by the user): the button ¶ and Ctrl+Shift+8 show
  spaces, fixed spaces, tabs, line breaks, the ends of paragraphs and cells, and
  page, column and section breaks, as Word does. Where they stand is computed in
  wo_layout (`woFormattingMarks`), the view draws them; the layout stays the same
  and the PDF is without them. Missing: hidden text (Word shows it with them),
  the marks at the ends of table rows, optional hyphens, the anchors of floating
  pictures and the squares beside paragraphs that are kept together. The setting
  is not remembered, like the others of the tab View.
  Ctrl+Shift+8 did nothing in wxDart Web and, where the system names the key by
  what it types, in wxDart Flutter: both now give the digit as key code, as
  wxWidgets does (for a wxDart PR, not committed by Claude).
- Packaging (2026-12-23): scripts in `packaging/` (Inno Setup, pkgbuild,
  dpkg-deb, rpmbuild), all with wxDart Native. The macOS package was
  built for real, and the Windows installer built, installed, updated and
  uninstalled (2026-12-30, Inno Setup 7); Linux is still to be tried.
  For a checkout of wx_dart without `ports/`, `port.dart native` makes a
  package with the dependencies of wxDart Native alone, so that no plugins of
  wxDart Flutter (flutter_angle, with debug libraries) get into the installer.
  Open: signing, opening a file given on the command line and then the file
  type `.docx`, `MAINTAINER` of the .deb.
- Chinese, Japanese and Korean are postponed and belong to the local fonts
  (2026-12-24, by the user): see M11.

## Open questions
- After version 1.0: which CRDT package, [yjs_dart](https://pub.dev/packages/yjs_dart)?
- Rust for heavy computation: only where Dart is measurably too slow
