// Distribution of paragraphs and tables over pages.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';

import 'paragraph_frame.dart';
import 'paragraph_layout.dart';

part 'floating_layout.dart';
part 'header_footer_layout.dart';
part 'notes_layout.dart';
part 'shape_layout.dart';
part 'table_layout.dart';

/// A line placed on a page. Draw a box of it at
/// (`x + box.x`, `y + line.baseline - box.baselineShift`), in twips from
/// the top left corner of the page.
class WoPlacedLine {
  WoPlacedLine._(this.paragraph, this.layout, this.line, this.x, this.y,
      {this.cellShading, this.clipped = false, this.order = 0, this.repeated = false});

  /// The paragraph the line belongs to.
  final WoParagraph paragraph;

  /// The layout of the whole paragraph.
  final WoParagraphLayout layout;

  /// The line.
  final WoLayoutLine line;

  /// Left edge of the paragraph's text area on the page (box positions
  /// are relative to it).
  final int x;

  /// Top of the line on the page.
  final int y;

  /// The background of the table cell that holds the line (`RRGGBB`), null
  /// for none. Text of automatic colour is white on a dark background.
  final String? cellShading;

  /// Whether the line is not to be drawn: it lies below the end of a table
  /// row of exact height.
  final bool clipped;

  /// The place of the paragraph in the document: a paragraph with a larger
  /// number comes later. On a page the lines need not be in this order,
  /// where the cells of a table row go on on the next page.
  final int order;

  /// Whether the line is a copy in a header row of a table that is repeated
  /// on a further page.
  final bool repeated;
}

/// A table cell placed on a page, in twips from the top left corner of the
/// page, with the borders it draws, centred on its edges, and its
/// background (`RRGGBB` or null), see [WoTableFormats.cellFormat]. Where two
/// cells have different borders for the edge between them, the wider one is
/// to be drawn over the other. Of vertically merged cells every one is
/// placed, without the borders between them. A cell that goes on on the
/// next page is placed on both. The cells of a nested table come after the
/// one that holds it.
typedef WoPlacedCell = ({
  WoTableCell cell,
  int x,
  int y,
  int width,
  int height,
  WoBorders borders,
  String? shading,
});

/// Lines and table cells placed on a page: its body text, its header, its
/// footer or its notes.
class WoPlacedContent {
  WoPlacedContent._();

  /// No content.
  static final WoPlacedContent empty = WoPlacedContent._();

  /// The lines, top to bottom (table cells left to right).
  final List<WoPlacedLine> lines = <WoPlacedLine>[];

  /// The table cells.
  final List<WoPlacedCell> cells = <WoPlacedCell>[];

  /// The floating objects attached to the text, in its order.
  final List<WoPlacedFloat> floats = <WoPlacedFloat>[];

  /// The name of the part with the text of a header or footer
  /// ([WoHeaderFooter.part]), null for other text.
  String? get part => _part;
  String? _part;

  // The height of a header or footer with the space around it.
  int _height = 0;

  // Adds [part] of a table with its top left corner at [left], [top].
  void _addPart(_Part part, int left, int top) {
    for (final _PartCell c in part.cells) {
      cells.add((
        cell: c.cell.cell,
        x: left + c.x,
        y: top + c.top,
        width: c.cell.width,
        height: c.bottom - c.top,
        borders: (
          top: c.topBorder,
          bottom: c.bottomBorder,
          left: c.cell.format.borders.left,
          right: c.cell.format.borders.right,
          insideH: null,
          insideV: null,
        ),
        shading: c.cell.format.shading,
      ));
    }
    for (final _PartLine l in part.lines) {
      lines.add(WoPlacedLine._(l.block.paragraph, l.block.layout, l.line, left + l.x, top + l.y,
          cellShading: l.shading, clipped: l.clipped, order: l.block.order, repeated: l.repeated));
      if (!l.clipped && l.block.layout.floating.isNotEmpty) _addFloatsInCell(lines.last);
    }
  }

  // Places the objects attached to the text of [placed], a line in a table
  // cell, where its layout has them ([_Layouter._layoutInCell]). In headers
  // and footers: whatever they count from, it is the text area of the cell.
  void _addFloatsInCell(WoPlacedLine placed) {
    final int width = placed.layout.width;
    final int top = placed.y - placed.line.top;
    final _PageBox cell = (
      width: placed.x + width, height: 1 << 30, left: placed.x, right: placed.x + width, top: top, bottom: top, isOdd: true);
    for (final WoLayoutBox box in placed.line.boxes) {
      if (box.isDeleted || !(box.object?.isFloating ?? false)) continue;
      final ({int x, int y})? place = _objectsInCell[placed.layout]?.places[box.start];
      floats.add(place != null
          ? WoPlacedFloat._(placed.paragraph, box, placed.x + place.x, top + place.y, box.object!.width ?? 0, box.object!.height ?? 0)
          : _placeFloat(placed.paragraph, box, cell, (x: placed.x, width: width),
              top: top, lineTop: placed.y, character: placed.x + box.x));
    }
  }

  // The first [height] twips of a header or footer; [edge] is its top, or
  // with [atBottom] its bottom.
  WoPlacedContent _limited(int height, int edge, {bool atBottom = false}) {
    if (_height <= height) return this;
    final WoPlacedContent result = _moved(atBottom ? _height - height : 0).._height = height;
    final int bottom = atBottom ? edge : edge + height;
    result.lines.removeWhere((WoPlacedLine l) => l.y + l.line.height > bottom);
    result.cells.removeWhere((WoPlacedCell c) => c.y + c.height > bottom);
    return result;
  }

  void _append(WoPlacedContent other) {
    lines.addAll(other.lines);
    cells.addAll(other.cells);
    floats.addAll(other.floats);
  }

  // A copy, [dy] further down and [dx] to the right.
  WoPlacedContent _moved(int dy, {int dx = 0}) {
    final WoPlacedContent result = WoPlacedContent._()
      .._height = _height
      .._part = _part;
    for (final WoPlacedCell c in cells) {
      result.cells.add((
        cell: c.cell,
        x: c.x + dx,
        y: c.y + dy,
        width: c.width,
        height: c.height,
        borders: c.borders,
        shading: c.shading,
      ));
    }
    for (final WoPlacedLine l in lines) {
      result.lines.add(WoPlacedLine._(l.paragraph, l.layout, l.line, l.x + dx, l.y + dy,
          cellShading: l.cellShading, clipped: l.clipped, order: l.order, repeated: l.repeated));
    }
    for (final WoPlacedFloat f in floats) {
      result.floats.add(f._moved(dy, dx: dx));
    }
    return result;
  }
}

/// A line between two columns of text, in twips from the top left corner of
/// the page ([WoSectionProperties.columnSeparator]).
typedef WoColumnLine = ({int x, int top, int bottom});

/// One page, with the lines and table cells of the body text.
class WoPage extends WoPlacedContent {
  WoPage._(this.number, this.pageNumber, this.sectionNumber, this.section, this.width, this.height) : super._() {
    _fitMargins();
  }

  /// The number of the page in the document, from 1.
  final int number;

  /// The page number that headers and footers show: it can start again in a
  /// section ([WoSectionProperties.pageNumberStart]).
  final int pageNumber;

  /// The number of the section that started the page, from 1.
  final int sectionNumber;

  /// The section that started the page (its size and margins).
  final WoSectionProperties section;

  /// Width of the page in twips.
  final int width;

  /// Height of the page in twips.
  final int height;

  late int _marginTop;
  late int _marginBottom;

  /// Top of the text area: the top margin, or the end of a higher header.
  int get marginTop => _marginTop;

  /// Distance of the bottom of the text area from the bottom edge: the
  /// bottom margin, or the top of a higher footer.
  int get marginBottom => _marginBottom;

  /// Left edge of the text area.
  int get marginLeft => (section.marginLeft ?? _defaultMargin).abs();

  /// Distance of the right end of the text area from the right edge.
  int get marginRight => (section.marginRight ?? _defaultMargin).abs();

  /// The header, null for none. Its lines are not part of [lines]. Pages
  /// with the same header share it.
  WoPlacedContent? get header => _header;
  WoPlacedContent? _header;

  /// The footer, null for none.
  WoPlacedContent? get footer => _footer;
  WoPlacedContent? _footer;

  /// Which header and footer the page shows, if there are any: `first`,
  /// `even` or `default` ([WoSectionProperties.headerParts]).
  String get headerType => _headerType;
  String _headerType = 'default';

  /// The footnotes with the line above them, null for none.
  WoPlacedContent? get footnotes => _footnotes;
  WoPlacedContent? _footnotes;

  /// The endnotes with the line above them, null for none. They stand below
  /// the text at the end of the document or of a section.
  WoPlacedContent? get endnotes => _endnotes;
  WoPlacedContent? _endnotes;

  /// The header, the footer, the body text and the notes, as far as there
  /// are any.
  List<WoPlacedContent> get contents => <WoPlacedContent>[?_header, ?_footer, this, ?_footnotes, ?_endnotes];

  // Moves the text area below a header and above a footer that are higher
  // than the margins, unless the margins are negative.
  void _fitMargins() {
    _marginTop = (section.marginTop ?? _defaultMargin).abs();
    _marginBottom = (section.marginBottom ?? _defaultMargin).abs();
    final int? headerHeight = _header?._height;
    if (headerHeight != null && (section.marginTop ?? 0) >= 0) {
      _marginTop = max(_marginTop, (section.headerDistance ?? _defaultDistance) + headerHeight);
    }
    final int? footerHeight = _footer?._height;
    if (footerHeight != null && (section.marginBottom ?? 0) >= 0) {
      _marginBottom = max(_marginBottom, (section.footerDistance ?? _defaultDistance) + footerHeight);
    }
  }

  /// Whether there is no text on the page, but for its header, footer and
  /// footnotes.
  bool get isEmpty => lines.isEmpty && cells.isEmpty && _endnotes == null;

  /// The lines between the columns of text.
  final List<WoColumnLine> columnLines = <WoColumnLine>[];

