// Distribution of paragraphs and tables over pages.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';

import 'paragraph_layout.dart';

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

/// One page.
class WoPage {
  WoPage._(this.number, this.section, this.width, this.height, this.marginTop, this.marginBottom);

  /// The page number, from 1.
  final int number;

  /// The section that started the page (its size and margins).
  final WoSectionProperties section;

  /// Width of the page in twips.
  final int width;

  /// Height of the page in twips.
  final int height;

  /// Top of the text area.
  final int marginTop;

  /// Distance of the bottom of the text area from the bottom edge.
  final int marginBottom;

  /// The lines on the page, top to bottom (table cells left to right).
  final List<WoPlacedLine> lines = <WoPlacedLine>[];

  /// The table cells on the page.
  final List<WoPlacedCell> cells = <WoPlacedCell>[];

  /// Whether nothing has been placed on the page yet.
  bool get isEmpty => lines.isEmpty && cells.isEmpty;
}

/// The result of [woLayoutDocument]: the pages of the body.
class WoDocumentLayout {
  WoDocumentLayout._(this.pages);

  /// The pages, at least one.
  final List<WoPage> pages;

  /// A text form for tests and comparisons: per page its number and size,
  /// then per line its top, left edge, height and text; with [boxes] also
  /// the baseline and every box as `x+width`, so that a change of a single
  /// width shows, and the table cells (background: borders at the top, left,
  /// bottom and right).
  String describe({bool boxes = false}) {
    final StringBuffer out = StringBuffer();
    for (final WoPage page in pages) {
      out.writeln('page ${page.number} ${page.width}x${page.height}');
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
      if (!boxes) continue;
      for (final WoPlacedCell cell in page.cells) {
        String edge(WoBorder? b) => woBorderVisible(b) ? '${b!.style} ${b.size} ${b.color ?? 'auto'}' : '-';
        out.writeln('  cell ${cell.x} ${cell.y} ${cell.width}x${cell.height} ${cell.shading ?? 'none'}: '
            '${edge(cell.borders.top)}, ${edge(cell.borders.left)}, '
            '${edge(cell.borders.bottom)}, ${edge(cell.borders.right)}');
      }
    }
    return out.toString();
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
///   once, page size and bottom margin with the next page).
/// - Between paragraphs Word takes the larger of the space after the
///   first and the space before the second, not their sum (measured in
///   Word, in all compatibility modes); contextual spacing drops them between
///   paragraphs of the same style. The space before is dropped at the
///   top of a page that the text flowed onto, kept after a page or
///   section break.
/// - A line fits if its bottom is not below the text area; a page gets at
///   least one line. Widow control keeps at least two lines of a
///   paragraph on each page; keep lines keeps a paragraph on one page;
///   keep with next keeps the last line of a paragraph on the page of the
///   first lines of the next one; page break before starts a new page;
///   a page break in the text (`\f`) too. All keeps are dropped where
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
/// Not yet: headers and footers (the text area starts at the top margin),
/// text columns, footnotes, floating objects.
WoDocumentLayout woLayoutDocument(WoDocument document, {WoHyphenation? hyphenation}) {
  final WoLayoutJob job = WoLayoutJob(document, hyphenation: hyphenation);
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
/// before it are complete.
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
  /// the paragraphs not in [changed] (see above).
  WoLayoutJob(this.document,
      {WoHyphenation? hyphenation, WoLayoutJob? reuse, Iterable<WoParagraph> changed = const <WoParagraph>[]})
      : _paginator = _Paginator(document, hyphenation,
            reuse: reuse == null
                ? null
                : (Map<(WoParagraph, int), WoParagraphLayout>.of(reuse._paginator._layouts)
                  ..removeWhere(((WoParagraph, int) key, WoParagraphLayout _) => changed.contains(key.$1))));

  /// The document laid out.
  final WoDocument document;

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
        if (_section + 1 >= sections.length) {
          _done = true;
          break;
        }
        _section++;
        _paginator.startSection(sections[_section].properties, first: _section == 0);
        _items = _paginator.items(sections[_section].blocks, sectionBreak: _section + 1 < sections.length);
        _index = 0;
        continue;
      }
      _paginator.place(items, _index);
      _index++;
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
List<WoBlock> _flatBlocks(List<WoBlock> blocks) => <WoBlock>[
      for (final WoBlock block in blocks)
        ...switch (block) {
          WoParagraph() || WoTable() => <WoBlock>[block],
          WoContentControl() => _flatBlocks(block.content.blocks),
          WoOtherBlock() => const <WoBlock>[],
        },
    ];

// The items of a section, made when first used: keep with next looks at
// the paragraphs after the current one.
class _Items {
  _Items(this._blocks, this._make, {required this.sectionBreak}) : _made = List<_Item?>.filled(_blocks.length, null);

  final List<WoBlock> _blocks;
  final _Item Function(WoBlock) _make;
  final List<_Item?> _made;

  // Whether the last paragraph holds a section break.
  final bool sectionBreak;

  int get length => _blocks.length;

  _Item operator [](int index) => _made[index] ??= _make(_blocks[index]);
}

// ------------------------------------------------------------- paginator

class _Paginator {
  _Paginator(this.document, this.hyphenation, {Map<(WoParagraph, int), WoParagraphLayout>? reuse}) : _reuse = reuse;

  final WoDocument document;
  final WoHyphenation? hyphenation;
  final List<WoPage> pages = <WoPage>[];

  // The paragraph layouts made or taken over so far, by paragraph and
  // width, and those of the job before that may be taken over.
  final Map<(WoParagraph, int), WoParagraphLayout> _layouts = <(WoParagraph, int), WoParagraphLayout>{};
  final Map<(WoParagraph, int), WoParagraphLayout>? _reuse;

  WoParagraphLayout _layoutOf(WoParagraph paragraph, int width, {bool inTable = false}) {
    final (WoParagraph, int) key = (paragraph, width);
    final WoParagraphLayout? old = _reuse?[key];
    // a paragraph whose list label changed (a number before it was added
    // or removed) is laid out again
    return _layouts[key] ??= old != null && old.label == document.listLabel(paragraph)?.text
        ? old
        : woLayoutDocumentParagraph(document, paragraph, width, hyphenation: hyphenation, inTable: inTable);
  }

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

  // The paragraph before, for the space between paragraphs.
  WoParagraphFormat? _previous;

  int get _bottom => _page.height - _page.marginBottom;

  void startSection(WoSectionProperties section, {required bool first}) {
    _section = section;
    final int pageWidth = section.pageWidth ?? _defaultPageWidth;
    _left = (section.marginLeft ?? _defaultMargin).abs();
    _width = pageWidth - _left - (section.marginRight ?? _defaultMargin).abs();
    if (first) {
      _newPage(flowed: false);
      return;
    }
    switch (section.startType) {
      case 'continuous' || 'nextColumn':
        break;
      case 'oddPage':
        _newPage(flowed: false);
        if (_page.number.isEven) _newPage(flowed: false);
      case 'evenPage':
        _newPage(flowed: false);
        if (_page.number.isOdd) _newPage(flowed: false);
      default:
        _newPage(flowed: false);
    }
  }

  void _newPage({required bool flowed}) {
    final WoSectionProperties s = _section;
    _page = WoPage._(
      pages.length + 1,
      s,
      s.pageWidth ?? _defaultPageWidth,
      s.pageHeight ?? _defaultPageHeight,
      (s.marginTop ?? _defaultMargin).abs(),
      (s.marginBottom ?? _defaultMargin).abs(),
    );
    pages.add(_page);
    _y = _page.marginTop;
    _flowed = flowed;
  }

  // ------------------------------------------------------------ blocks

  // The paragraphs and tables of [blocks], laid out when first needed
  // (with the width of the current section).
  _Items items(List<WoBlock> blocks, {required bool sectionBreak}) {
    final int width = _width;
    return _Items(_flatBlocks(blocks), (WoBlock block) => switch (block) {
          final WoParagraph p =>
            _ParagraphItem(p, _layoutOf(p, width)),
          final WoTable t => _TableItem(_tables.measure(t, width)),
          _ => throw StateError('not a paragraph or table'),
        }, sectionBreak: sectionBreak);
  }

  // Places the item [index] of [items].
  void place(_Items items, int index) {
    switch (items[index]) {
      case final _ParagraphItem p:
        _paragraph(p, items, index);
      case final _TableItem t:
        _table(t.table, items, index);
    }
  }

  // Space between the previous paragraph and [format].
  ({int after, int before}) _spacing(WoParagraphFormat format) {
    final WoParagraphFormat? previous = _previous;
    final bool sameStyle = previous != null && previous.styleId == format.styleId;
    final int after = previous == null || (previous.contextualSpacing && sameStyle) ? 0 : previous.spaceAfter;
    final int before = format.contextualSpacing && sameStyle ? 0 : format.spaceBefore;
    return (after: after, before: before);
  }

  int get _contentHeight => _page.height - _page.marginBottom - _page.marginTop;

  // The lines a paragraph needs on one page, with widow control: all of
  // them if it may not be split, else the first one or two.
  int _firstLinesHeight(WoParagraphLayout layout, {required bool all}) {
    final List<WoLayoutLine> lines = layout.lines;
    if ((all || layout.format.keepLines) && layout.height <= _contentHeight) return layout.height;
    final int count = layout.format.widowControl && lines.length >= 2 ? 2 : 1;
    if (count >= lines.length) return layout.height;
    return lines[count - 1].top + lines[count - 1].height;
  }

  void _paragraph(_ParagraphItem item, _Items items, int index) {
    final WoParagraphFormat format = item.format;
    final WoParagraphLayout layout = item.layout;
    if (format.pageBreakBefore && !_page.isEmpty) {
      _newPage(flowed: false);
    }
    final ({int after, int before}) spacing = _spacing(format);
    // At the top of a page the space after the paragraph before is gone,
    // and the space before too if the text flowed onto the page.
    int space = _page.isEmpty ? (_flowed ? 0 : spacing.before) : max(spacing.after, spacing.before);

    // An empty paragraph with a section break does not start a new page.
    if (items.sectionBreak && index == items.length - 1 && !_page.isEmpty &&
        layout.lines.length == 1 && layout.lines.first.boxes.isEmpty && _y + space + layout.height > _bottom) {
      _page.lines.add(WoPlacedLine._(item.paragraph, layout, layout.lines.first, _left, _bottom - layout.height,
          order: _order++));
      _y = _bottom;
      _previous = format;
      return;
    }

    // Keep lines and keep with next: what has to fit on this page.
    if (!_page.isEmpty) {
      int needed = space + _firstLinesHeight(layout, all: format.keepLines || format.keepWithNext);
      if (format.keepWithNext) {
        // The chain of paragraphs kept with the next one, and the first
        // lines of the paragraph after it.
        WoParagraphFormat previous = format;
        for (int i = index + 1; i < items.length; i++) {
          final _Item next = items[i];
          if (next is _TableItem) {
            needed += previous.spaceAfter +
                _tables.startHeight(next.table, 0, following: _following(items, i), pageHeight: _contentHeight);
          }
          if (next is! _ParagraphItem) break;
          final bool chained = next.format.keepWithNext;
          needed += max(previous.spaceAfter, next.format.spaceBefore) +
              _firstLinesHeight(next.layout, all: chained);
          if (!chained) break;
          previous = next.format;
        }
      }
      final bool fitsOnEmptyPage = needed - space <= _contentHeight;
      if (_y + needed > _bottom && fitsOnEmptyPage) {
        _newPage(flowed: true);
        space = 0;
      }
    }
    _y += space;
    _placeLines(item);
    // The space after is added when the next block starts, so that
    // contextual spacing can drop it.
    _previous = format;
  }

  void _placeLines(_ParagraphItem item) {
    final int order = _order++;
    final List<WoLayoutLine> lines = item.layout.lines;
    final bool widows = item.format.widowControl;
    // Keep lines only where the paragraph fits on a page at all.
    final bool keepLines = item.format.keepLines && item.layout.height <= _contentHeight;
    int index = 0;
    while (index < lines.length) {
      // How many lines fit from here.
      int fit = 0;
      int y = _y;
      while (index + fit < lines.length && y + lines[index + fit].height <= _bottom) {
        y += lines[index + fit].height;
        fit++;
        if (lines[index + fit - 1].end == 'page') break;
      }
      final bool pageBreak = fit > 0 && lines[index + fit - 1].end == 'page';
      int count = fit;
      if (!pageBreak && index + fit < lines.length && widows && !keepLines) {
        final int remaining = lines.length - index - fit;
        if (remaining == 1 && fit >= 2) count = fit - 1; // no widow
        if (index == 0 && count == 1 && lines.length > 1) count = 0; // no orphan
      }
      if (keepLines && index == 0 && fit < lines.length && !pageBreak) {
        count = 0;
      }
      if (count == 0) {
        if (_page.isEmpty) {
          // Nothing fits on an empty page: take what fits, at least a line.
          count = fit > 0 ? fit : 1;
        } else {
          _newPage(flowed: true);
          continue;
        }
      }
      for (int n = 0; n < count; n++) {
        final WoLayoutLine line = lines[index + n];
        _page.lines.add(WoPlacedLine._(item.paragraph, item.layout, line, _left, _y, order: order));
        _y += line.height;
      }
      index += count;
      if (index < lines.length) {
        _newPage(flowed: !(count == fit && pageBreak));
      } else if (pageBreak) {
        // A page break at the end of the paragraph.
        _newPage(flowed: false);
      }
    }
  }

  // ------------------------------------------------------------- tables

  // What the paragraph after the item [index] needs on the page of a table
  // whose last row is kept with it.
  int _following(_Items items, int index) {
    final _Item? next = index + 1 < items.length ? items[index + 1] : null;
    if (next is! _ParagraphItem) return 0;
    return next.format.spaceBefore + _firstLinesHeight(next.layout, all: next.format.keepWithNext);
  }

  void _table(_Table table, _Items items, int index) {
    _y += _previous?.spaceAfter ?? 0;
    _previous = null;
    if (table.rows.isEmpty) return;
    _order = _tables.number(table, _order);
    final int following = table.rows.last.keepWithNext ? _following(items, index) : 0;

    _TableAt at = _TableAt.start;
    while (true) {
      final bool fresh = _page.isEmpty;
      _TableCut cut(bool header) => _tables.cut(table, at, _bottom - _y,
          fresh: fresh, header: header, following: following, pageHeight: _contentHeight);
      final bool header = fresh && table.headers > 0 && at.row >= table.headers;
      _TableCut result = cut(header);
      // no header where it leaves no space for the row
      if (header && result.part.isEmpty) result = cut(false);
      _addPart(result.part, _left + table.left);
      if (result.done) break;
      at = result.at;
      _newPage(flowed: true);
    }
  }

  // Puts [part] of a table on the page.
  void _addPart(_Part part, int left) {
    for (final _PartCell c in part.cells) {
      _page.cells.add((
        cell: c.cell.cell,
        x: left + c.x,
        y: _y + c.top,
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
      _page.lines.add(WoPlacedLine._(l.block.paragraph, l.block.layout, l.line, left + l.x, _y + l.y,
          cellShading: l.shading, clipped: l.clipped, order: l.block.order, repeated: l.repeated));
    }
    _y += part.height;
  }
}
