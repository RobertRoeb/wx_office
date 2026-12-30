// Tables: measured as a whole first, then cut into the parts that fit on
// the pages. A cell may hold tables again; they are cut the same way.
//
// All rules here are measured in PDFs of Word. "Modern" are documents in
// compatibility mode 15 (Word 2013 and later).

part of 'page_layout.dart';

// More than any page, for content that is not cut (written out: shifts have
// 32 bits on the web).
const int _unlimited = 1000000000000;

// ---------------------------------------------------------- measured table

class _Table {
  _Table(this.rows, this.headers, this.left);

  final List<_Row> rows;

  // The number of header rows at the start, repeated on every page.
  final int headers;

  // Left edge of the first grid column in the text area.
  final int left;

  int get height => rows.fold(rows.isEmpty ? 0 : rows.last.breakBelow, (int sum, _Row r) => sum + r.border + r.height);
}

class _Row {
  final List<_Cell> cells = <_Cell>[];

  // The border above the row where the row before stands above it.
  int border = 0;

  // The borders above and below the row at the start and the end of a page
  // (and of the table).
  int breakAbove = 0;
  int breakBelow = 0;

  // The height between the borders, if the row is not cut.
  int height = 0;

  // The height given in the document (0: none); an exact one includes the
  // border above.
  int fixed = 0;
  bool exact = false;

  bool cantSplit = false;

  // Keep the row on the page of the next one; start it on a new page. Both
  // come from the first paragraph of its first cell only.
  bool keepWithNext = false;
  bool pageBreakBefore = false;

  // The widest margins of all cells: the texts of a row start at the same
  // height.
  int marginTop = 0;
  int marginBottom = 0;
}

class _Cell {
  _Cell(this.cell, this.format, this.column, this.x, this.width);

  final WoTableCell cell;
  final WoCellFormat format;

  // The first grid column, its left edge in the table and the width.
  final int column;
  final int x;
  final int width;

  final List<_CellBlock> blocks = <_CellBlock>[];

  // The height of all blocks.
  int height = 0;

  // Vertically merged with the cell above, with the cell below; the first
  // cell of the merged ones holds the text.
  bool continues = false;
  bool continued = false;
  late _Cell first = this;
}

sealed class _CellBlock {
  // The space before and after; between two blocks the larger one counts.
  int before = 0;
  int after = 0;
}

class _CellParagraph extends _CellBlock {
  _CellParagraph(this.paragraph, this.layout);

  final WoParagraph paragraph;
  final WoParagraphLayout layout;

  // The empty paragraph that has to follow a table at the end of a cell
  // takes no space.
  bool hidden = false;

  // The place of the paragraph in the document.
  int order = 0;
}

class _CellTable extends _CellBlock {
  _CellTable(this.table);

  final _Table table;
}

// The floating objects attached to the text of a layout in a cell, by their
// offsets: their places from the left edge of the text and the top of the
// first line, the bottom of those with text around them, and these for the
// next paragraphs, from the left edge of the cell and the top of its text.
typedef _CellObjects = ({Map<int, ({int x, int y})> places, Map<int, int> bottoms, List<WoObstacle> obstacles});

final Expando<_CellObjects> _objectsInCell = Expando<_CellObjects>();

// The place in a cell of the paragraph that is laid out, for the floating
// objects in it.
class _InCell {
  _InCell(this.marginLeft, this.marginRight);

  final int marginLeft;
  final int marginRight;

  // The floating objects so far, from the left edge of the cell and the top
  // of its text.
  final List<WoObstacle> obstacles = <WoObstacle>[];

  // The bottom of the blocks so far, and the format of the last paragraph.
  int _bottom = 0;
  WoParagraphFormat? _previous;

  ({int after, int before}) _spacing(WoParagraphFormat format) {
    final WoParagraphFormat? previous = _previous;
    final bool same = previous != null && previous.styleId == format.styleId;
    return (
      after: previous == null || same && previous.contextualSpacing ? 0 : previous.spaceAfter,
      before: same && format.contextualSpacing ? 0 : format.spaceBefore,
    );
  }