  /// The columns of text on the page, from top to bottom and left to right:
  /// their left edges and widths, and where their text begins in [lines].
  /// (Text over the whole width counts as one column.)
  final List<({int x, int width, int line})> columns = <({int x, int width, int line})>[];

  /// While a [WoLayoutJob] runs: whether the text in columns on the page may
  /// still be arranged in another way ([lines] may get shorter again).
  bool get isChanging => _changing;
  bool _changing = false;

  /// While a [WoLayoutJob] runs: how often the text on the page has been
  /// arranged anew, around a floating object attached to text further down.
  /// What was known of [lines] before is not valid then.
  int get rearranged => _rearranged;
  int _rearranged = 0;

  _PageBox get _box => (
        width: width,
        height: height,
        left: marginLeft,
        right: width - marginRight,
        top: marginTop,
        bottom: height - marginBottom,
        isOdd: pageNumber.isOdd,
      );
}

/// The result of [woLayoutDocument]: the pages of the body.
class WoDocumentLayout {
  WoDocumentLayout._(this.pages);

  /// The pages, at least one.
  final List<WoPage> pages;

  /// A text form for tests and comparisons: per page its number and size,
  /// then per line its top, left edge, height and text, first those of the
  /// header and the footer, after the body those of the notes; with [boxes] also
  /// the baseline and every box as `x+width`, so that a change of a single
  /// width shows, and the table cells (background: borders at the top, left,
  /// bottom and right), last the floating objects.
  String describe({bool boxes = false}) {
    final StringBuffer out = StringBuffer();
    for (final WoPage page in pages) {
      out.writeln('page ${page.number} ${page.width}x${page.height}');
      for (final WoPlacedContent content in page.contents) {
        if (content == page.header) out.writeln(' header');
        if (content == page.footer) out.writeln(' footer');
        if (content == page && (page.header ?? page.footer) != null) out.writeln(' body');
        if (content == page.footnotes) out.writeln(' footnotes');
        if (content == page.endnotes) out.writeln(' endnotes');
        _describe(content, out, boxes);
      }
      for (final WoColumnLine line in page.columnLines) {
        out.writeln('  line ${line.x} ${line.top}-${line.bottom}');
      }
    }
    return out.toString();
  }

  static void _describe(WoPlacedContent page, StringBuffer out, bool boxes) {
    for (final WoPlacedLine placed in page.lines) {
      final String text = <String>[
        for (final WoLayoutBox box in placed.line.boxes)
          switch (box.kind) {
            WoBoxKind.text || WoBoxKind.hyphen => box.text,
            WoBoxKind.label => box.text,
            WoBoxKind.space => ' ',
            WoBoxKind.tab => '\t',
            WoBoxKind.object => '[obj]',
          },
      ].join();
      out.writeln('  ${placed.y} ${placed.x} ${placed.line.height} $text');
      if (boxes) {
        out.writeln('    b${placed.line.baseline}${<String>[
          for (final WoLayoutBox box in placed.line.boxes) ' ${box.x}+${box.width}',
        ].join()}');
      }
    }
    for (final WoPlacedFloat f in page.floats) {
      out.writeln('  float ${f.x} ${f.y} ${f.width}x${f.height} ${f.floating.wrap.name}');
    }
    for (final WoLayoutBox box in page.shapes) {
      for (final WoPlacedShapeText text in box.shapeTexts) {
        out.writeln('  text in a shape ${text.part.centerX.round()} ${text.part.centerY.round()} '
            '${text.part.width.round()}x${text.part.height.round()} ${text.part.rotation.round()}');
        _describe(text.content, out, boxes);
      }
    }
    if (!boxes) return;
    for (final WoPlacedCell cell in page.cells) {
      String edge(WoBorder? b) => woBorderVisible(b) ? '${b!.style} ${b.size} ${b.color ?? 'auto'}' : '-';
      out.writeln('  cell ${cell.x} ${cell.y} ${cell.width}x${cell.height} ${cell.shading ?? 'none'}: '
          '${edge(cell.borders.top)}, ${edge(cell.borders.left)}, '
          '${edge(cell.borders.bottom)}, ${edge(cell.borders.right)}');
    }
  }
}

// Word's defaults without section properties: Letter, margins of one inch.
const int _defaultPageWidth = 12240;
const int _defaultPageHeight = 15840;
const int _defaultMargin = 1440;

/// Lays out the body of [document] on pages, with automatic
/// [hyphenation] if given (see [WoHyphenation.of]).
///
/// - Sections start on a new page (`nextPage`, the default), on the next
///   odd or even page (with an empty page in between where needed) or on
///   the same page (`continuous`; the new left and right margins apply at
///   once, page size and bottom margin with the next page), or in the next
///   column (`nextColumn`, if it has as many columns).
/// - Columns are filled one after the other. Where a section ends in the
///   middle of a page (a continuous section or endnotes follow), its last
///   lines are spread over the columns, so that these are as short as
///   possible, unless the page has a column break. The space before a
///   paragraph is dropped at the top of the page only.
/// - Between paragraphs Word takes the larger of the space after the
///   first and the space before the second, not their sum (measured in
///   Word, in all compatibility modes); contextual spacing drops them between
///   paragraphs of the same style. The space before is dropped at the
///   top of a page that the text flowed onto or that begins with a page break
///   (in documents before Word 2013 page break before keeps it). After a
///   section break that part of it stays by which it is larger than the
///   space after the paragraph before (measured in Word).
/// - A line fits if its bottom is not below the text area; a page gets at
///   least one line. Widow control keeps at least two lines of a
///   paragraph on each page; keep lines keeps a paragraph on one page;
///   keep with next keeps the last line of a paragraph on the page of the
///   first lines of the next one; page break before starts a new page;
///   a page break in the text (`\f`) too (at the start of a paragraph with
///   text it needs no space at the end of the page), a column break (U+000E) a new
///   column. All keeps are dropped where
///   they cannot be met on an empty page.
/// - Tables: cell widths from the table grid; borders, cell margins,
///   indent, alignment, row heights, vertical alignment and vertical merges
///   as in Word. The table starts at the left margin in documents of Word
///   2013 and later, before that its text does. Tables in cells are laid
///   out the same way.
/// - A table row that does not fit on the page is split, each cell between
///   its lines with the rules for paragraphs above; the bottom border of the
///   table closes the page, its top border starts the next one, vertical
///   alignment counts for each part. A row moves to the next page as a whole
///   if a cell cannot start on the page, if its given height does not fit or
///   if it may not be split. Header rows are repeated on every page (not
///   those of nested tables). Keep with next and page break before count for
///   a row if its first paragraph has them.
///
/// - Headers and footers: that of the first page of a section, of even pages
///   or of all pages ([WoSectionProperties.headerParts]). A header starts at
///   its distance from the top edge, a footer ends at its distance from the
///   bottom edge, both with the space before and after their paragraphs. One
///   that is higher than the margin moves the text area, unless the margin
///   is negative. If both together are higher than four fifths of the page,
///   only two fifths of each are shown.
/// - Page numbers go on over the sections or start again
///   ([WoSectionProperties.pageNumberStart]). With headers for even and odd
///   pages, or where a section has to start on an odd or even page, there is
///   an empty page (without header and footer) between two pages whose
///   numbers are both odd or both even. The fields PAGE, NUMPAGES,
///   SECTIONPAGES and SECTION in headers and footers show the numbers of
///   their page, other fields their last result.
///
/// - Footnotes stand at the bottom of the page of their reference, or below
///   its text; what does not fit goes on on the next page. Endnotes come
///   after the text of the document or section, see [WoNoteSettings].
///
/// - Floating objects stand where [WoFloating] says, on the page of the line
///   that they are attached to; in a table cell they count from the cell.
///   Text goes around them ([woLayoutParagraph]), also the text before their
///   paragraph if they reach into it; they stay where they were found then.
///   Those of headers and footers push the body text away, too. Tables start
///   below an object that is in their way.
///
///   A paragraph counts from the top of its space before. An object that moves
///   with the text and has text around it stays on the page and, since Word
///   2013, between the margins above and below; if it does not fit there below
///   the line that it is attached to, that line goes to the next page. In a table
///   cell it stays in the cell, and the row becomes high enough for it. An
///   object in front of or behind the text stays where it is, also partly
///   outside the page. (All this is measured in Word.)
WoDocumentLayout woLayoutDocument(WoDocument document, {WoHyphenation? hyphenation, bool showRevisions = false}) {
  final WoLayoutJob job = WoLayoutJob(document, hyphenation: hyphenation, showRevisions: showRevisions);
  while (!job.step(1 << 30)) {}
  return job.layout;
}

/// The layout of [woLayoutDocument] in steps, for long documents: an
/// application lays out some blocks at a time (e.g. from a timer) and
/// shows the pages done so far. The result is the same as that of
/// [woLayoutDocument].
///
/// ```dart
/// final WoLayoutJob job = WoLayoutJob(document);
/// job.step(50);                 // the first 50 blocks: the first pages
/// showPages(job.pages);
/// while (!job.step(50)) { ... } // the rest, later
/// ```
///
/// The last page of [pages] may still grow until [isDone]; the pages
/// before it are complete, but for the number of pages in headers and
/// footers: until [isDone] it is that of the job before ([reuse]) or of the
/// pages laid out.
///
/// After an edit, a new job can take over the paragraph layouts of the job
/// before ([reuse]): only the changed paragraphs are laid out again, the
/// pages are made anew (which is fast). A layout is taken for the same
/// paragraph (its XML element) at the same width; the edits of `wo_docx`
/// put new elements in place of the paragraphs they change, so their old
/// layouts are not found. A paragraph changed in place (e.g. its
/// formatting) must be passed in `changed`; after a change of styles,
/// document defaults or hyphenation, lay out without [reuse].
class WoLayoutJob {
  /// Prepares the layout of [document]; nothing is laid out before [step].
  /// With [reuse], the paragraph layouts of that job are used again for
  /// the paragraphs not in [changed] (see above). With [showRevisions]
  /// tracked changes are shown (see [woLayoutDocumentParagraph]); a job with
  /// another setting is not used again.
  WoLayoutJob(this.document,
      {WoHyphenation? hyphenation,
      WoLayoutJob? reuse,
      Iterable<WoParagraph> changed = const <WoParagraph>[],
      this.showRevisions = false})
      : _paginator = _Paginator(document, hyphenation,
            showRevisions: showRevisions,
            reuse: reuse == null || reuse.showRevisions != showRevisions
                ? null
                : (Map<(WoParagraph, int), WoParagraphLayout>.of(reuse._paginator._layouts)
                  ..removeWhere(((WoParagraph, int) key, WoParagraphLayout _) => changed.contains(key.$1))),
            reuseFields: reuse == null || reuse.showRevisions != showRevisions
                ? null
                : (Map<_FieldKey, WoParagraphLayout>.of(reuse._paginator._stories.fieldLayouts)
                  ..removeWhere((_FieldKey key, WoParagraphLayout _) => changed.contains(key.$1))),
            expectedPages: reuse == null || !reuse.isDone ? 0 : reuse.pages.length);

