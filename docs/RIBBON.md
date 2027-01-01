# Ribbon and main window

The structure of the main window and the ribbon of the word processor,
taken from screenshots of Euro Office (as Nextcloud Office, German UI,
December 2026). Labels are given in English with the German original in
brackets; the English wording follows Microsoft Word where possible.

`▾` marks a button with a dropdown menu. *(?)* marks an icon whose meaning
could not be read from the screenshots. *(disabled)* means the control was
greyed out in the empty document of the screenshots.

## Window

```
┌───────────────────────────────────────────────────────────────────────┐
│ Document 1 – wxoffice                                                 │  title bar (system)
│ File Home Insert Draw Layout References Collaboration Protection View │  tabs  … [Editing ▾] [Search]
│ ┌───────────────────────────────────────────────────────────────────┐ │
│ │ Clipboard │ groups of the current tab                             │ │  ribbon panel
│ └───────────────────────────────────────────────────────────────────┘ │
│ [L] ────────────────────── horizontal ruler ───────────────────────── │
│ ┌──┐ ┌─┐                                                       ┌──┐   │
│ │  │ │ │                                                       │  │   │
│ │  │ │ │  vertical ruler, pages                                │  │   │
│ └──┘ └─┘                                                       └──┘   │
│ left bar                                                   right bar  │
└───────────────────────────────────────────────────────────────────────┘
```

- **Title bar:** only the system title bar with the window title ("Document
  1 – wxoffice"). Euro Office has a quick access bar there (Save, Print,
  Undo, Redo); wxoffice puts no functions into the title bar and no extra
  bar between title bar and ribbon: Save and Print are in the backstage
  (File), Undo and Redo in the Clipboard group.
- **Right of the tabs:** mode dropdown "Editing ▾" (Bearbeitung) and Search.
- **Rulers:** horizontal and vertical; at their corner a button that chooses
  the kind of tab stop (`L`).
- **Left bar** (vertical icon column): Search, Comments, Navigation
  (headings), Feedback *(?)*.
- **Right bar** (vertical icon column): settings panels for Paragraph,
  Table, Image, Shape, Chart. They open as a docked pane beside the pages,
  not as a floating palette.

## Groups on every tab

**Clipboard** is the first group of every tab except View: Undo, Copy, Cut
(top row), Redo, Paste, Format painter (bottom row), small icons without
labels. (Euro Office has no Undo/Redo here, it has them in the quick access
bar.)

## File (Datei)

Not a ribbon panel but a full page view ("backstage") with a list on the left:

- Back (Zurück)
- New document (Neues Dokument erstellen), From template (Von Vorlage erstellen)
- Open (Öffnen), Open recent (Zuletzt benutztes Dokument öffnen)
- Save (Speichern), Save as (Speichern als)
- Export (not in Euro Office's list): a page with "Browse" and "Export to
  other places", writes a PDF
- … (further entries below, cut off in the screenshot)

The right side shows the selected page, by default "Document information"
(Informationen zum Dokument): General, Statistics (pages, paragraphs, words,
characters).

## Home (Startseite)

| Group     | Controls |
|-----------|----------|
| Font      | Font name combo box, font size combo box, Grow font, Shrink font, Change case ▾; Bold, Italic, Underline, Strikethrough, Superscript, Subscript, Highlight colour ▾, Font colour ▾, Clear formatting |
| Paragraph | Bullets ▾, Numbering ▾, Multilevel list ▾, Decrease indent, Increase indent, Line spacing ▾, Line and page breaks ▾ (Keep with next paragraph, Keep lines together, Page break before, Widow control), Text direction ▾ *(?)*; Align left, Center, Align right, Justify, Show formatting marks ¶ ▾, Shading ▾, Borders ▾ |
| Styles    | Style gallery (Normal, No spacing, Heading 1, Heading 2, …) with a button that shows all of them in a popup |
| Editing   | Replace *(?)*, Select *(?)* (two small icons) |

## Insert (Einfügen)

| Group           | Controls |
|-----------------|----------|
| Pages           | Blank page, Breaks ▾ |
| Tables          | Table ▾ (sizes, Insert table …) |
| Illustrations   | Picture ▾, Drawing (opens WxOffice Draw), Edit picture, Shape ▾, SmartArt ▾, Chart ▾ |
| Comments, links | Comment *(disabled)*, Smart Picker (Nextcloud specific, left out), Link |
| Header & footer | Header & footer ▾, Page number ▾ |
| Text            | Text box ▾, Text Art ▾, Drop cap ▾ *(disabled)*, Date & time, Text from file ▾, Field |
| Symbols         | Equation ▾, Symbol ▾ |
| (last group)    | one icon ▾ *(?)*, probably content controls |

## Draw (Zeichnen)

| Group | Controls |
|-------|----------|
| Tools | Select, Pen (green) ▾, Pen (red) ▾, Highlighter (yellow) ▾, Eraser |

## Layout

| Group         | Controls |
|---------------|----------|
| Page setup    | Margins ▾, Orientation ▾, Size ▾, Columns ▾, Breaks ▾, Line numbers ▾, Hyphenation ▾ |
| Paragraph     | Left indent, Right indent (spin controls in cm); Spacing before, Spacing after (spin controls in cm) |
| Arrange       | six icons ▾ for objects, *(disabled)* without one: wrap text (and what the picture is attached to), bring forward, send backward, align, group, … *(?)* |
| Background    | two icons ▾ *(?)*, probably watermark and page colour |
| (last group)  | one icon ▾ *(?)* |

## References (Verweise)

| Group             | Controls |
|-------------------|----------|
| Table of contents | Table of contents ▾, Add text ▾, Update ▾ |
| Footnotes         | Footnote ▾ |
| Links             | Link, Bookmark |
| Captions          | Caption, Update numbers; not yet: Cross-reference, Table of figures |

## Collaboration (Zusammenarbeit)

| Group    | Controls |
|----------|----------|
| Comments | Add comment *(disabled)*, Remove ▾, Resolve ▾ |
| Tracking | Track changes ▾, Display mode ▾, Previous change, Next change, Accept ▾, Reject ▾ |
| Compare  | Compare ▾, Combine ▾ |

## Protection (Schutz)

| Group      | Controls |
|------------|----------|
| Protection | Encrypt, Signature ▾, Protect document |

## View (Ansicht)

| Group      | Controls |
|------------|----------|
| Navigation | Navigation pane *(?)* |
| Zoom       | Zoom combo box (100 %), Zoom in; Fit page, Fit width; Zoom 100 %, Multiple pages |
| Appearance | Interface theme ▾ (sun icon), Dark document *(?)* |
| Show       | Check boxes: Always show toolbar, Status bar, Left panel, Right panel, Rulers, Margin marks |
| Macros     | Macros *(?)*, Record macro, Pause recording *(disabled)* |

## Table

Not in the screenshots; shown at the end of the tabs while the caret is in a
table.

| Group          | Controls |
|----------------|----------|
| Clipboard      | as on every tab |
| Table styles   | Gallery of 35 table styles of Word, drawn in the colours of the document, with a button that shows all of them |
| Table style options | Header row, Total row, Banded rows, First column, Last column, Banded columns, Repeat header row |
| Rows & columns | Insert row above, Insert row below, Insert column left, Insert column right, Delete ▾ (rows, columns, table) |
| Cells          | Select ▾ (cell, row, column, table), Merge cells, Split cell …, Distribute columns |
| Alignment      | Align top, Align middle, Align bottom |
| Design         | Cell colour ▾, Cell borders ▾ |

## Notes for the implementation

- Large buttons have an icon above a one or two line label; small buttons
  are icons only (Clipboard, Font, Paragraph) or icon and label in one row
  (Zoom, References).
- Controls needed in the ribbon beyond buttons: combo boxes (font, size,
  zoom), spin controls with units (indents, spacing), check boxes (View),
  split buttons with dropdown menus, colour buttons with a colour bar under
  the icon, and the style gallery. wxDart's ribbon currently does not use
  `WxRibbonGallery` (commit 756f9a1), which the style gallery needs.
- Draw, Protection, macros, SmartArt, Smart Picker, equations and the
  signature are beyond the milestones planned so far.