  // The top of the text of the next paragraph, and the space above it that is
  // its own.
  ({int y, int space}) place(WoParagraphFormat format) {
    final ({int after, int before}) spacing = _spacing(format);
    return (y: _bottom + max(spacing.after, spacing.before), space: max(0, spacing.before - spacing.after));
  }

  // Adds a block of [height]: a paragraph with [format], or a table.
  void add(int height, WoParagraphFormat? format) {
    if (format == null) {
      _bottom += _previous?.spaceAfter ?? 0;
    } else {
      _bottom = place(format).y;
    }
    _bottom += height;
    _previous = format;
  }
}

// ------------------------------------------------------------- positions

// How far a cell has been placed: the next block, and the next line of it
// or the place in the nested table.
class _CellAt {
  const _CellAt(this.block, this.line, this.table);

  static const _CellAt start = _CellAt(0, 0, null);

  final int block;
  final int line;
  final _TableAt? table;

  bool get isStart => block == 0 && line == 0 && table == null;
}

// How far a table has been placed: the next row, whether a part of it has
// been placed already, and the cells begun but not finished (the first
// one of merged cells).
class _TableAt {
  const _TableAt(this.row, this.inside, this.cells);

  static const _TableAt start = _TableAt(0, false, <_Cell, _CellAt>{});

  final int row;
  final bool inside;
  final Map<_Cell, _CellAt> cells;
}

// What has been cut off a cell or table for a page. Positions are relative
// to the top left corner of its text area.
class _Part {
  final List<_PartLine> lines = <_PartLine>[];
  final List<_PartCell> cells = <_PartCell>[];
  int height = 0;

  bool get isEmpty => lines.isEmpty && cells.isEmpty;

  void add(_Part other, int dx, int dy, {String? shading, int? clipBelow, bool repeated = false}) {
    for (final _PartCell c in other.cells) {
      c.x += dx;
      c.top += dy;
      c.bottom += dy;
      cells.add(c);
    }
    for (final _PartLine l in other.lines) {
      l.x += dx;
      l.y += dy;
      // a nested cell without a background shows that of the cell around it
      l.shading ??= shading;
      l.clipped |= clipBelow != null && l.y + l.line.baseline > clipBelow;
      l.repeated |= repeated;
      lines.add(l);
    }
  }
}

class _PartLine {
  _PartLine(this.block, this.line, this.x, this.y);

  final _CellParagraph block;
  final WoLayoutLine line;
  int x;
  int y;
  String? shading;
  bool clipped = false;
  bool repeated = false;
}

class _PartCell {
  _PartCell(this.cell, this.x, this.top, this.topBorder, this.bottomBorder);

  final _Cell cell;
  int x;
  int top;
  int bottom = 0;
  final WoBorder? topBorder;
  WoBorder? bottomBorder;
}

// The space on the page for the text of a cell, over all rows if it is
// merged: its top (below the border), the margin there, and the first of
// the merged cells on the page, whose formatting counts.
typedef _Region = ({int top, int marginTop, _Cell cell});

typedef _CellCut = ({_Part part, _CellAt at, bool done});
typedef _TableCut = ({_Part part, _TableAt at, bool done});

// ---------------------------------------------------------------- layout

class _TableLayouter {
  _TableLayouter(this.document, this._layoutOf, {this.forNotes = false});

  final WoDocument document;

  // The lines of a paragraph at a width.
  final WoParagraphLayout Function(WoParagraph, int) _layoutOf;

  // Where the paragraph is that [_layoutOf] lays out now; null in notes.
  _InCell? at;

  late final bool _modern = document.formats.compatibilityMode >= 15;

  // Whether this is for the blocks of footnotes: there widow control and
  // keep lines always count (in tables since Word 2013), keep with next
  // never, and before Word 2013 the space after a paragraph need not fit.
  final bool forNotes;
  late final bool _keeps = forNotes || _modern;
  late final bool _afterFits = !forNotes || _modern;

  // ---- measuring