  /// The document laid out.
  final WoDocument document;

  /// Whether tracked changes are shown.
  final bool showRevisions;

  final _Paginator _paginator;
  int _section = -1;
  _Items? _items;
  int _index = 0;
  bool _done = false;

  /// Whether the whole document has been laid out.
  bool get isDone => _done;

  /// The pages laid out so far.
  List<WoPage> get pages => _paginator.pages;

  /// The pages laid out so far, complete when [isDone].
  WoDocumentLayout get layout => WoDocumentLayout._(_paginator.pages);

  /// Lays out up to [blocks] more paragraphs or tables of the body.
  /// Returns [isDone].
  bool step(int blocks) {
    int count = 0;
    while (!_done && count < blocks) {
      final _Items? items = _items;
      if (items == null || _index >= items.length) {
        final List<WoSection> sections = document.sections;
        final bool last = _section + 1 >= sections.length;
        if (items != null) {
          final _Items? notes = _paginator.endnotes(_section, items, last: last);
          _items = notes;
          _index = 0;
          if (notes != null) continue;
          if (!last && _paginator.goesOnWith(sections[_section + 1].properties)) _paginator.closeColumns(items);
        }
        if (last) {
          _paginator.finish();
          _done = true;
          break;
        }
        _section++;
        _paginator.startSection(sections[_section].properties, first: _section == 0);
        _items = _paginator.items(sections[_section].blocks, sectionBreak: _section + 1 < sections.length);
        _index = 0;
        continue;
      }
      _index = _paginator.place(items, _index);
      count++;
    }
    return _done;
  }
}

// ------------------------------------------------------------------ items

sealed class _Item {}

class _ParagraphItem extends _Item {
  _ParagraphItem(this.paragraph, this.layout);

  final WoParagraph paragraph;
  final WoParagraphLayout layout;

  WoParagraphFormat get format => layout.format;
}

class _TableItem extends _Item {
  _TableItem(this.table);

  final _Table table;
}

// The paragraphs and tables of [blocks], also those in content controls.
List<WoBlock> _flatBlocks(List<WoBlock> blocks) {
  final List<WoBlock> result = _flat(blocks);
  for (int i = 0; i < result.length; i++) {
    final WoBlock block = result[i];
    if (block is! WoParagraph) continue;
    final WoBlock? previous = i > 0 ? result[i - 1] : null;
    final WoBlock? next = i + 1 < result.length ? result[i + 1] : null;
    _neighbours[block] = (
      previous: previous is WoParagraph ? previous : null,
      next: next is WoParagraph ? next : null,
    );
  }
  return result;
}

// The paragraphs directly before and after those that [_flatBlocks] gave,
// for their borders.
final Expando<({WoParagraph? previous, WoParagraph? next})> _neighbours =
    Expando<({WoParagraph? previous, WoParagraph? next})>();

List<WoBlock> _flat(List<WoBlock> blocks) => <WoBlock>[
      for (final WoBlock block in blocks)
        ...switch (block) {
          WoParagraph() || WoTable() => <WoBlock>[block],
          WoContentControl() => _flat(block.content.blocks),
          WoOtherBlock() => const <WoBlock>[],
        },
    ];

// The items of a section, made when first used: keep with next looks at
// the paragraphs after the current one.
class _Items {
  _Items(this._blocks, this._width, this._make, {required this.sectionBreak})
      : _made = List<Map<int, _Item>?>.filled(_blocks.length, null);

  final List<WoBlock> _blocks;
  final _Item Function(WoBlock, int width) _make;
  // the width of the current column, and what has been made for widths
  final int Function() _width;
  final List<Map<int, _Item>?> _made;

  // Whether the last paragraph holds a section break.
  final bool sectionBreak;

  int get length => _blocks.length;

  _Item operator [](int index) {
    final int width = _width();
    return (_made[index] ??= <int, _Item>{})[width] ??= _make(_blocks[index], width);
  }
}

// ------------------------------------------------------------- paginator

// A column: its left edge on the page and its width.
typedef _Column = ({int x, int width});

// A place in the items of a section: the item, and the line or the place in
// the table with which it goes on.
typedef _Position = ({int item, int line, ({_Table table, _TableAt at})? at, _Rest? rest});

// A paragraph from which lines are on the columns before: its layout, from
// the text at [from] on (0: all of it).
typedef _Rest = ({WoParagraphLayout layout, int from});

// The columns with a limited height are full.
class _ColumnsFull implements Exception {
  const _ColumnsFull();
}

// The page is laid out again from [item] on.
class _Again implements Exception {
  const _Again(this.item);

  final int item;
}

// A floating object: its paragraph and its place in the text.
typedef _FloatKey = (WoParagraph paragraph, int offset);

class _Paginator {
  _Paginator(this.document, this.hyphenation,
      {Map<(WoParagraph, int), WoParagraphLayout>? reuse,
      Map<_FieldKey, WoParagraphLayout>? reuseFields,
      int expectedPages = 0,
      this.showRevisions = false})
      : _reuse = reuse {
    _stories = _HeaderFooterLayouter(
        document, _layoutOf, reuseFields, expectedPages, showRevisions: showRevisions);
  }

  // The headers and footers.
  late final _HeaderFooterLayouter _stories;

  // The number for the next page ([WoPage.pageNumber]).
  int _nextNumber = 1;

  final WoDocument document;
  final WoHyphenation? hyphenation;
  final bool showRevisions;
  final List<WoPage> pages = <WoPage>[];

  // The paragraph layouts made or taken over so far, by paragraph and
  // width, and those of the job before that may be taken over.
  final Map<(WoParagraph, int), WoParagraphLayout> _layouts = <(WoParagraph, int), WoParagraphLayout>{};
  final Map<(WoParagraph, int), WoParagraphLayout>? _reuse;

  WoParagraphLayout _layoutOf(WoParagraph paragraph, int width, {bool inTable = false, Map<int, String>? marks}) {
    final (WoParagraph, int) key = (paragraph, width);
    final Map<int, String> noteMarks = marks ?? _pageMarks[paragraph] ?? woNoteMarks(document, paragraph);
    final WoParagraphLayout? made = _layouts[key];
    // the number of a note is another one than before
    if (made != null && !_sameMarks(made.noteMarks, noteMarks)) _layouts.remove(key);
    final WoParagraphLayout? old = _reuse?[key];
    // a paragraph whose list label changed (a number before it was added
    // or removed) is laid out again
    return _layouts[key] ??= old != null &&
            old.label == document.listLabel(paragraph)?.text &&
            old.contentVersion == paragraph.contentVersion &&
            _sameMarks(old.noteMarks, noteMarks) &&
            old.frame == _frameOf(paragraph, old) &&
            // (beside the objects of other paragraphs in the cell)
            !(inTable && (old.isWrapped || old.floating.isNotEmpty || (_tables.at?.obstacles.isNotEmpty ?? false)))
        ? old
        : inTable
            ? _layoutInCell(paragraph, width, noteMarks)
            : woLayoutDocumentParagraph(document, paragraph, width,
                hyphenation: hyphenation, noteMarks: noteMarks, showRevisions: showRevisions,
                previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next);
  }

  // A paragraph in a table cell or a note: around its own objects and those
  // of the paragraphs before it in the cell.
  //
  // Measured in Word: an object counts from the cell (`page`, with its
  // margins), or from its text area, across; down from the top of the text of
  // the cell or from the paragraph. One with text around it stays in the
  // cell, and the row becomes as high as it needs, in Word 2013 and later
  // with the distance below it.
  WoParagraphLayout _layoutInCell(WoParagraph paragraph, int width, Map<int, String> noteMarks) {
    final _InCell? at = _tables.at;
    WoParagraphLayout layOut(List<WoObstacle> obstacles, int space) => woLayoutDocumentParagraph(
        document, paragraph, width,
        hyphenation: hyphenation, inTable: true, noteMarks: noteMarks, showRevisions: showRevisions,
        previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next,
        obstacles: obstacles, space: space);
    WoParagraphLayout layout = layOut(const <WoObstacle>[], 0);
    if (layout.floating.isEmpty && (at == null || at.obstacles.isEmpty)) return layout;
    final ({int y, int space}) place = at?.place(layout.format) ?? (y: 0, space: 0);
    final int marginLeft = at?.marginLeft ?? 0;
    final int cellWidth = marginLeft + width + (at?.marginRight ?? 0);
    final _PageBox cell =
        (width: cellWidth, height: 0, left: marginLeft, right: marginLeft + width, top: 0, bottom: 0, isOdd: true);
    final List<_Obstacle> all = <_Obstacle>[...?at?.obstacles];
    final int before = all.length;
    void goAround() {
      final List<WoObstacle> obstacles = _obstaclesAt(all, marginLeft, place.y, space: place.space);
      if (layout.isWrapped || !_areBeside(obstacles, width, layout.height)) layout = layOut(obstacles, place.space);
    }

    goAround();
    final Map<int, ({int x, int y})> places = <int, ({int x, int y})>{};
    final Map<int, int> bottoms = <int, int>{};
    for (final WoLayoutBox box in layout.floating) {
      final ({int character, int lineBottom, int lineTop, int top}) line = _lineOf(layout, box, place.y, space: place.space)!;
      final WoPlacedFloat float = _placeFloat(paragraph, box, cell, (x: marginLeft, width: width),
          top: line.top, lineTop: line.lineTop, character: marginLeft + line.character, keep: _Keep.inCell);
      places[box.start] = (x: float.x - marginLeft, y: float.y - place.y);
      final _Obstacle? obstacle = float._obstacle;
      if (obstacle == null) continue;
      bottoms[box.start] = float.y + float.height - place.y +
          (document.formats.compatibilityMode >= 15 ? float.floating.distances.bottom : 0);
      all.add(obstacle);
      goAround();
    }
    if (places.isNotEmpty) {
      _objectsInCell[layout] = (places: places, bottoms: bottoms, obstacles: all.sublist(before));
    }
    return layout;
  }

