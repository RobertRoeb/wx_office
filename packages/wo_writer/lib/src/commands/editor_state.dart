// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// State of the window that the commands change and the ribbon shows.

import 'package:wo_docx/wo_docx.dart';

/// Paragraph alignment.
enum WoAlignment {
  /// Aligned left.
  left,

  /// Centered.
  center,

  /// Aligned right.
  right,

  /// Justified.
  justify,
}

/// How the zoom follows the size of the document view.
enum WoZoomFit {
  /// A fixed zoom.
  none,

  /// The widest page fills the width of the view.
  width,

  /// The current page fits into the view as a whole.
  page,
}

/// The state shown by the ribbon and the status bar of one window.
///
/// The formatting fields show the formatting of the selection (the
/// character formatting also that of the text typed next); the window sets
/// them when the selection or the document changes.
class WoEditorState {
  // ---- Character formatting of the selection ----

  /// Bold at the caret.
  bool bold = false;

  /// Italic at the caret.
  bool italic = false;

  /// Underlined at the caret.
  bool underline = false;

  /// Struck through at the caret.
  bool strikethrough = false;

  /// Superscript at the caret.
  bool superscript = false;

  /// Subscript at the caret.
  bool subscript = false;

  /// Font family at the caret; empty where the selection has several.
  String fontName = 'Carlito';

  /// Font size in points at the caret; 0 where the selection has several.
  double fontSize = 11;

  /// Last colour chosen for the font colour button (CSS syntax).
  String fontColour = '#c00000';

  /// Last colour chosen for the highlight button.
  String highlightColour = '#ffff00';

  // ---- Paragraph formatting of the selection ----

  /// Alignment of the paragraphs of the selection; null where they differ.
  WoAlignment? alignment = WoAlignment.left;

  /// All paragraphs of the selection are in a bulleted list.
  bool bullets = false;

  /// All paragraphs of the selection are in a numbered list.
  bool numbering = false;

  /// Line spacing in lines; 0 where it is not given in lines (exact, at
  /// least) or the paragraphs differ.
  double lineSpacing = 1.15;

  /// Left indent in twips (of the first paragraph where they differ).
  int indentLeft = 0;

  /// Right indent in twips (likewise).
  int indentRight = 0;

  /// Spacing before the paragraph in twips (likewise).
  int spaceBefore = 0;

  /// Spacing after the paragraph in twips (likewise).
  int spaceAfter = 160;

  /// The settings of [woParagraphFlows] that all paragraphs of the selection
  /// have.
  Set<String> paragraphFlow = const <String>{};

  /// Last colour chosen for paragraph shading.
  String shadingColour = '#d9d9d9';

  // ---- Pictures ----

  /// How the text goes around the picture that is selected alone, one of
  /// [woPictureWraps]; empty if there is none.
  String pictureWrap = '';

  /// What that picture is attached to, if it floats: `text` (it moves with it)
  /// or `page`; else empty.
  String pictureAttached = '';

  /// How that picture is aligned with the margins: `left`, `center` or `right`
  /// and `top`, `middle` or `bottom`; empty where it is not.
  (String, String) pictureAlign = ('', '');

  // ---- Links ----

  /// The caret is in a link, or the selection begins in one.
  bool inLink = false;

  // ---- Table ----

  /// The caret is in a table.
  bool inTable = false;

  /// Several table cells are selected.
  bool severalCells = false;

  /// Vertical alignment of the cell of the caret: `top`, `center` or
  /// `bottom`.
  String cellAlignment = 'top';

  /// Name of the style of the table, empty for none.
  String tableStyle = '';

  /// The parts of the table style that the table uses.
  WoTableLook tableLook = const WoTableLook();

  /// The first row of the table is repeated on every page.
  bool repeatHeader = false;

  /// The table styles offered, as they look in this document with
  /// [tableLook]; empty until the caret was in a table.
  Map<String, WoTableStyleSample> tableStyleSamples = const <String, WoTableStyleSample>{};

  /// Last colour chosen for the background of cells.
  String cellColour = '#deeaf6';