  // The rows of [table] in a text area of [width] with their cells laid out.
  _Table measure(WoTable table, int width, {bool nested = false}) {
    final List<int> grid = table.gridColumns;
    final List<_Row> rows = <_Row>[];
    int headers = 0;
    for (final WoTableRow row in table.rows) {
      if (row.isHeader && headers == rows.length) headers++;
      final _Row result = _Row()..cantSplit = row.cantSplit;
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
          measured.first = above.first;
          above.continued = true;
        } else {
          _measureCell(measured);
        }
        column += cell.gridSpan;
        x += width;
      }
      result.border = rows.isEmpty ? _above(result) : max(_above(result), _below(rows.last));
      result.breakAbove = <int>[0, for (final _Cell c in result.cells) _borderWidth(c.format.breakTop)].reduce(max);
      result.breakBelow = <int>[0, for (final _Cell c in result.cells) _borderWidth(c.format.breakBottom)].reduce(max);
      result.fixed = row.height ?? 0;
      result.exact = row.exactHeight && row.height != null;
      result.height = _fixedHeight(result, result.border);
      final _CellBlock? first = result.cells.firstOrNull?.first.blocks.firstOrNull;
      if (first is _CellParagraph && !result.cells.first.continues) {
        result.keepWithNext = first.layout.format.keepWithNext;
        result.pageBreakBefore = first.layout.format.pageBreakBefore;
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
        int above = 0;
        int marginTop = row.marginTop;
        _Cell c = cell;
        for (int k = r; c.continues; k--) {
          c = _cellAt(rows[k - 1], c)!;
          above += rows[k - 1].height + rows[k].border;
          marginTop = rows[k - 1].marginTop;
        }
        row.height = max(row.height, marginTop + cell.first.height + row.marginBottom - above);
      }
    }
    return _Table(rows, headers, _left(table, rows, width, nested: nested));
  }

  // The height between the borders that the document gives a row, 0 for
  // none: an exact height includes the border above, a least height not.
  static int _fixedHeight(_Row row, int border) => row.exact ? max(0, row.fixed - border) : row.fixed;

  // The widest border that the cells of [row] have above and below them.
  static int _above(_Row row) => <int>[
        0,
        for (final _Cell c in row.cells)
          if (!c.continues) _borderWidth(c.format.borders.top),
      ].reduce(max);
  static int _below(_Row row) => <int>[
        0,
        for (final _Cell c in row.cells)
          if (!c.continued) _borderWidth(c.format.borders.bottom),
      ].reduce(max);

  // The left edge of the first grid column (the middle of its border).
  int _left(WoTable table, List<_Row> rows, int areaWidth, {required bool nested}) {
    final WoTableFormat format = document.formats.tableFormat(table);
    final _Cell? first = rows.firstOrNull?.cells.firstOrNull;
    final int border = first == null ? 0 : _borderWidth(first.format.borders.left);
    int width = 0;
    for (final _Row row in rows) {
      final _Cell? last = row.cells.lastOrNull;
      if (last != null) width = max(width, last.x + last.width);
    }
    // Since Word 2013 the border of a table starts at the margin of the
    // page, before that the text in the table; in a cell always the border.
    final bool atMargin = _modern || nested;
    return switch (format.alignment) {
      'center' => (areaWidth - width) ~/ 2,
      'right' => areaWidth - width + (atMargin ? -(border ~/ 2) : first?.format.marginRight ?? 0),
      _ => format.indent + (atMargin ? border ~/ 2 : -(first?.format.marginLeft ?? 0)),
    };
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

  void _measureCell(_Cell c) {
    c.height = _measureBlocks(c.cell.blocks, c.width - c.format.marginLeft - c.format.marginRight, c.blocks,
        cell: _InCell(c.format.marginLeft, c.format.marginRight));
  }

  // Lays out [content] in [width] and adds it to [blocks]; returns the
  // height of all.
  int _measureBlocks(List<WoBlock> content, int width, List<_CellBlock> blocks, {bool nested = true, _InCell? cell}) {
    for (final WoBlock block in _flatBlocks(content)) {
      final _CellBlock? previous = blocks.lastOrNull;
      if (block is WoTable) {
        final _Table table = measure(block, width, nested: nested);
        if (table.rows.isNotEmpty) {
          blocks.add(_CellTable(table));
          cell?.add(table.height, null);
        }
      } else if (block is WoParagraph) {
        at = cell;
        final _CellParagraph p = _CellParagraph(block, _layoutOf(block, width));
        at = null;
        final WoParagraphFormat format = p.layout.format;
        cell?.add(p.layout.height, format);
        cell?.obstacles.addAll(_objectsInCell[p.layout]?.obstacles ?? const <WoObstacle>[]);
        p.before = format.spaceBefore;
        p.after = format.spaceAfter;
        if (previous is _CellParagraph && previous.layout.format.styleId == format.styleId) {
          if (previous.layout.format.contextualSpacing) previous.after = 0;
          if (format.contextualSpacing) p.before = 0;
        }
        blocks.add(p);
      }
    }
    final _CellBlock? last = blocks.lastOrNull;
    if (last is _CellParagraph && blocks.length > 1 && blocks[blocks.length - 2] is _CellTable) {
      final List<WoLayoutLine> lines = last.layout.lines;
      last.hidden = lines.length == 1 && lines.first.boxes.isEmpty;
      if (last.hidden) last.before = last.after = 0;
    }
    int height = 0;
    int after = 0;
    int objects = 0; // the bottom of the floating objects
    for (final _CellBlock block in blocks) {
      height += max(after, block.before);
      if (block is _CellParagraph && !forNotes) {
        for (final int bottom in (_objectsInCell[block.layout]?.bottoms ?? const <int, int>{}).values) {
          objects = max(objects, height + bottom);
        }
      }
      height += switch (block) {
        _CellParagraph() => block.hidden ? 0 : block.layout.height,
        _CellTable() => block.table.height,
      };
      after = block.after;
    }
    return max(height + after, objects);
  }

  // Numbers the paragraphs of [table] in document order from [order];
  // returns the next number.
  int number(_Table table, int order) {
    for (final _Row row in table.rows) {
      for (final _Cell cell in row.cells) {
        for (final _CellBlock block in cell.blocks) {
          switch (block) {
            case _CellParagraph():
              block.order = order++;
            case _CellTable():
              order = number(block.table, order);
          }
        }
      }
    }
    return order;
  }

  // ---- what has to stay together

  // The least space that [table] needs on a page from row [from] on: with
  // the rows kept with the next one, and the first lines of the row after
  // them ([following]: of the paragraph after the table).
  int startHeight(_Table table, int from, {int following = 0, required int pageHeight}) {
    int result = 0;
    for (int r = from; r < table.rows.length; r++) {
      final _Row row = table.rows[r];
      if (!row.keepWithNext && !(_modern && r < table.headers)) return result + _leastHeight(row) + row.breakBelow;
      result += row.border + row.height;
      if (result > pageHeight) return result;
    }
    return result + (table.rows.last.keepWithNext ? following : 0);
  }

  int _leastHeight(_Row row) {
    if (row.exact || row.cantSplit) return row.border + row.height;
    int result = row.fixed;
    for (final _Cell c in row.cells) {
      if (c.continues || c.continued || c.blocks.isEmpty) continue;
      result = max(result, row.marginTop + _leastOf(c.blocks.first) + row.marginBottom);
    }
    return row.border + result;
  }

  // The least height of [block] at the start of a cell or note.
  int _leastOf(_CellBlock block) => switch (block) {
        _CellParagraph() => block.before + _leastLines(block),
        _CellTable() => _leastHeight(block.table.rows.first) + block.table.rows.first.breakBelow,
      };

  int _leastLines(_CellParagraph p) {
    final WoParagraphFormat format = p.layout.format;
    final List<WoLayoutLine> lines = p.layout.lines;
    final int count = !_keeps
        ? 1
        : format.keepLines || (format.widowControl && lines.length <= 3)
            ? lines.length
            : (format.widowControl ? 2 : 1);
    if (count >= lines.length) return p.layout.height + (_afterFits ? p.after : 0);
    return lines[count - 1].top + lines[count - 1].height;
  }

  // ---- cutting

  // Cuts off what fits into [available] from [from] on. [fresh]: the part
  // starts at the top of a page, what does not fit there fits nowhere;
  // [force]: take at least one line.
  _CellCut _cutCell(_Cell cell, _CellAt from, int available, {bool fresh = false, bool force = false}) =>
      _cutBlocks(cell.blocks, from, available, fresh: fresh, force: force);

  // The same for the [blocks] of a cell or a note.
  _CellCut _cutBlocks(List<_CellBlock> blocks, _CellAt from, int available, {bool fresh = false, bool force = false}) {
    final _Part part = _Part();
    // for each block begun here: what was there before it
    final Map<int, ({int lines, int cells, int y})> marks = <int, ({int lines, int cells, int y})>{};
    int y = 0;
    int objects = 0; // the bottom of the floating objects
    int i = from.block;
    int first = from.line;
    _TableAt? tableAt = from.table;
    while (i < blocks.length) {
      final _CellBlock block = blocks[i];
      final bool begun = first > 0 || tableAt != null;
      if (!begun) marks[i] = (lines: part.lines.length, cells: part.cells.length, y: y);
      // The space after the block before is in [y], or was at the end of the
      // page before: what the space before has more is kept there.
      final int top = y + (begun ? 0 : max(0, block.before - (i > 0 ? blocks[i - 1].after : 0)));
      final bool atTop = fresh && part.isEmpty;
      switch (block) {
        case _CellTable(:final _Table table):
          final _TableCut cut = this.cut(table, tableAt ?? _TableAt.start, available - top, fresh: atTop, nested: true);
          if (!cut.done && cut.part.isEmpty) {
            return _blocked(blocks, from, i, part, marks, y, begun: begun, fresh: fresh);
          }
          part.add(cut.part, table.left, top);
          y = top + cut.part.height;
          if (!cut.done) {
            part.height = max(y, objects);
            return (part: part, at: _CellAt(i, 0, cut.at), done: false);
          }
          tableAt = null;
        case _CellParagraph(hidden: true):
          part.lines.add(_PartLine(block, block.layout.lines.first, 0, top));
        case _CellParagraph():
          final List<WoLayoutLine> lines = block.layout.lines;
          final int count = _fittingLines(block, first, available - top, atTop: atTop, force: force);
          if (count == 0 && lines.isNotEmpty) {
            return _blocked(blocks, from, i, part, marks, y, begun: begun, fresh: fresh);
          }
          final Map<int, int> bottoms = _objectsInCell[block.layout]?.bottoms ?? const <int, int>{};
          if (bottoms.isNotEmpty && !forNotes) {
            int bottom = 0;
            int lineTop = top;
            for (int n = first; n < first + count; n++) {
              lineTop += lines[n].skip;
              for (final WoLayoutBox b in lines[n].boxes) {
                final int? end = bottoms[b.start];
                if (end != null) bottom = max(bottom, lineTop - lines[n].top + end);
              }
              lineTop += lines[n].height;
            }
            // an object goes to the next page with its paragraph
            if (bottom > available && !atTop && !force) {
              return _blocked(blocks, from, i, part, marks, y, begun: begun, fresh: fresh);
            }
            objects = max(objects, bottom);
          }
          y = top;
          for (int n = first; n < first + count; n++) {
            y += lines[n].skip;
            part.lines.add(_PartLine(block, lines[n], 0, y));
            y += lines[n].height;
          }
          if (first + count < lines.length) {
            part.height = max(y, objects);
            return (part: part, at: _CellAt(i, first + count, null), done: false);
          }
          first = 0;
          y += block.after;
      }
      i++;
    }
    part.height = max(y, objects);
    return (part: part, at: _CellAt(i, 0, null), done: true);
  }

  // How many lines of [p] from line [first] on go into [available]. The
  // space after the paragraph has to fit too. Word 2010 and before did not
  // keep lines together in tables.
  int _fittingLines(_CellParagraph p, int first, int available, {required bool atTop, required bool force}) {
    final List<WoLayoutLine> lines = p.layout.lines;
    final WoParagraphFormat format = p.layout.format;
    final int rest = lines.length - first;
    int fit = 0;
    int height = 0;
    while (fit < rest) {
      height += lines[first + fit].skip + lines[first + fit].height;
      if (height + (fit + 1 == rest && _afterFits ? p.after : 0) > available) break;
      fit++;
    }
    int count = fit;
    if (count < rest && _keeps) {
      if (format.keepLines && first == 0) {
        count = 0;
      } else if (format.widowControl) {
        if (rest - count == 1 && count >= 2) count--; // no widow
        if (first == 0 && count == 1) count = 0; // no orphan
      }
    }
    if (count == 0 && atTop) count = fit;
    if (count == 0 && force && atTop && rest > 0) count = 1;
    return count;
  }

  // The end of a part before the block [i], which does not fit: paragraphs
  // kept with the next one go with it.
  _CellCut _blocked(List<_CellBlock> blocks, _CellAt from, int i, _Part part,
      Map<int, ({int lines, int cells, int y})> marks, int y,
      {required bool begun, required bool fresh}) {
    if (begun) return (part: part, at: from, done: false);
    int k = i;
    while (_keeps && !forNotes && marks.containsKey(k - 1)) {
      final _CellBlock previous = blocks[k - 1];
      if (previous is! _CellParagraph || !previous.layout.format.keepWithNext) break;
      k--;
    }
    // not if nothing would remain on a page of its own
    if (fresh && marks[k]!.lines == 0 && marks[k]!.cells == 0) k = i;
    part.lines.length = marks[k]!.lines;
    part.cells.length = marks[k]!.cells;
    part.height = marks[k]!.y;
    return (part: part, at: _CellAt(k, 0, null), done: false);
  }

  // Cuts off the rows of [table] that fit into [available] from [from] on;
  // an empty part if none does. With [header], the header rows are repeated
  // above them (then on a new page). [following]: see [startHeight].
  _TableCut cut(_Table table, _TableAt from, int available,
      {bool fresh = false, bool header = false, bool nested = false, int following = 0, int pageHeight = _unlimited}) {
    final _TableCutter cutter = _TableCutter(this, table, available);
    if (header) {
      for (int r = 0; r < table.headers; r++) {
        cutter.placeRow(r, inside: false, repeated: true);
      }
      cutter.at.clear();
      if (cutter.y > available) return (part: _Part(), at: from, done: false);
    }
    cutter.at.addAll(from.cells);
    final _TableCut nothing = (part: _Part(), at: from, done: false);
    bool inside = from.inside;
    int r = from.row;
    // whether rows other than repeated ones are on the page
    bool placed = false;
    while (r < table.rows.length) {
      final _Row row = table.rows[r];
      final bool mustStart = fresh && !header && !placed;
      if (!inside && !nested && (placed || !(fresh || header))) {
        if (row.pageBreakBefore) break;
        if (row.keepWithNext && (r == 0 || !table.rows[r - 1].keepWithNext) &&
            cutter.y + startHeight(table, r, following: following, pageHeight: pageHeight) > available) {
          break;
        }
      }
      // A row that may not be split and is higher than a page runs over its
      // end; Word 2013 and later split it, without header rows above it.
      final bool whole = row.exact || (row.cantSplit && !_modern);
      final bool tooHigh = mustStart || (header && !placed && row.border + row.height > pageHeight);
      if (cutter.fits(r, inside: inside) || (!inside && whole && tooHigh)) {
        cutter.placeRow(r, inside: inside);
        inside = false;
        placed = true;
        r++;
        continue;
      }
      final bool? finished = cutter.splitRow(r, inside: inside, mustStart: mustStart);
      if (finished == null) break;
      placed = true;
      inside = !finished;
      if (finished) r++;
      if (finished && r == table.rows.length) break;
      // a table does not start with header rows only
      if (_modern && !nested && !fresh && from.row == 0 && !from.inside && r < table.headers) return nothing;
      return (part: cutter.close(), at: _TableAt(r, inside, cutter.at), done: false);
    }
    if (!placed) return nothing;
    final bool done = r == table.rows.length;
    if (!done && _modern && !nested && !fresh && from.row == 0 && !from.inside && r <= table.headers) return nothing;
    return (part: cutter.close(), at: _TableAt(r, false, cutter.at), done: done);
  }
}