  // ---- floating objects

  // The parts of the page that the text leaves free: for the objects placed
  // so far, and for those further down that reach into the text before
  // text, once they have been found ([_early]). (Measured in Word: an object
  // attached to a paragraph, too, stays where it was found, also if the text
  // goes further down because of it.)
  final List<_Obstacle> _obstacles = <_Obstacle>[];
  final Map<_FloatKey, WoPlacedFloat> _early = <_FloatKey, WoPlacedFloat>{};

  // Those that would go to the next page if the text before went around them.
  final Set<_FloatKey> _notEarly = <_FloatKey>{};

  // Goes back to the start of the region on the page; null if that cannot be.
  int Function()? _regionAgain;

  // Whether a block is being placed: only then [_Again] may be thrown.
  bool _placing = false;

  Iterable<_Obstacle> get _allObstacles => 
      _obstacles.followedBy(<_Obstacle>[for (final WoPlacedFloat f in _early.values) ?f._obstacle]);

  Never _arrangeAgain() {
    final int item = _regionAgain!();
    _page._rearranged++;
    _reserve = 0;
    _reservedFor.clear();
    throw _Again(item);
  }

  // Adds an object to the page. If the text before is in its way, it is
  // arranged again.
  void _addFloat(WoPlacedFloat float, int order) {
    _target.floats.add(float);
    final _Obstacle? o = float._obstacle;
    final _FloatKey key = (float.paragraph, float.box.start);
    if (o == null || _early.containsKey(key)) return;
    _obstacles.add(o);
    if (_regionAgain == null || _notEarly.contains(key)) return;
    final bool covers = _page.lines.any((WoPlacedLine l) =>
        l.order != order &&
        l.y < o.bottom && l.y + l.line.height > o.top &&
        l.x < o.right && l.x + l.layout.width > o.left);
    if (!covers) return;
    _early[key] = float;
    _arrangeAgain();
  }

  // The page is full: without the room for objects that are not on it.
  void _checkEarly() {
    if (_early.isEmpty) return;
    final Set<_FloatKey> placed = <_FloatKey>{
      for (final WoPlacedFloat f in _page.floats) (f.paragraph, f.box.start),
    };
    final List<_FloatKey> missing = <_FloatKey>[
      for (final _FloatKey k in _early.keys)
        if (!placed.contains(k)) k,
    ];
    if (missing.isEmpty || !_placing || _regionAgain == null) return;
    missing.forEach(_early.remove);
    _notEarly.addAll(missing);
    _arrangeAgain();
  }

  // The frame of [paragraph] with the neighbours it has now, if it is laid
  // out as in [layout].
  WoParagraphFrame? _frameOf(WoParagraph paragraph, WoParagraphLayout layout) =>
      WoParagraphFrame.of(document, paragraph, layout.format, layout.width,
          previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next);

  static bool _sameMarks(Map<int, String> a, Map<int, String> b) {
    if (a.length != b.length) return false;
    for (final int k in a.keys) {
      if (a[k] != b[k]) return false;
    }
    return true;
  }

  // The numbers of notes in the paragraphs where they start again on every
  // page.
  final Map<WoParagraph, Map<int, String>> _pageMarks = <WoParagraph, Map<int, String>>{};

  // The footnotes of the current page.
  late final _PageNotes _notes = _PageNotes(
      document, (WoParagraph p, int width, Map<int, String> marks) => _layoutOf(p, width, inTable: true, marks: marks));

  late final _TableLayouter _tables = _TableLayouter(document,
      (WoParagraph paragraph, int width) => _layoutOf(paragraph, width, inTable: true));

  // The number of paragraphs placed ([WoPlacedLine.order]).
  int _order = 0;

  late WoSectionProperties _section;
  late WoPage _page;
  int _y = 0;
  int _left = _defaultMargin;
  int _width = _defaultPageWidth - 2 * _defaultMargin;

  // Whether the current page was started because the text flowed over.
  bool _flowed = false;
  // the space after the text before the break that began the page: only that
  // part of a space before stays by which it is larger
  int _spaceBeforeBreak = 0;

  // The paragraph before, for the space between paragraphs.
  WoParagraphFormat? _previous;

  // ---- columns
  //
  // A region is the part of a page that one section fills: columns side by
  // side with the same top. Balancing lays it out again with a limited
  // height, from [_start] on; so do footnotes that need space where columns
  // to the left have text already.

  List<_Column> _columns = const <_Column>[(x: _defaultMargin, width: _defaultPageWidth - 2 * _defaultMargin)];
  int _column = 0;
  int _regionTop = 0;

  // Whether the region starts at the top of the page.
  bool _onTop = true;

  // The end of the highest column before the current one, without and with
  // the space after its last paragraph (if that ends in it).
  int _regionEnd = 0;
  int _regionBottom = 0;

  // Whether the last paragraph has begun in a column before.
  bool _split = false;

  // The end of what has been placed in the current column.
  int _placedEnd = 0;

  // The number of lines and cells on the page where the column starts.
  (int, int) _columnStart = (0, 0);

  // Whether the region has a column break: it is not balanced then.
  bool _broken = false;

  // The height of the columns while balancing.
  int? _limit;

  // The start of the region, and the place in the items there.
  int Function()? _start;
  _Position _position = (item: 0, line: 0, at: null, rest: null);

  // Where to go on in the item after coming back to [_start].
  _Position? _resume;

  // A page break at the end of a paragraph; it counts when more text comes.
  bool _pendingBreak = false;

  // The space to keep free for the footnotes of [_reservedFor], which stand
  // in a later column, and those that found no place on the page.
  int _reserve = 0;
  final Set<WoNoteReference> _reservedFor = <WoNoteReference>{};
  final Set<WoNoteReference> _forbidden = <WoNoteReference>{};

  late final bool _modern = document.formats.compatibilityMode >= 15;

  // Whether every column has its own footnotes, see notes_layout.dart.
  bool get _ownNotes => !_modern && _columns.length > 1;

  (int, int) get _targetSize => (_target.lines.length, _target.cells.length);

  bool get _columnIsEmpty => _targetSize == _columnStart;

  // Whether the current place is as good as the top of an empty page: what
  // does not fit here fits nowhere (but for a line with a note that has to
  // go to the next page).
  bool get _fresh => _columnIsEmpty && _onTop && _limit == null && (_column == 0 || _forbidden.isEmpty);

  void _setColumns(List<_Column> columns) {
    _columns = columns;
    _enterColumn(0);
  }

  void _enterColumn(int column) {
    _column = column;
    _left = _columns[column].x;
    _width = _columns[column].width;
  }

  // Starts a region below the text on the page.
  void _startRegion({bool onTop = false}) {
    _onTop = onTop || _y == _page.marginTop;
    _regionTop = _onTop ? _y : _y + (_previous?.spaceAfter ?? 0);
    _regionEnd = _regionBottom = _placedEnd = _y;
    _columnStart = _targetSize;
    _broken = false;
    _reserve = 0;
    _reservedFor.clear();
    _pendingColumn = _column;
    _regionAgain = _column == 0 && !_inEndnotes ? _save() : null;
    _start = _columns.length > 1 && _column == 0 ? _regionAgain ?? _save() : null;
    _page._changing = _start != null;
    _addColumn();
  }

  void _addColumn() {
    if (!_inEndnotes) _page.columns.add((x: _left, width: _width, line: _page.lines.length));
  }

  void _endColumn() {
    _regionEnd = max(_regionEnd, _placedEnd);
    _regionBottom = max(_regionBottom, _placedEnd + (_previous?.spaceAfter ?? 0));
  }

  // Ends the region: the lines between its columns.
  void _endRegion() {
    if (_columns.length == 1) return;
    _endColumn();
    if (_section.columnSeparator && !_inEndnotes) {
      for (int i = 0; i < _column; i++) {
        final _Column c = _columns[i];
        _page.columnLines.add((x: (c.x + c.width + _columns[i + 1].x) ~/ 2, top: _regionTop, bottom: _regionEnd));
      }
    }
  }

  // Goes to the next column, or to the next page.
  void _next({required bool flowed}) {
    if (_column + 1 == _columns.length) return _newPage(flowed: flowed);
    _endColumn();
    final int textEnd = _textEnd;
    _enterColumn(_column + 1);
    _y = _placedEnd = _kept = _regionTop;
    _flowed = flowed;
    _columnStart = _targetSize;
    _addColumn();
    if (_ownNotes) {
      _notes.startColumn(_page, _columns[_column], textEnd, _pageBottom - _regionTop);
      _notes.show(_page, _y);
      if (_notes.pending.isNotEmpty) return _next(flowed: flowed);
    }
  }

  // Whether [next] starts on the page where the section before ends.
  // Before Word 2013 a page with footnotes had no second section.
  bool goesOnWith(WoSectionProperties next) => next.startType == 'continuous' && (_modern || _page.footnotes == null);

