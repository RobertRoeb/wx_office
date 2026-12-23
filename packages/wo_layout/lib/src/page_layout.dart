// Distribution of paragraphs and tables over pages.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';

import 'paragraph_layout.dart';

/// A line placed on a page. Draw a box of it at
/// (`x + box.x`, `y + line.baseline - box.baselineShift`), in twips from
/// the top left corner of the page.
class WoPlacedLine {
  WoPlacedLine._(this.paragraph, this.layout, this.line, this.x, this.y, {this.cellShading, this.clipped = false});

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
}

/// A table cell placed on a page, in twips from the top left corner of the
/// page, with the borders it draws, centred on its edges, and its
/// background (`RRGGBB` or null), see [WoTableFormats.cellFormat]. Where two
/// cells have different borders for the edge between them, the wider one is
/// to be drawn over the other. Of vertically merged cells every one is
/// placed, without the borders between them.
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
/// - Tables: rows one after another, a row is not split; cell widths from
///   the table grid; borders, cell margins, indent, alignment, row heights,
///   vertical alignment and vertical merges as in Word. The table starts at
///   the left margin in documents of Word 2013 and later, before that its
///   text does.
///
/// Not yet: headers and footers (the text area starts at the top margin),
/// text columns, footnotes, floating objects, splitting table rows,
/// nested tables (their text only).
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
        _items = _paginator.items(sections[_section].blocks);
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

  final WoTable table;
}

// The items of a section, made when first used: keep with next looks at
// the paragraphs after the current one.
class _Items {
  _Items(this._blocks, this._make) : _made = List<_Item?>.filled(_blocks.length, null);

  final List<WoBlock> _blocks;
  final _Item Function(WoBlock) _make;
  final List<_Item?> _made;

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

  WoParagraphLayout _layoutOf(WoParagraph paragraph, int width) {
    final (WoParagraph, int) key = (paragraph, width);
    final WoParagraphLayout? old = _reuse?[key];
    // a paragraph whose list label changed (a number before it was added
    // or removed) is laid out again
    return _layouts[key] ??= old != null && old.label == document.listLabel(paragraph)?.text
        ? old
        : woLayoutDocumentParagraph(document, paragraph, width, hyphenation: hyphenation);
  }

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
  _Items items(List<WoBlock> blocks) {
    final List<WoBlock> flat = <WoBlock>[];
    void add(List<WoBlock> blocks) {
      for (final WoBlock block in blocks) {
        switch (block) {
          case WoParagraph() || WoTable():
            flat.add(block);
          case WoContentControl():
            add(block.content.blocks);
          case WoOtherBlock():
            break;
        }
      }
    }

    add(blocks);
    final int width = _width;
    return _Items(flat, (WoBlock block) => switch (block) {
          final WoParagraph p =>
            _ParagraphItem(p, _layoutOf(p, width)),
          final WoTable t => _TableItem(t),
          _ => throw StateError('not a paragraph or table'),
        });
  }

