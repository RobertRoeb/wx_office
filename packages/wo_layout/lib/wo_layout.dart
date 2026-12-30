/// Deterministic layout engine of wxoffice.
///
/// All positions and sizes are integers in twips (1/20 point, 1/1440 inch),
/// computed with the shared font metrics of `wo_fonts`, so that line and
/// page breaks are identical on every platform. Pixels appear only when
/// drawing, through [woTwipsToPixels].
///
/// ```dart
/// final int width = woCmToTwips(21.0);        // 11906, width of A4
/// final double px = woTwipsToPixels(width, 96.0);
///
/// final WoParagraphLayout layout = woLayoutDocumentParagraph(document, paragraph, 9026);
/// for (final WoLayoutLine line in layout.lines) { ... }
/// ```
///
/// - [woLayoutParagraph]: breaks the runs of one paragraph into lines
///   ([WoLayoutLine]) of boxes ([WoLayoutBox]) with indents, alignment,
///   tabs and line spacing; the formatting comes from
///   `WoDocument.formats` of `wo_docx`; automatic hyphenation with
///   [WoHyphenation] and the hyphenators of `wo_hyphen`.
/// - [woLayoutDocument]: distributes the body over pages ([WoPage] of
///   [WoPlacedLine]s): sections, page breaks, paragraph spacing, widow
///   control, keep lines, keep with next, simple tables. [WoLayoutJob]
///   does the same in steps, for long documents.
/// - [WoTextMap]: caret and selection on laid out pages: where a
///   [WoTextPosition] is shown, which position is at a point, moving by
///   character, word, line and paragraph.
/// - [woSmartCut], [woSmartInsertSpaces]: the spaces around whole words
///   that are moved or copied.
/// - [woInsertTableOfContents], [woUpdateTablesOfContents]: tables of contents
///   with the page numbers of the laid out pages.
/// - [woFormattingMarks]: where the signs for spaces, tabs, breaks and ends of
///   paragraphs stand, if they are shown.
/// - [woLayoutMetrics]: the font metrics a character is measured with,
///   with a free font of the same kind for fonts without metrics and
///   another bundled font for characters a font lacks
///   ([woLayoutClusterMetrics]: for a letter with combining accents,
///   [woLayoutLineMetrics]: the font that gives the height then,
///   [woLayoutSymbolHeight]: the height of symbols,
///   [woLayoutFontHeight]: that of fonts without metrics).
library;

export 'src/caret.dart';
export 'src/fonts.dart';
export 'src/formatting_marks.dart';
export 'src/page_layout.dart';
export 'src/paragraph_frame.dart';
export 'src/paragraph_layout.dart';
export 'src/symbols.dart';
export 'src/toc.dart';
export 'src/units.dart';