// Puts the rows of a table on a page, one below the other.
class _TableCutter {
  _TableCutter(this.layouter, this.table, this.available);

  final _TableLayouter layouter;
  final _Table table;
  final int available;

  final _Part part = _Part();

  // Below the last row.
  int y = 0;

  // How far the cells have been placed that are not finished.
  final Map<_Cell, _CellAt> at = <_Cell, _CellAt>{};

  // The space for the text of the cells of the current row, by the first
  // one of merged cells.
  final Map<_Cell, _Region> _regions = <_Cell, _Region>{};

  // The last row placed, whether it was a repeated one, and its cells.
  int _last = -1;
  bool _lastRepeated = false;
  List<_PartCell> _lastCells = <_PartCell>[];

  _Row _row(int r) => table.rows[r];

  // Whether the row before [r] is above it on this page.
  bool _follows(int r, bool inside) => !inside && _last >= 0 && _last == r - 1 && (!_lastRepeated || r < table.headers);

  int _borderAbove(int r, bool inside) {
    final _Row row = _row(r);
    if (_last < 0) return r == 0 && !inside ? row.border : row.breakAbove;
    if (_follows(r, inside)) return row.border;
    // below repeated rows
    return max(_TableLayouter._above(row), _TableLayouter._below(_row(_last)));
  }