  // Ends the columns of a section where more text follows below them.
  void closeColumns(_Items items) {
    if (_pendingBreak) {
      _pendingBreak = false;
      _position = (item: items.length, line: 0, at: null, rest: null);
      _newPage(flowed: true);
    }
    if (_columns.length == 1) return;
    if (!_broken && (_modern || _page.footnotes == null)) _balance(items);
    _endRegion();
    // the space between the last paragraph and the next one, as if it stood
    // above it
    _y = _regionBottom - (_previous?.spaceAfter ?? 0);
    _setColumns(<_Column>[_columns.first]);
  }

  // Lays out the region again, with the least height of its columns.
  void _balance(_Items items) {
    final int Function()? start = _start;
    if (start == null) return;
    bool fits(int? height) {
      _reserve = 0;
      _reservedFor.clear();
      int index = start();
      _limit = height;
      try {
        while (index < items.length) {
          index = place(items, index);
        }
        // Since Word 2013 the space after the last paragraph has to fit, too,
        // if it is not one that has begun in the column before.
        return height == null || !_modern || _split || _column + 1 < _columns.length ||
            _y + (_previous?.spaceAfter ?? 0) <= _regionTop + height;
      } on _ColumnsFull {
        return false;
      } finally {
        _limit = null;
      }
    }

    int low = 0;
    int high = _pageBottom - _regionTop;
    if (!fits(high)) {
      fits(null);
      return;
    }
    while (high - low > 1) {
      final int middle = (low + high) ~/ 2;
      if (fits(middle)) {
        high = middle;
      } else {
        low = middle;
      }
    }
    fits(high);
  }

  // Remembers the current state; the function returned brings it back and
  // returns the item to go on with.
  int Function() _save() {
    final WoPage page = _page;
    final int pageCount = pages.length;
    final int nextNumber = _nextNumber;
    final int lines = page.lines.length;
    final int cells = page.cells.length;
    final int floats = page.floats.length;
    final int obstacles = _obstacles.length;
    final WoPlacedContent? endnotes = page._endnotes == null ? null : (WoPlacedContent._().._append(page._endnotes!));
    final int columnLines = page.columnLines.length;
    final int columns = page.columns.length;
    final (int order, int y, int kept, bool flowed) = (_order, _y, _kept, _flowed);
    final int spaceBeforeBreak = _spaceBeforeBreak;
    final (int top, int end, int placedEnd, (int, int) columnStart) = (_regionTop, _regionEnd, _placedEnd, _columnStart);
    final WoParagraphFormat? previous = _previous;
    final int regionBottom = _regionBottom;
    final bool onTop = _onTop;
    final int separatorHeight = _separatorHeight;
    final _Position position = _position;
    final void Function(WoPage) notes = _notes.save();
    return () {
      pages.length = pageCount;
      _page = page;
      _nextNumber = nextNumber;
      page.lines.length = lines;
      page.cells.length = cells;
      page.floats.length = floats;
      _obstacles.length = obstacles;
      page._endnotes = endnotes == null ? null : (WoPlacedContent._().._append(endnotes));
      page.columnLines.length = columnLines;
      page.columns.length = columns;
      page._changing = _columns.length > 1;
      _enterColumn(0);
      _addColumn();
      _order = order;
      _y = y;
      _kept = kept;
      _flowed = flowed;
      _spaceBeforeBreak = spaceBeforeBreak;
      _regionTop = top;
      _onTop = onTop;
      _regionEnd = end;
      _placedEnd = placedEnd;
      _columnStart = columnStart;
      _previous = previous;
      _regionBottom = regionBottom;
      _separatorHeight = separatorHeight;
      _broken = false;
      _pendingBreak = false;
      _pendingColumn = 0;
      notes(page);
      _notes.show(page, _y);
      _position = position;
      _resume = position.rest != null || position.at != null ? position : null;
      return position.item;
    };
  }

  // The end of the space for text: above the footnotes, or if one of them
  // is split, the end of the lines that have to be on the page ([_kept]).
  int get _bottom {
    final int bottom = _notes.pending.isNotEmpty && _column == _pendingColumn
        ? max(_y, _kept)
        : _pageBottom - max(_notes.height, _reserve);
    final int? limit = _limit;
    return limit == null ? bottom : min(bottom, _regionTop + limit);
  }

  // The column whose text has the reference to the note that is split.
  int _pendingColumn = 0;

  // What the notes of [references] need, see [_PageNotes.needed].
  ({int full, int least}) _needed(List<WoNoteReference> references,
          {List<WoNoteReference> before = const <WoNoteReference>[]}) =>
      _forbidden.isNotEmpty && references.any(_forbidden.contains)
          ? (full: _unlimited, least: _unlimited)
          : _notes.needed(references, before: before);

  // The end of the space for text and footnotes. Where endnotes go on from
  // the page before, Word forgets the height of the line above them.
  int get _pageBottom => _page.height - _page.marginBottom + _separatorHeight;
  int _separatorHeight = 0;

  int _kept = 0;

  // The end of the text on the page, with the space after it.
  int get _textEnd => max(_regionEnd, _y + (_previous?.spaceAfter ?? 0));

  void startSection(WoSectionProperties section, {required bool first}) {
    final String type = section.startType;
    final bool samePage = !first && goesOnWith(section);
    final bool nextColumn = !first && type == 'nextColumn' && section.columns == _columns.length &&
        _column + 1 < _columns.length;
    _position = (item: 0, line: 0, at: null, rest: null);
    if (!samePage && !nextColumn) {
      _pendingBreak = false;
      if (!first) _endRegion();
    }
    // the rest of the footnotes gets pages of its own
    if (!first && !samePage && !nextColumn && _notes.pending.isNotEmpty) _newPage(flowed: true);
    if (!samePage && !nextColumn && !first) _notes.close(_page, _textEnd);
    _section = section;
    _notes.startSection(section);
    final int pageWidth = section.pageWidth ?? _defaultPageWidth;
    final int left = (section.marginLeft ?? _defaultMargin).abs();
    final int width = pageWidth - left - (section.marginRight ?? _defaultMargin).abs();
    final List<_Column> columns = <_Column>[
      for (final _Column c in section.columnsIn(width)) (x: left + c.x, width: c.width),
    ];
    final int? start = section.pageNumberStart;
    if (samePage || nextColumn) {
      _stories.startSection(section, pages.length - 1);
      // the page keeps its number, but counts as the first one
      if (start != null) _nextNumber = start + 1;
      if (nextColumn) {
        _columns = columns;
        _next(flowed: false);
        _previous = null;
        _broken = true;
        _start = null;
        _regionAgain = null;
      } else {
        _setColumns(columns);
        _startRegion();
      }
      return;
    }
    _setColumns(columns);
    int number = start ?? _nextNumber;
    if (!first) {
      final bool wrongSide = type == 'oddPage' && number.isEven || type == 'evenPage' && number.isOdd;
      if (wrongSide) number++;
      if (wrongSide && start == null ||
          document.formats.evenAndOddHeaders && number.isOdd == _page.pageNumber.isOdd) {
        // an empty page in between
        pages.add(_makePage(_page.pageNumber + 1, _stories.sections.length + 1));
      }
    }
    _stories.startSection(section, pages.length);
    _nextNumber = number;
    _newPage(flowed: false);
  }

  WoPage _makePage(int number, int sectionNumber) => WoPage._(pages.length + 1, number, sectionNumber, _section,
      _section.pageWidth ?? _defaultPageWidth, _section.pageHeight ?? _defaultPageHeight);

  void _newPage({required bool flowed}) {
    _spaceBeforeBreak = _previous?.spaceAfter ?? 0;
    if (_limit != null) throw const _ColumnsFull();
    if (_reservedFor.isNotEmpty) {
      // With the space for its notes the reference is no longer on this
      // page: without it, and the reference on the next one.
      _forbidden.addAll(_reservedFor);
      _layOutAgain(0);
    }
    if (pages.isNotEmpty) _checkEarly();
    if (pages.isNotEmpty) {
      _page._changing = false;
      if (_section == _page.section || _column > 0) _endRegion();
      _notes.close(_page, _textEnd);
    }
    _enterColumn(0);
    do {
      _page = _makePage(_nextNumber++, _stories.sections.length);
      _stories.sections.last.last = pages.length;
      pages.add(_page);
      _stories.apply(_page);
      _early.clear();
      _notEarly.clear();
      _obstacles
        ..clear()
        ..addAll(<_Obstacle>[
          for (final WoPlacedContent? c in <WoPlacedContent?>[_page.header, _page.footer])
            for (final WoPlacedFloat f in c?.floats ?? const <WoPlacedFloat>[]) ?f._obstacle,
        ]);
      _y = _page.marginTop;
      _separatorHeight = 0;
      _enterColumn(0);
      _notes.startPage(_ownNotes ? <_Column>[_columns.first] : _columns, _contentHeight);
      while (_ownNotes && _notes.pending.isNotEmpty && _column + 1 < _columns.length) {
        _enterColumn(_column + 1);
        _notes.startColumn(_page, _columns[_column], _y, _contentHeight);
      }
      _regionEnd = _y;
      _notes.show(_page, _y);
      // notes that fill the page: no text on it
    } while (_notes.pending.isNotEmpty);
    _kept = _y;
    _flowed = flowed;
    _previous = null;
    _forbidden.clear();
    if (_inEndnotes) _continueEndnotes();
    _startRegion(onTop: true);
  }

  // Lays out the region again, with [reserve] twips free for footnotes.
  Never _layOutAgain(int reserve) {
    final Set<WoNoteReference> references = <WoNoteReference>{..._reservedFor};
    final int item = _start!();
    _reserve = reserve;
    if (reserve == 0) references.clear();
    _reservedFor
      ..clear()
      ..addAll(references);
    throw _Again(item);
  }