  /// The caret is in a footnote or endnote.
  bool inNote = false;

  /// The caret is in a text box.
  bool inTextBox = false;

  /// The caret is in the body text.
  bool get inBody => !inHeaderFooter && !inNote && !inTextBox;

  // ---- Comments ----

  /// The document has comments; one is selected; that is resolved.
  bool hasComments = false;
  bool commentSelected = false;
  bool commentResolved = false;

  // ---- Tracked changes ----

  /// The document has tracked changes; there is one at the caret or in the
  /// selection.
  bool hasChanges = false;
  bool changeSelected = false;

  // ---- Header and footer ----

  /// The caret is in a header or footer.
  bool inHeaderFooter = false;

  /// The first page of the section has a header and footer of its own.
  bool titlePage = false;

  /// Even pages have headers and footers of their own.
  bool evenPages = false;

  /// The section shows the header or footer of the caret of the section
  /// before.
  bool linkedToPrevious = false;

  /// There is a section before.
  bool hasPreviousSection = false;

  /// The distances of header and footer from the edge of the page, in twips.
  int headerDistance = 708;

  /// See [headerDistance].
  int footerDistance = 708;

  /// Last colour chosen for the page colour.
  String pageColour = '#fff2cc';

  /// Name of the paragraph style of the selection, as in the style gallery
  /// (`woGalleryStyles`); empty where it is another style or the
  /// paragraphs differ.
  String style = 'Normal';

  /// Sets the formatting fields back to their defaults, for another
  /// document shown in the window. The view fields stay.
  void resetFormatting() {
    final WoEditorState d = WoEditorState();
    bold = d.bold;
    italic = d.italic;
    underline = d.underline;
    strikethrough = d.strikethrough;
    superscript = d.superscript;
    subscript = d.subscript;
    fontName = d.fontName;
    fontSize = d.fontSize;
    alignment = d.alignment;
    bullets = d.bullets;
    numbering = d.numbering;
    lineSpacing = d.lineSpacing;
    indentLeft = d.indentLeft;
    indentRight = d.indentRight;
    spaceBefore = d.spaceBefore;
    spaceAfter = d.spaceAfter;
    paragraphFlow = d.paragraphFlow;
    style = d.style;
    inLink = d.inLink;
    inTable = d.inTable;
    severalCells = d.severalCells;
    cellAlignment = d.cellAlignment;
    tableStyle = d.tableStyle;
    tableLook = d.tableLook;
    repeatHeader = d.repeatHeader;
    tableStyleSamples = d.tableStyleSamples;
    inNote = d.inNote;
    inTextBox = d.inTextBox;
    inHeaderFooter = d.inHeaderFooter;
    formatPainter = d.formatPainter;
  }

  // ---- View ----

  /// Zoom in percent.
  int zoom = 100;

  /// Whether the zoom follows the size of the view (fit width or whole
  /// page) and how.
  WoZoomFit zoomFit = WoZoomFit.none;

  /// The current page, from 1, and the number of pages of the document
  /// view.
  int currentPage = 1;

  /// The number of pages laid out so far.
  int pageCount = 1;

  /// Whether all pages have been laid out ([pageCount] is final).
  bool layoutDone = true;

  /// Formatting marks (¶) shown.
  bool formattingMarks = false;

  /// Tracked changes shown.
  bool trackedChanges = true;

  /// Status bar shown.
  bool statusBar = true;

  /// Rulers shown.
  bool rulers = true;

  /// Marks at the corners of the text area shown.
  bool marginMarks = true;

  /// Left panel shown.
  bool leftPanel = false;

  /// Right panel shown.
  bool rightPanel = false;

  /// Pane with the chat with an agent shown.
  bool agentPanel = false;

  /// Navigation pane shown.
  bool navigation = false;

  /// Several pages side by side.
  bool multiplePages = false;

  /// Document drawn dark in dark mode.
  bool darkDocument = false;

  /// Ribbon panels always shown (otherwise only the tabs until clicked).
  bool alwaysShowToolbar = true;

  /// Format painter active.
  bool formatPainter = false;
}