  // The space for the text of [c], new or going on from the row above.
  _Region _region(_Cell c, _Row row, int contentTop, bool follows) =>
      (follows && c.continues ? _regions[c.first] : null) ?? (top: contentTop, marginTop: row.marginTop, cell: c);

  // The height that the text of a cell still needs.
  int _restOf(_Cell c) {
    final _CellAt? from = at[c.first];
    return from == null ? c.first.height : layouter._cutCell(c.first, from, _unlimited).part.height;
  }

  // The height of the row [r] with all that remains of its cells.
  int _heightOf(int r, bool inside, int border) {
    final _Row row = _row(r);
    int height = inside ? 0 : _TableLayouter._fixedHeight(row, border);
    if (row.exact) return height;
    final bool follows = _follows(r, inside);
    for (final _Cell c in row.cells) {
      if (c.continued) continue;
      final _Region region = _region(c, row, y + border, follows);
      height = max(height, region.top + region.marginTop + _restOf(c) + row.marginBottom - y - border);
    }
    return height;
  }

  bool fits(int r, {required bool inside}) {
    final int border = _borderAbove(r, inside);
    return y + border + _heightOf(r, inside, border) + _row(r).breakBelow <= available;
  }

  // Starts the row [r]: the cells, and the regions for their texts.
  // Returns the top of its content.
  int _startRow(int r, bool inside, bool repeated) {
    final _Row row = _row(r);
    final int border = _borderAbove(r, inside);
    final bool follows = _follows(r, inside);
    final bool cut = _last < 0 && (r > 0 || inside);
    for (final _PartCell c in _lastCells) {
      c.bottom = y + border ~/ 2;
    }
    _lastCells = <_PartCell>[];
    for (final _Cell c in row.cells) {
      _regions[c.first] = _region(c, row, y + border, follows);
      final WoBorders b = c.format.borders;
      // Borders are centred on the edges of the placed cells.
      final _PartCell placed = _PartCell(c, c.x, y + border ~/ 2,
          follows && c.continues ? null : (cut ? c.format.breakTop : b.top), c.continued ? null : b.bottom);
      _lastCells.add(placed);
      part.cells.add(placed);
    }
    _last = r;
    _lastRepeated = repeated;
    return y + border;
  }