  // Puts the notes with references in [lines] on the page, the text up to
  // [end] stays above them.
  void _addNotes(List<(WoNoteReference, String)> references, int end) {
    if (references.isEmpty) return;
    for (final (WoNoteReference r, String _) in references) {
      if (!r.isCustom) _notes.counted++;
    }
    final bool whole = _notes.pending.isEmpty;
    _notes.add(references, _pageBottom - end);
    if (whole) _pendingColumn = _column;
    _kept = max(_kept, end);
    final Iterable<WoNoteReference> added = references.map(((WoNoteReference, String) r) => r.$1);
    if (_column > 0 && !_ownNotes && _notes.height > _reserve && _regionEnd > _pageBottom - _notes.height && _start != null) {
      _reservedFor.addAll(added);
      _layOutAgain(_notes.height);
    }
    _reservedFor.removeAll(added);
    _notes.show(_page, end);
  }

  // The footnotes with references in [line] of a paragraph.
  static List<WoNoteReference> _referencesIn(WoLayoutLine line, List<WoNoteReference> references) =>
      references.isEmpty
          ? const <WoNoteReference>[]
          : <WoNoteReference>[
              for (final WoNoteReference r in references)
                if (line.boxes.any((WoLayoutBox b) => b.length > 0 && b.start == r.offset)) r,
            ];

  List<WoNoteReference> _footnotesOf(WoParagraph paragraph) => <WoNoteReference>[
        for (final WoNoteReference r in document.noteReferencesOf(paragraph))
          if (r.kind == WoNoteKind.footnote) r,
      ];

  // The numbers of the notes in [paragraph] where they start again on every
  // page, if those with a place from [from] on are on the current one.
  void _numberByPage(WoParagraph paragraph, List<WoNoteReference> references, {int from = 0}) {
    if (!references.any((WoNoteReference r) => r.isNumberedByPage)) return;
    final Map<int, String> marks = <int, String>{...?_pageMarks[paragraph]};
    int number = _notes.counted;
    for (final WoNoteReference r in document.noteReferencesOf(paragraph)) {
      if (r.offset < from && marks.containsKey(r.offset)) continue;
      marks[r.offset] = r.kind == WoNoteKind.footnote && r.isNumberedByPage ? r.markFor(number++) : r.mark;
    }
    _pageMarks[paragraph] = marks;
  }

  // ---------------------------------------------------------- endnotes

  bool _inEndnotes = false;
  int _endnotesFrom = 0;

  // Where the text goes: the page or its endnotes.
  WoPlacedContent get _target => _inEndnotes ? _page._endnotes ??= WoPlacedContent._() : _page;

  // The endnotes that follow the section with the index [section], null for
  // none or if they are done.
  // [items]: the text before them.
  _Items? endnotes(int section, _Items items, {required bool last}) {
    if (_inEndnotes) {
      closeColumns(items);
      _inEndnotes = false;
      return null;
    }
    final List<WoNoteReference> all = document.noteReferences;
    final List<(WoNote, String)> notes = <(WoNote, String)>[];
    int i = _endnotesFrom;
    for (; i < all.length && all[i].section <= section; i++) {
      if (!last && all[i].settings.position != 'sectEnd') return null;
      if (all[i].kind != WoNoteKind.endnote) continue;
      final WoNote? note = document.note(WoNoteKind.endnote, all[i].id);
      if (note != null) notes.add((note, all[i].noteMark));
    }
    _endnotesFrom = i;
    if (notes.isEmpty) return null;
    final List<WoBlock> blocks = <WoBlock>[...?document.noteSeparator(WoNoteKind.endnote)?.blocks];
    final int separators = blocks.length;
    for (final (WoNote note, String mark) in notes) {
      for (final WoParagraph p in note.paragraphs) {
        final Map<int, String> marks = _ownMarks(p, mark);
        if (marks.isNotEmpty) _pageMarks[p] = marks;
      }
      blocks.addAll(note.blocks);
    }
    final List<_Column> columns = _columns;
    closeColumns(items);
    final _Items result = this.items(blocks, sectionBreak: false);
    // the separator stands on the page of the first line below it
    int needed = _textEnd;
    for (int k = 0; k <= separators && k < result.length; k++) {
      final _Item item = result[k];
      if (item is! _ParagraphItem) break;
      needed += k < separators
          ? item.format.spaceBefore + item.layout.height + item.format.spaceAfter
          : item.format.spaceBefore + _firstLinesHeight(item.layout, all: false);
    }
    _position = (item: 0, line: 0, at: null, rest: null);
    if (needed > _bottom && _y > _page.marginTop) _newPage(flowed: true);
    _inEndnotes = true;
    _startRegion();
    if (columns.length == 1) return result;
    // the separator above all columns
    for (int k = 0; k < separators; k++) {
      place(result, k);
    }
    _setColumns(columns);
    _startRegion();
    return this.items(blocks.sublist(separators), sectionBreak: false);
  }

  // The separator above endnotes that go on from the page before.
  void _continueEndnotes() {
    final WoNote? separator = document.noteSeparator(WoNoteKind.endnote, continued: true);
    if (separator == null) return;
    final _Note line = _notes.measure(separator, _width, '');
    _target._addPart(_notes._cutter._cutBlocks(line.blocks, _CellAt.start, _unlimited).part, _left, _y);
    _y += line.height;
    if (_columns.length == 1) _separatorHeight = line.height;
  }

  // All pages are there: the headers and footers that show their number.
  void finish() {
    _endRegion();
    if (pages.isNotEmpty) _page._changing = false;
    if (_notes.pending.isNotEmpty) _newPage(flowed: true);
    if (pages.isNotEmpty) _notes.show(_page, _textEnd);
    for (final WoPage page in pages) {
      if (page.header != null || page.footer != null) _stories.apply(page, pageCount: pages.length);
    }
  }

  // ------------------------------------------------------------ blocks

  // The paragraphs and tables of [blocks], laid out when first needed
  // (with the width of the current column).
  _Items items(List<WoBlock> blocks, {required bool sectionBreak}) {
    return _Items(_flatBlocks(blocks), () => _width, (WoBlock block, int width) => switch (block) {
          final WoParagraph p =>
            _ParagraphItem(p, _layoutOf(p, width)),
          final WoTable t => _TableItem(_tables.measure(t, width)),
          _ => throw StateError('not a paragraph or table'),
        }, sectionBreak: sectionBreak);
  }

  // Places the item [index] of [items]; returns the one to go on with.
  int place(_Items items, int index) {
    _placing = true;
    try {
      if (_pendingBreak) {
        _pendingBreak = false;
        _position = (item: index, line: 0, at: null, rest: null);
        _newPage(flowed: true);
      }
      final _Position? resume = _resume;
      _resume = null;
      switch (items[index]) {
        case final _ParagraphItem p when resume != null:
          _placeLines(p, index, line: resume.line, rest: resume.rest);
          _previous = p.format;
        case final _ParagraphItem p:
          _paragraph(p, items, index);
        case final _TableItem t:
          // (a table that has begun keeps its width)
          _table(resume?.at?.table ?? t.table, items, index, from: resume?.at?.at);
      }
      return index + 1;
    } on _Again catch (again) {
      return again.item;
    } finally {
      _placing = false;
    }
  }

  // Space between the previous paragraph and [format].
  ({int after, int before}) _spacing(WoParagraphFormat format) => _spaceBetween(_previous, format);

  int get _contentHeight => _page.height - _page.marginBottom - _page.marginTop;

  // The lines a paragraph needs on one page, with widow control: all of
  // them if it may not be split, else the first one or two.
  int _firstLinesHeight(WoParagraphLayout layout, {required bool all}) {
    final List<WoLayoutLine> lines = layout.lines;
    final int count = _firstLines(layout, all: all);
    return count >= lines.length ? layout.height : lines[count - 1].top + lines[count - 1].height;
  }

  int _firstLines(WoParagraphLayout layout, {required bool all}) {
    final int length = layout.lines.length;
    if ((all || layout.format.keepLines) && layout.height <= _contentHeight) return length;
    // what follows a page break is not on this page anyway
    if (_isBreak(layout.lines.firstOrNull?.end)) return 1;
    return min(length, layout.format.widowControl ? 2 : 1);
  }

  // The notes with references in these lines.
  List<WoNoteReference> _firstReferences(_ParagraphItem item, {required bool all}) {
    final List<WoNoteReference> references = _footnotesOf(item.paragraph);
    if (references.isEmpty) return references;
    return <WoNoteReference>[
      for (final WoLayoutLine line in item.layout.lines.take(_firstLines(item.layout, all: all)))
        ..._referencesIn(line, references),
    ];
  }

  static bool _isBreak(String? end) => end == 'page' || end == 'column';

  static bool _beginsWithBreak(WoParagraphLayout layout) =>
      _isBreak(layout.lines.firstOrNull?.end) && layout.lines.first.boxes.isEmpty;

  // Whether the paragraph begins with a page break and has text after it.
  static bool _startsNextPage(WoParagraphLayout layout) =>
      _beginsWithBreak(layout) &&
      layout.lines.first.end == 'page' &&
      layout.lines.length > 1 &&
      layout.lines[1].boxes.isNotEmpty;

  static bool _hasBreak(WoParagraphLayout layout) => layout.lines.any((WoLayoutLine l) => _isBreak(l.end));

  // The space between the text before and a paragraph. At the top of a page
  // the space after the paragraph before is gone, and the space before too
  // if the text flowed onto the page; at the top of a column further down
  // it stays.
  int _spaceAbove(WoParagraphFormat format) {
    final ({int after, int before}) spacing = _spacing(format);
    if (!_columnIsEmpty) return max(spacing.after, spacing.before);
    if (_onTop) return _flowed ? 0 : max(0, spacing.before - _spaceBeforeBreak);
    return _column == 0 ? max(spacing.after, spacing.before) : format.spaceBefore;
  }

  // The part of [_spaceAbove] that belongs to the paragraph: what its space
  // before has more than the space after the text before.
  int _ownSpace(WoParagraphFormat format) {
    final int space = _spaceAbove(format);
    if (!_columnIsEmpty || !_onTop && _column == 0) return space - min(space, _spacing(format).after);
    return space;
  }