  // Places the item [index] of [items].
  void place(_Items items, int index) {
    switch (items[index]) {
      case final _ParagraphItem p:
        _paragraph(p, items, index);
      case final _TableItem t:
        _table(t);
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

    // Keep lines and keep with next: what has to fit on this page.
    if (!_page.isEmpty) {
      int needed = space + _firstLinesHeight(layout, all: format.keepLines || format.keepWithNext);
      if (format.keepWithNext) {
        // The chain of paragraphs kept with the next one, and the first
        // lines of the paragraph after it.
        WoParagraphFormat previous = format;
        for (int i = index + 1; i < items.length; i++) {
          final _Item next = items[i];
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
        _page.lines.add(WoPlacedLine._(item.paragraph, item.layout, line, _left, _y));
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

  // Rows are measured first, then placed: a border between two rows takes
  // the width of the wider one of both. All rules here are measured in PDFs
  // of Word.
  void _table(_TableItem item) {
    final WoTable table = item.table;
    final WoParagraphFormat? before = _previous;
    if (before != null) _y += before.spaceAfter;
    _previous = null;
    final List<_Row> rows = _measureRows(table);
    if (rows.isEmpty) return;
    final int left = _tableLeft(table, rows);

    for (int r = 0; r < rows.length; r++) {
      final _Row row = rows[r];
      if (_y + row.border + row.height > _bottom && !_page.isEmpty) _newPage(flowed: true);
      // Borders are centred on the edges of the placed cells.
      final int top = _y + row.border ~/ 2;
      final int below = r + 1 < rows.length ? rows[r + 1].border : row.borderBelow;
      final int bottom = _y + row.border + row.height + below ~/ 2;
      final int content = _y + row.border;
      for (final _Cell c in row.cells) {
        final WoBorders b = c.format.borders;
        _page.cells.add((
          cell: c.cell,
          x: left + c.x,
          y: top,
          width: c.width,
          height: bottom - top,
          borders: (
            top: c.continues ? null : b.top,
            bottom: c.continued ? null : b.bottom,
            left: b.left,
            right: b.right,
            insideH: null,
            insideV: null,
          ),
          shading: c.format.shading,
        ));
        // The space for the text of merged cells: down to the last of them.
        int available = row.height;
        for (int k = r; k + 1 < rows.length && (_cellAt(rows[k], c)?.continued ?? false); k++) {
          available += rows[k + 1].border + rows[k + 1].height;
        }
        final int free = max(0, available - row.marginTop - c.height - row.marginBottom);
        final int shift = switch (c.format.verticalAlignment) {
          'center' => free ~/ 2,
          'bottom' => free,
          _ => 0,
        };
        for (final (WoParagraph paragraph, WoParagraphLayout layout, int y) in c.lines) {
          for (final WoLayoutLine line in layout.lines) {
            final int lineTop = row.marginTop + shift + y + line.top;
            _page.lines.add(WoPlacedLine._(paragraph, layout, line, left + c.x + c.format.marginLeft, content + lineTop,
                cellShading: c.format.shading, clipped: row.exact && lineTop + line.baseline > available));
          }
        }
      }
      _y += row.border + row.height;
    }
    _y += rows.last.borderBelow;
  }

  // The left edge of the first grid column (the middle of its border).
  int _tableLeft(WoTable table, List<_Row> rows) {
    final WoTableFormat format = document.formats.tableFormat(table);
    final _Cell? first = rows.first.cells.firstOrNull;
    final int border = first == null ? 0 : _borderWidth(first.format.borders.left);
    int width = 0;
    for (final _Row row in rows) {
      final _Cell? last = row.cells.lastOrNull;
      if (last != null) width = max(width, last.x + last.width);
    }
    // Since Word 2013 the border of a table starts at the margin of the
    // page, before that the text in the table.
    final bool atMargin = document.formats.compatibilityMode >= 15;
    return switch (format.alignment) {
      'center' => _left + (_width - width) ~/ 2,
      'right' => _left + _width - width + (atMargin ? -(border ~/ 2) : first?.format.marginRight ?? 0),
      _ => _left + format.indent + (atMargin ? border ~/ 2 : -(first?.format.marginLeft ?? 0)),
    };
  }

  // The rows of [table] with their cells laid out.
  List<_Row> _measureRows(WoTable table) {
    final List<int> grid = table.gridColumns;
    final List<_Row> rows = <_Row>[];
    for (final WoTableRow row in table.rows) {
      final _Row result = _Row();
      int column = row.gridBefore;
      int x = 0;
      for (int c = 0; c < column && c < grid.length; c++) {
        x += grid[c];
      }
      for (final WoTableCell cell in row.cells) {
        int width = 0;
        for (int c = column; c < column + cell.gridSpan && c < grid.length; c++) {
          width += grid[c];
        }
        if (width == 0) width = cell.width ?? 0;
        final WoCellFormat format = document.formats.cellFormat(cell);
        final _Cell measured = _Cell(cell, format, column, x, width);
        result.cells.add(measured);
        result.marginTop = max(result.marginTop, format.marginTop);
        result.marginBottom = max(result.marginBottom, format.marginBottom);
        final _Cell? above = rows.isEmpty || cell.verticalMerge != 'continue' ? null : _cellAt(rows.last, measured);
        if (above != null && above.cell.verticalMerge != null) {
          measured.continues = true;
          above.continued = true;
        } else {
          _layoutCell(measured);
        }
        column += cell.gridSpan;
        x += width;
      }
      // The border above the row: also that of the row before.
      result.border = <int>[
        0,
        for (final _Cell c in result.cells)
          if (!c.continues) _borderWidth(c.format.borders.top),
        if (rows.isNotEmpty)
          for (final _Cell c in rows.last.cells)
            if (!c.continued) _borderWidth(c.format.borders.bottom),
      ].reduce(max);
      final int? fixed = row.height;
      if (fixed != null && row.exactHeight) {
        // an exact height includes the border, a least height does not
        result.height = max(0, fixed - result.border);
        result.exact = true;
      } else {
        result.height = fixed ?? 0;
      }
      rows.add(result);
    }

    for (int r = 0; r < rows.length; r++) {
      final _Row row = rows[r];
      if (row.exact) continue;
      for (final _Cell cell in row.cells) {
        if (cell.continued) continue;
        // The text of a merged cell starts in the first of its rows and
        // makes the last one higher if there is not enough space.
        _Cell first = cell;
        int above = 0;
        int marginTop = row.marginTop;
        for (int k = r; first.continues; k--) {
          first = _cellAt(rows[k - 1], first)!;
          above += rows[k - 1].height + rows[k].border;
          marginTop = rows[k - 1].marginTop;
        }
        row.height = max(row.height, marginTop + first.height + row.marginBottom - above);
      }
    }
    if (rows.isNotEmpty) {
      rows.last.borderBelow =
          <int>[0, for (final _Cell c in rows.last.cells) _borderWidth(c.format.borders.bottom)].reduce(max);
    }
    return rows;
  }

  // The cell of [row] in the same grid column as [cell].
  static _Cell? _cellAt(_Row row, _Cell cell) {
    for (final _Cell c in row.cells) {
      if (c.column == cell.column) return c;
    }
    return null;
  }

  // The width of a border in twips, 0 for none.
  static int _borderWidth(WoBorder? border) {
    if (!woBorderVisible(border)) return 0;
    final int line = (border!.size * 5 + 1) ~/ 2;
    // two lines with a space of the same width between them
    return border.style == 'double' ? 3 * line : line;
  }

  void _layoutCell(_Cell c) {
    int y = 0;
    WoParagraphFormat? previous;
    final int width = c.width - c.format.marginLeft - c.format.marginRight;
    for (final WoParagraph paragraph in c.cell.paragraphs) {
      final WoParagraphLayout layout = _layoutOf(paragraph, width);
      final WoParagraphFormat format = layout.format;
      final bool sameStyle = previous != null && previous.styleId == format.styleId;
      y += max(previous != null && !(previous.contextualSpacing && sameStyle) ? previous.spaceAfter : 0,
          format.contextualSpacing && sameStyle ? 0 : format.spaceBefore);
      c.lines.add((paragraph, layout, y));
      y += layout.height;
      previous = format;
    }
    if (previous != null) y += previous.spaceAfter;
    c.height = y;
  }
}

// A row of a table, measured.
class _Row {
  final List<_Cell> cells = <_Cell>[];

  // The border above the row, and for the last row the one below it.
  int border = 0;
  int borderBelow = 0;

  // The height between the borders.
  int height = 0;
  bool exact = false;

  // The widest margins of all cells: the texts of a row start at the same
  // height.
  int marginTop = 0;
  int marginBottom = 0;
}

// A table cell, measured.
class _Cell {
  _Cell(this.cell, this.format, this.column, this.x, this.width);

  final WoTableCell cell;
  final WoCellFormat format;

  // The first grid column, its left edge in the table and the width.
  final int column;
  final int x;
  final int width;

  // The paragraphs with their top in the cell (without its margin), and
  // the height of all.
  final List<(WoParagraph, WoParagraphLayout, int)> lines = <(WoParagraph, WoParagraphLayout, int)>[];
  int height = 0;

  // Vertically merged with the cell above, with the cell below.
  bool continues = false;
  bool continued = false;
}