  // Puts [text] into the region of [c], which ends at [bottom].
  void _addText(_Cell c, _Row row, _Part text, int bottom, {bool repeated = false}) {
    final _Region region = _regions[c.first]!;
    final int top = region.top + region.marginTop;
    final int free = max(0, bottom - row.marginBottom - top - text.height);
    final int shift = switch (region.cell.format.verticalAlignment) {
      'center' => free ~/ 2,
      'bottom' => free,
      _ => 0,
    };
    part.add(text, c.x + c.first.format.marginLeft, top + shift,
        shading: region.cell.format.shading, clipBelow: row.exact ? bottom : null, repeated: repeated);
  }

  // Places all that remains of the row [r].
  void placeRow(int r, {required bool inside, bool repeated = false}) {
    final _Row row = _row(r);
    final int height = _heightOf(r, inside, _borderAbove(r, inside));
    final int bottom = _startRow(r, inside, repeated) + height;
    for (final _Cell c in row.cells) {
      if (c.continued) continue;
      final _CellCut cut = layouter._cutCell(c.first, at.remove(c.first) ?? _CellAt.start, _unlimited);
      _addText(c, row, cut.part, bottom, repeated: repeated);
    }
    y = bottom;
  }

  // Places the lines of the row [r] that fit, each cell on its own.
  // Returns whether that was the whole row; null if nothing was placed: the
  // row then goes to the next page. [mustStart]: it is at the top of a page.
  bool? splitRow(int r, {required bool inside, required bool mustStart}) {
    final _Row row = _row(r);
    if (row.exact || (row.cantSplit && !inside && !mustStart)) return null;
    final int border = _borderAbove(r, inside);
    final int contentTop = y + border;
    final int limit = available - row.breakBelow;
    final int fixed = inside ? 0 : row.fixed;
    if (contentTop + fixed > limit && !mustStart) return null;
    final bool follows = _follows(r, inside);

    Map<_Cell, _CellCut>? cutAll({required bool force}) {
      final Map<_Cell, _CellCut> result = <_Cell, _CellCut>{};
      bool progress = false;
      for (final _Cell c in row.cells) {
        if (c.continued) continue;
        final _Region region = _region(c, row, contentTop, follows);
        final _CellAt from = at[c.first] ?? _CellAt.start;
        final _CellCut cut = layouter._cutCell(
            c.first, from, limit - row.marginBottom - region.top - region.marginTop,
            fresh: mustStart, force: force);
        // every cell has to start on the page
        if (!inside && !c.continues && !mustStart && !cut.done && cut.part.isEmpty) return null;
        if (!cut.part.isEmpty) progress = true;
        result[c] = cut;
      }
      return progress ? result : null;
    }

    final Map<_Cell, _CellCut>? cuts = cutAll(force: false) ?? (mustStart ? cutAll(force: true) : null);
    if (cuts == null) return null;
    int bottom = contentTop + min(fixed, max(0, limit - contentTop));
    for (final MapEntry<_Cell, _CellCut> e in cuts.entries) {
      final _Region region = _region(e.key, row, contentTop, follows);
      bottom = max(bottom, region.top + region.marginTop + e.value.part.height + row.marginBottom);
    }
    _startRow(r, inside, false);
    bool finished = true;
    for (final MapEntry<_Cell, _CellCut> e in cuts.entries) {
      _addText(e.key, row, e.value.part, bottom);
      at[e.key.first] = e.value.at;
      if (!e.value.done) finished = false;
    }
    if (finished) {
      for (final _Cell c in cuts.keys) {
        at.remove(c.first);
      }
    }
    y = bottom;
    return finished;
  }

  // Ends the part below the last row: the borders there, and the text of
  // merged cells that go on on the next page.
  _Part close() {
    final _Row row = _row(_last);
    for (final _PartCell c in _lastCells) {
      c.bottom = y + row.breakBelow ~/ 2;
      c.bottomBorder = c.cell.format.breakBottom;
    }
    for (final _Cell c in row.cells) {
      if (!c.continued) continue;
      final _Region region = _regions[c.first]!;
      final _CellCut cut = layouter._cutCell(c.first, at[c.first] ?? _CellAt.start,
          y - row.marginBottom - region.top - region.marginTop);
      _addText(c, row, cut.part, y);
      at[c.first] = cut.at;
    }
    part.height = y + row.breakBelow;
    return part;
  }
}