  void _paragraph(_ParagraphItem item, _Items items, int index) {
    _position = (item: index, line: 0, at: null, rest: null);
    final List<WoNoteReference> references = _footnotesOf(item.paragraph);
    if (references.any((WoNoteReference r) => r.isNumberedByPage)) {
      _numberByPage(item.paragraph, references);
      item = _ParagraphItem(item.paragraph, _layoutOf(item.paragraph, item.layout.width));
    }
    final WoParagraphFormat format = item.format;
    final WoParagraphLayout layout = item.layout;
    if (format.pageBreakBefore && !(_columnIsEmpty && _column == 0 && _onTop)) {
      // (since Word 2013 there is no space before then)
      _newPage(flowed: document.formats.compatibilityMode >= 15);
    }
    int space = _spaceAbove(format);
    // The break itself needs no space on the page.
    final bool startsNextPage = !_columnIsEmpty && _startsNextPage(layout);
    if (startsNextPage) space = max(0, min(space, _bottom - _y - layout.lines.first.height));

    // An empty paragraph with a section break does not start a new page.
    if (items.sectionBreak && index == items.length - 1 && !_columnIsEmpty && _limit == null &&
        _column + 1 == _columns.length &&
        layout.lines.length == 1 && layout.lines.first.boxes.isEmpty && _y + space + layout.height > _bottom) {
      _target.lines.add(WoPlacedLine._(item.paragraph, layout, layout.lines.first, _left, _bottom - layout.height,
          order: _order++));
      _y = _placedEnd = _bottom;
      _previous = format;
      return;
    }

    // Keep lines and keep with next: what has to fit on this page.
    if (!_fresh && !startsNextPage) {
      int needed = space + _firstLinesHeight(layout, all: format.keepLines || format.keepWithNext);
      final List<WoNoteReference> notes = _firstReferences(item, all: format.keepLines || format.keepWithNext);
      if (format.keepWithNext && !_hasBreak(layout)) {
        // The chain of paragraphs kept with the next one, and the first
        // lines of the paragraph after it. It ends where a page begins.
        WoParagraphFormat previous = format;
        for (int i = index + 1; i < items.length; i++) {
          final _Item next = items[i];
          if (next is _TableItem) {
            needed += previous.spaceAfter +
                _tables.startHeight(next.table, 0, following: _following(items, i), pageHeight: _contentHeight);
          }
          if (next is! _ParagraphItem) break;
          if (next.format.pageBreakBefore || _beginsWithBreak(next.layout)) break;
          final bool chained = next.format.keepWithNext && !_hasBreak(next.layout);
          needed += max(previous.spaceAfter, next.format.spaceBefore) +
              _firstLinesHeight(next.layout, all: chained);
          notes.addAll(_firstReferences(next, all: chained));
          if (!chained) break;
          previous = next.format;
        }
      }
      int least = _needed(notes).least;
      if (format.keepWithNext && notes.isNotEmpty && document.formats.compatibilityMode < 15) {
        // Before Word 2013 the whole notes, if a page has space for them.
        final int full = _needed(notes).full;
        if (needed - space + full <= _contentHeight) least = full;
      }
      final bool fitsOnEmptyPage = needed - space + (least < _unlimited ? least : 0) <= _contentHeight;
      if (_y + needed + least > _bottom) {
        if (fitsOnEmptyPage) {
          _next(flowed: true);
          return _paragraph(item, items, index);
        }
      } else {
        // a footnote leaves the space for these lines
        _kept = max(_kept, _y + needed);
      }
    }
    final int own = min(space, _ownSpace(format));
    _y += space;
    _placeLines(item, index, space: own);
    // The space after is added when the next block starts, so that
    // contextual spacing can drop it.
    _previous = format;
  }

  // Places the lines of [item]; [itemIndex] is its place in the items.
  // [space]: of the paragraph, above its first line. [rest]: some are placed
  // already, it goes on with the line [line] of that.
  void _placeLines(_ParagraphItem item, int itemIndex, {int space = 0, int line = 0, _Rest? rest}) {
    final int order = rest != null ? _order - 1 : _order++;
    _split = rest != null;
    final WoParagraph paragraph = item.paragraph;
    final List<WoNoteReference> references = _footnotesOf(paragraph);
    WoParagraphLayout layout = rest?.layout ?? item.layout;
    List<WoLayoutLine> lines = layout.lines;
    // where the text of the layout begins, if it is not the whole paragraph
    int start = rest?.from ?? 0;
    final bool widows = item.format.widowControl;
    // Keep lines only where the paragraph fits on a page at all.
    final bool keepLines = item.format.keepLines && layout.height <= _contentHeight;

    // The end of the line [n] and of those that have to be on its page, if
    // it starts at [y].
    int endOf(int n, int y) {
      int end = y + lines[n].skip + lines[n].height;
      if (_staysWithNext(lines, n, widows, start)) end += lines[n + 1].height;
      return n == lines.length - 1 ? end + item.format.spaceAfter : end;
    }

    int index = line;

    // The floating objects of the text from here on by their offsets, and
    // those whose lines are not on this page.
    Map<int, WoPlacedFloat> own = <int, WoPlacedFloat>{};
    final Set<int> later = <int>{};

    // Lays the lines from [index] on out again if there are floating objects
    // beside them in the current column: [obstacles].
    void goAround(Iterable<_Obstacle> all) {
      final int above = index > 0 || start > 0 ? 0 : space;
      final List<WoObstacle> obstacles =
          _inEndnotes ? const <WoObstacle>[] : _obstaclesAt(all, _left, _y, space: above);
      if (!layout.isWrapped) {
        final int height = lines.isEmpty ? 0 : layout.height - lines[min(index, lines.length - 1)].top;
        if (_areBeside(obstacles, _width, height)) return;
      }
      start = index > 0 ? _offsetOf(lines, index, start) : start;
      if (index > 0 && references.any((WoNoteReference r) => r.isNumberedByPage)) {
        _numberByPage(paragraph, references, from: start);
      }
      layout = woLayoutDocumentParagraph(document, paragraph, _width,
          hyphenation: hyphenation, noteMarks: _pageMarks[paragraph], from: start, showRevisions: showRevisions,
          previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next,
          obstacles: obstacles, space: above);
      lines = layout.lines;
      index = 0;
    }

    // The same with the objects of the text from [index] on. Each one is
    // where the lines around those before it have it, and it stays there.
    void arrange() {
      final int from = index > 0 ? _offsetOf(lines, index, start) : start;
      final int above = from > 0 ? 0 : space;
      own = <int, WoPlacedFloat>{};
      final List<_Obstacle> all = _allObstacles.toList();
      goAround(all);
      for (final WoLayoutBox box in item.layout.floating) {
        if (box.start < from || later.contains(box.start)) continue;
        final WoPlacedFloat? early = _early[(paragraph, box.start)];
        if (early != null) {
          own[box.start] = early;
          continue;
        }
        final ({int character, int lineBottom, int lineTop, int top})? line =
            _lineOf(layout, box, _y, first: index, space: above);
        if (line == null) continue;
        WoPlacedFloat place(_Keep keep) => _placeFloat(paragraph, box, _page._box, (x: _left, width: _width),
            top: line.top, lineTop: line.lineTop, character: _left + line.character, keep: keep);
        final bool word2013 = document.formats.compatibilityMode >= 15;
        final WoPlacedFloat float = place(word2013 ? _Keep.inText : _Keep.onPage);
        // Since Word 2013 an object goes to the next page with its line if it
        // would be moved up into that line, or above it (measured).
        final bool first = line.lineTop <= _y;
        if (word2013 && float.y < line.lineBottom && line.lineBottom <= _bottom && !(first && _fresh) &&
            place(_Keep.free).y > float.y) {
          later.add(box.start);
          continue;
        }
        own[box.start] = float;
        final _Obstacle? obstacle = float._obstacle;
        if (obstacle == null) continue;
        all.add(obstacle);
        goAround(all);
      }
    }

    // Goes on with the line [index] in the current column.
    void goOn() {
      _split = index > 0 || start > 0;
      if (layout.width != _width) {
        if (index > 0) start = _offsetOf(lines, index, start);
        if (references.any((WoNoteReference r) => r.isNumberedByPage)) _numberByPage(paragraph, references, from: start);
        layout = start == 0
            ? _layoutOf(paragraph, _width)
            : woLayoutDocumentParagraph(document, paragraph, _width,
                hyphenation: hyphenation, noteMarks: _pageMarks[paragraph], from: start, showRevisions: showRevisions,
                previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next);
        index = 0;
      } else if (start == 0 && !layout.isWrapped) {
        layout = _numberedAgain(paragraph, references, layout, index);
      }
      lines = layout.lines;
      later.clear();
      arrange();
    }

    if (rest != null) {
      goOn();
    } else {
      arrange();
    }
    while (index < lines.length) {
      // How many lines fit from here, with their footnotes.
      int fit = 0;
      int y = _y;
      int notes = 0;
      List<WoNoteReference> before = const <WoNoteReference>[];
      while (index + fit < lines.length) {
        final WoLayoutLine line = lines[index + fit];
        if (later.isNotEmpty && line.boxes.any((WoLayoutBox b) => b.object != null && later.contains(b.start))) break;
        final List<WoNoteReference> own = _referencesIn(line, references);
        bool split = false;
        if (own.isEmpty) {
          if (y + line.skip + line.height + notes > _bottom && !(_startsNextPage(layout) && index + fit == 0)) break;
        } else {
          final ({int full, int least}) needed = _needed(own, before: before);
          final int end = max(endOf(index + fit, y), _kept);
          if (end + needed.full > _bottom) {
            if (y + line.skip + line.height + needed.least > _bottom) break;
            split = true;
          }
          notes = needed.full;
          before = <WoNoteReference>[...before, ...own];
        }
        y += line.skip + line.height;
        fit++;
        if (_isBreak(line.end)) break;
        if (split) {
          // only what has to stay with this line
          final int n = index + fit - 1;
          if (_staysWithNext(lines, n, widows, start) && _referencesIn(lines[n + 1], references).isEmpty) fit++;
          break;
        }
      }
      final String? lineEnd = fit > 0 ? lines[index + fit - 1].end : null;
      final bool pageBreak = _isBreak(lineEnd);
      int count = fit;
      if (!pageBreak && index + fit < lines.length && widows && !keepLines) {
        final int remaining = lines.length - index - fit;
        if (remaining == 1 && fit >= 2) count = fit - 1; // no widow
        if (index == 0 && start == 0 && count == 1 && lines.length > 1) count = 0; // no orphan
      }
      if (keepLines && index == 0 && start == 0 && fit < lines.length && !pageBreak) {
        count = 0;
      }
      if (count == 0) {
        if (_fresh && _notes.height == 0) {
          // Nothing fits on an empty page: take what fits, at least a line.
          count = fit > 0 ? fit : 1;
        } else {
          _position = (item: itemIndex, line: index, at: null, rest: index > 0 || start > 0 ? (layout: layout, from: start) : null);
          final bool begun = index > 0 || start > 0;
          if (begun) _previous = null;
          _next(flowed: true);
          if (!begun) {
            space = _ownSpace(item.format);
            _y += _spaceAbove(item.format);
          }
          goOn();
          continue;
        }
      }
      if (index + count < lines.length && own.isNotEmpty) {
        // an object whose line goes to the next page is not on this one
        final Set<int> here = <int>{
          for (final WoLayoutLine l in lines.getRange(index, index + count))
            for (final WoLayoutBox b in l.boxes)
              if (b.object != null) b.start,
        };
        final List<int> gone = <int>[
          for (final int offset in own.keys)
            if (!here.contains(offset)) offset,
        ];
        if (gone.isNotEmpty) {
          later.addAll(gone);
          arrange();
          continue;
        }
      }
      final List<(WoNoteReference, String)> ownNotes = <(WoNoteReference, String)>[];
      int end = _y;
      for (int n = 0; n < count; n++) {
        final WoLayoutLine line = lines[index + n];
        for (final WoNoteReference r in _referencesIn(line, references)) {
          ownNotes.add((r, r.isNumberedByPage ? layout.noteMarks[r.offset]! : r.noteMark));
          end = endOf(index + n, _y);
        }
        _y += line.skip;
        final WoPlacedLine placed = WoPlacedLine._(paragraph, layout, line, _left, _y, order: order);
        _target.lines.add(placed);
        if (own.isNotEmpty) {
          for (final WoLayoutBox box in line.boxes) {
            if (!own.containsKey(box.start) || !(box.object?.isFloating ?? false) || box.isDeleted) continue;
            _addFloat(own[box.start]!._withBox(box), order);
          }
        }
        _y += line.height;
      }
      _placedEnd = _y;
      if (ownNotes.isNotEmpty) _addNotes(ownNotes, max(max(end, _y), _kept));
      index += count;
      if (index < lines.length) {
        _position = (item: itemIndex, line: index, at: null, rest: index > 0 || start > 0 ? (layout: layout, from: start) : null);
        _previous = null;
        final bool broken = count == fit && pageBreak;
        if (broken && lineEnd == 'page') {
          _newPage(flowed: false);
        } else {
          final bool samePage = _column + 1 < _columns.length;
          _next(flowed: !broken);
          if (broken && samePage) _broken = true;
        }
        goOn();
      } else if (pageBreak) {
        // A page break at the end of the paragraph.
        _pendingBreak = true;
      }
    }
  }

  // Whether widow control keeps the line [n] on a page with the next one
  // ([start]: where in the paragraph the lines begin).
  static bool _staysWithNext(List<WoLayoutLine> lines, int n, bool widows, int start) =>
      widows && lines.length > 1 && (n == 0 && start == 0 || n == lines.length - 2) && !_isBreak(lines[n].end);

  // The layout of [paragraph] with the numbers of notes on a new page that
  // begins with its line [index]; [layout] if they stay or the lines would
  // be others.
  WoParagraphLayout _numberedAgain(
      WoParagraph paragraph, List<WoNoteReference> references, WoParagraphLayout layout, int index) {
    if (!references.any((WoNoteReference r) => r.isNumberedByPage)) return layout;
    final int from = _startOf(layout.lines[index]);
    _numberByPage(paragraph, references, from: from);
    final WoParagraphLayout result = _layoutOf(paragraph, layout.width);
    return index < result.lines.length && _startOf(result.lines[index]) == from ? result : layout;
  }

  // Where the line [index] begins in the text; [start]: where the lines do.
  static int _offsetOf(List<WoLayoutLine> lines, int index, int start) {
    int offset = start;
    for (int i = 0; i < index; i++) {
      for (final WoLayoutBox b in lines[i].boxes) {
        offset = max(offset, b.start + b.length);
      }
      if (lines[i].end == 'break' || _isBreak(lines[i].end)) offset++;
    }
    return offset;
  }

  static int _startOf(WoLayoutLine line) =>
      line.boxes.where((WoLayoutBox b) => b.length > 0).firstOrNull?.start ?? line.boxes.firstOrNull?.start ?? 0;

  // ------------------------------------------------------------- tables

  // What the paragraph after the item [index] needs on the page of a table
  // whose last row is kept with it.
  int _following(_Items items, int index) {
    final _Item? next = index + 1 < items.length ? items[index + 1] : null;
    if (next is! _ParagraphItem) return 0;
    return next.format.spaceBefore + _firstLinesHeight(next.layout, all: next.format.keepWithNext);
  }

  // The footnotes with references in [part] of a table, in the order of the
  // document. Header rows that are repeated do not bring theirs again.
  List<(WoNoteReference, String)> _referencesOf(_Part part) {
    final List<(int, WoNoteReference, String)> result = <(int, WoNoteReference, String)>[];
    for (final _PartLine l in part.lines) {
      if (l.repeated) continue;
      final List<WoNoteReference> references = _footnotesOf(l.block.paragraph);
      for (final WoNoteReference r in _referencesIn(l.line, references)) {
        result.add((l.block.order, r, r.isNumberedByPage ? l.block.layout.noteMarks[r.offset]! : r.noteMark));
      }
    }
    result.sort(((int, WoNoteReference, String) a, (int, WoNoteReference, String) b) =>
        a.$1 != b.$1 ? a.$1 - b.$1 : a.$2.offset - b.$2.offset);
    return <(WoNoteReference, String)>[for (final (int _, WoNoteReference r, String mark) in result) (r, mark)];
  }

  // Cuts off what fits on the page together with its footnotes: all of
  // them, or at least the start of those of the last line.
  (_TableCut, List<(WoNoteReference, String)>) _cutWithNotes(_TableCut Function(int available) cut, int available) {
    _TableCut result = cut(available);
    List<(WoNoteReference, String)> references = _referencesOf(result.part);
    (_TableCut, List<(WoNoteReference, String)>)? split;
    while (references.isNotEmpty) {
      if (split != null && references.length < split.$2.length) return split;
      final ({int full, int least}) needed =
          _needed(<WoNoteReference>[for (final (WoNoteReference r, String _) in references) r]);
      if (result.part.height + needed.full <= available) return (result, references);
      if (result.part.height + needed.least <= available) split = (result, references);
      // one line less
      final _TableCut less = cut(result.part.height - 1);
      if (less.part.height >= result.part.height) break;
      result = less;
      references = _referencesOf(result.part);
    }
    return split ?? (result, references);
  }

  // Moves down to where the next [row] of [table] is not in the way of a
  // floating object.
  void _goBelowObstacles(_Table table, _Row row) {
    if (row.cells.isEmpty) return;
    final int left = _left + table.left + row.cells.first.x;
    final int right = _left + table.left + row.cells.last.x + row.cells.last.width;
    for (bool moved = true; moved;) {
      moved = false;
      for (final _Obstacle o in _allObstacles) {
        if (o.right <= left || o.left >= right || o.bottom <= _y || o.top >= _y + max(1, row.height)) continue;
        // (not where that leaves no space on the page)
        if (o.bottom >= _bottom) continue;
        _y = o.bottom;
        moved = true;
      }
    }
  }

  // Places [table], the item [index]; [from]: where it goes on.
  void _table(_Table table, _Items items, int index, {_TableAt? from}) {
    _split = false;
    if (from == null) {
      if (!_columnIsEmpty || _column == 0) _y += _previous?.spaceAfter ?? 0;
      _previous = null;
      if (table.rows.isEmpty) return;
      _order = _tables.number(table, _order);
    }
    final int following = table.rows.last.keepWithNext ? _following(items, index) : 0;

    _TableAt at = from ?? _TableAt.start;
    while (true) {
      _position = (item: index, line: 0, at: identical(at, _TableAt.start) ? null : (table: table, at: at), rest: null);
      final bool fresh = _fresh;
      final bool top = _columnIsEmpty;
      if (!_inEndnotes) _goBelowObstacles(table, table.rows[min(at.row, table.rows.length - 1)]);
      (_TableCut, List<(WoNoteReference, String)>) cut(bool header) => _cutWithNotes(
          (int available) => _tables.cut(table, at, available,
              fresh: fresh, header: header, following: following, pageHeight: _contentHeight),
          _bottom - _y);
      final bool header = top && table.headers > 0 && at.row >= table.headers;
      _TableCut result;
      List<(WoNoteReference, String)> references;
      (result, references) = cut(header);
      // no header where it leaves no space for the row
      if (header && result.part.isEmpty) (result, references) = cut(false);
      if (fresh && _notes.height > 0 && result.part.height > _bottom - _y) {
        // the notes from the page before leave no space
        _next(flowed: true);
        continue;
      }
      _target._addPart(result.part, _left + table.left, _y);
      _y += result.part.height;
      if (!result.part.isEmpty) _placedEnd = _y;
      _addNotes(references, max(_y, _kept));
      if (result.done) break;
      at = result.at;
      _position = (item: index, line: 0, at: identical(at, _TableAt.start) ? null : (table: table, at: at), rest: null);
      _next(flowed: true);
    }
  }
}
