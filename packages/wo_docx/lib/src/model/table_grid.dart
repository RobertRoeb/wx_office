// The cells of a table by grid column, for finding and editing them, and
// ranges of cells (WoCellRange).

part of '../../wo_docx.dart';

/// Order of the children of `w:trPr` (any order is allowed there, but for
/// the revisions at the end).
const List<String> _trPrOrder = <String>[
  'cnfStyle', 'divId', 'gridBefore', 'gridAfter', 'wBefore', 'wAfter', 'cantSplit', 'trHeight', //
  'tblHeader', 'tblCellSpacing', 'jc', 'hidden', 'ins', 'del', 'trPrChange',
];

/// Order of the children of `w:tcPr` (CT_TcPr).
const List<String> _tcPrOrder = <String>[
  'cnfStyle', 'tcW', 'gridSpan', 'hMerge', 'vMerge', 'tcBorders', 'shd', 'noWrap', 'tcMar', //
  'textDirection', 'tcFitText', 'vAlign', 'hideMark', 'headers', 'cellIns', 'cellDel', 'cellMerge',
  'tcPrChange',
];

/// Order of the children of `w:tcBorders` (CT_TcBorders).
const List<String> _tcBordersOrder = <String>[
  'top', 'start', 'left', 'bottom', 'end', 'right', 'insideH', 'insideV', 'tl2br', 'tr2bl', //
];

// A cell with its place in the grid.
class _GridCell {
  _GridCell(this.element, this.start, this.span, this.merge);

  final XmlElement element;

  // The first grid column and the number of them.
  int start;
  int span;

  // `restart`, `continue` or null, as [WoTableCell.verticalMerge].
  String? merge;

  int get end => start + span;
}

class _GridRow {
  _GridRow(this.element, this.cells);

  final XmlElement element;
  final List<_GridCell> cells;

  // The cell that covers the grid column [column].
  _GridCell? at(int column) {
    for (final _GridCell cell in cells) {
      if (cell.start <= column && column < cell.end) return cell;
    }
    return null;
  }

  // The cell at [column], or the first one if that is merged with the one
  // above it (in a new row).
  _GridCell firstNewCell(int column) {
    final _GridCell? cell = at(column);
    if (cell != null && cell.merge != 'continue') return cell;
    return cells.where((_GridCell c) => c.merge != 'continue').firstOrNull ?? cells.first;
  }
}

// The rows, cells and column widths of a table. An edit changes them (and
// the elements of rows and cells) and calls [write], which sets the grid,
// the spans, merges and widths in the XML.
class _TableGrid {
  _TableGrid(this.table) {
    int columns = 0;
    for (final XmlElement tr in _childrenW(table, 'tr')) {
      final XmlElement? trPr = _childW(tr, 'trPr');
      int column = max(0, _int(_childValW(trPr, 'gridBefore')) ?? 0);
      final List<_GridCell> cells = <_GridCell>[];
      for (final XmlElement tc in _childrenW(tr, 'tc')) {
        final XmlElement? tcPr = _childW(tc, 'tcPr');
        final int span = max(1, _int(_childValW(tcPr, 'gridSpan')) ?? 1);
        final XmlElement? merge = tcPr == null ? null : _childW(tcPr, 'vMerge');
        cells.add(_GridCell(tc, column, span, merge == null ? null : (_attrW(merge, 'val') ?? 'continue')));
        column += span;
      }
      rows.add(_GridRow(tr, cells));
      columns = max(columns, column);
    }
    final XmlElement? grid = _childW(table, 'tblGrid');
    if (grid != null) {
      for (final XmlElement col in _childrenW(grid, 'gridCol')) {
        widths.add(max(0, _int(_attrW(col, 'w')) ?? 0));
      }
    }
    // a grid that is missing or too short: from the cells
    while (widths.length < columns) {
      final int c = widths.length;
      int? width;
      for (final _GridRow row in rows) {
        final _GridCell? cell = row.at(c);
        final XmlElement? tcPr = cell == null || cell.span != 1 ? null : _childW(cell.element, 'tcPr');
        final XmlElement? tcW = tcPr == null ? null : _childW(tcPr, 'tcW');
        if (tcW == null || (_attrW(tcW, 'type') ?? 'dxa') != 'dxa') continue;
        width ??= _int(_attrW(tcW, 'w'));
      }
      widths.add(width ?? 1440);
    }
    _widthRead = total;
  }

  final XmlElement table;
  final List<_GridRow> rows = <_GridRow>[];
  final List<int> widths = <int>[];
  late final int _widthRead;

  int get total => widths.fold(0, (int sum, int w) => sum + w);

  // The width of the grid columns from [start] to before [end].
  int widthOf(int start, int end) {
    int sum = 0;
    for (int c = start; c < end && c < widths.length; c++) {
      sum += widths[c];
    }
    return sum;
  }

  // Whether [cell] of row [r] is merged with the one above it.
  bool continues(int r, _GridCell cell) {
    if (r == 0 || cell.merge != 'continue') return false;
    final _GridCell? above = rows[r - 1].at(cell.start);
    return above != null && above.start == cell.start && above.merge != null;
  }

  // The first and the last row of the cells merged vertically with [cell]
  // of row [r].
  (int, int) block(int r, _GridCell cell) {
    int first = r;
    while (continues(first, rows[first].at(cell.start)!)) {
      first--;
    }
    int last = r;
    while (last + 1 < rows.length) {
      final _GridCell? below = rows[last + 1].at(cell.start);
      if (below == null || below.start != cell.start || !continues(last + 1, below)) break;
      last++;
    }
    return (first, last);
  }

  // The range of rows and grid columns grown until no cell sticks out.
  (int, int, int, int) expand(int r1, int r2, int c1, int c2) {
    while (true) {
      int a = r1;
      int b = r2;
      int c = c1;
      int d = c2;
      for (int r = r1; r <= r2; r++) {
        for (final _GridCell cell in rows[r].cells) {
          if (cell.end <= c1 || cell.start > c2) continue;
          final (int first, int last) = block(r, cell);
          a = min(a, first);
          b = max(b, last);
          c = min(c, cell.start);
          d = max(d, cell.end - 1);
        }
      }
      if (a == r1 && b == r2 && c == c1 && d == c2) return (a, b, c, d);
      r1 = a;
      r2 = b;
      c1 = c;
      c2 = d;
    }
  }

  // Makes sure that a column starts [offset] twips from the left edge:
  // splits the column there if none does. Returns its index.
  int boundary(int offset) {
    int x = 0;
    for (int c = 0; c < widths.length; c++) {
      if (offset <= x) return c;
      if (offset < x + widths[c]) {
        insertColumn(c + 1, x + widths[c] - offset);
        widths[c] = offset - x;
        return c + 1;
      }
      x += widths[c];
    }
    return widths.length;
  }

  // Adds a grid column of [width] before column [at]; cells that go over
  // that place, or end there after a split ([boundary]), get wider.
  void insertColumn(int at, int width, {bool split = true}) {
    widths.insert(at, width);
    for (final _GridRow row in rows) {
      for (final _GridCell cell in row.cells) {
        if (cell.start >= at) {
          cell.start++;
        } else if (split ? cell.end >= at : cell.end > at) {
          cell.span++;
        }
      }
    }
  }

  // Merges that lost their first or their other cells.
  void _repairMerges() {
    for (int r = 0; r < rows.length; r++) {
      for (final _GridCell cell in rows[r].cells) {
        if (cell.merge == 'continue' && !continues(r, cell)) cell.merge = 'restart';
      }
    }
    for (int r = 0; r < rows.length; r++) {
      for (final _GridCell cell in rows[r].cells) {
        if (cell.merge != 'restart') continue;
        final (int first, int last) = block(r, cell);
        if (first == last) cell.merge = null;
      }
    }
  }

  // Drops grid columns at whose left edge no cell starts or ends.
  void _dropColumns() {
    final Set<int> used = <int>{
      0,
      for (final _GridRow row in rows)
        for (final _GridCell cell in row.cells) ...<int>[cell.start, cell.end],
    };
    // columns beyond the last cell go
    final int columns = used.reduce(max);
    if (widths.length > columns) widths.length = columns;
    for (int c = widths.length - 1; c > 0; c--) {
      if (used.contains(c)) continue;
      widths[c - 1] += widths[c];
      widths.removeAt(c);
      for (final _GridRow row in rows) {
        for (final _GridCell cell in row.cells) {
          if (cell.start >= c) {
            cell.start--;
          } else if (cell.end > c) {
            cell.span--;
          }
        }
      }
    }
  }

  // Writes the grid and the places and widths of the cells.
  void write() {
    _repairMerges();
    _dropColumns();

    XmlElement? grid = _childW(table, 'tblGrid');
    if (grid == null) {
      grid = _newW(table, 'tblGrid');
      final XmlElement? tblPr = _childW(table, 'tblPr');
      table.children.insert(tblPr == null ? 0 : table.children.indexOf(tblPr) + 1, grid);
    }
    grid.children.clear();
    for (final int width in widths) {
      grid.children.add(_newW(grid, 'gridCol')..attributes.add(_newAttrW(grid, 'w', '$width')));
    }

    XmlElement? tblPr = _childW(table, 'tblPr');
    if (tblPr == null) {
      tblPr = _newW(table, 'tblPr');
      table.children.insert(0, tblPr);
    }
    // a width given for the whole table follows its columns
    final XmlElement? tblW = _childW(tblPr, 'tblW');
    final String? type = tblW == null ? null : _attrW(tblW, 'type');
    if (tblW != null && total != _widthRead) {
      if (type == 'dxa' || type == null) {
        _setAttrW(tblW, 'w', '$total');
      } else if (type == 'pct' && _widthRead > 0) {
        // fiftieths of a percent, or in newer files "50%"
        final String value = _attrW(tblW, 'w') ?? '';
        final double? percent = value.endsWith('%')
            ? double.tryParse(value.substring(0, value.length - 1))
            : (_int(value) ?? 0) / 50;
        _setAttrW(tblW, 'w', '${((percent ?? 100) * 50 * total / _widthRead).round()}');
      }
    }

    for (final _GridRow row in rows) {
      final int before = row.cells.isEmpty ? 0 : row.cells.first.start;
      final int after = row.cells.isEmpty ? 0 : widths.length - row.cells.last.end;
      _gridGap(row.element, 'gridBefore', 'wBefore', before, widthOf(0, before));
      _gridGap(row.element, 'gridAfter', 'wAfter', after, widthOf(widths.length - after, widths.length));
      for (final _GridCell cell in row.cells) {
        final XmlElement tcPr = _cellProperties(cell.element);
        final XmlElement tcW = _ensureChildW(tcPr, 'tcW', _tcPrOrder);
        _setAttrW(tcW, 'w', '${widthOf(cell.start, cell.end)}');
        _setAttrW(tcW, 'type', 'dxa');
        if (cell.span > 1) {
          _setAttrW(_ensureChildW(tcPr, 'gridSpan', _tcPrOrder), 'val', '${cell.span}');
        } else {
          _removeChildrenW(tcPr, 'gridSpan');
        }
        if (cell.merge == null) {
          _removeChildrenW(tcPr, 'vMerge');
        } else {
          _setAttrW(_ensureChildW(tcPr, 'vMerge', _tcPrOrder), 'val', cell.merge == 'restart' ? 'restart' : null);
        }
      }
    }
  }

  // The empty columns before or after the cells of the row [tr].
  static void _gridGap(XmlElement tr, String count, String width, int columns, int twips) {
    XmlElement? trPr = _childW(tr, 'trPr');
    if (columns == 0) {
      if (trPr != null) {
        _removeChildrenW(trPr, count);
        _removeChildrenW(trPr, width);
      }
      return;
    }
    trPr ??= _rowProperties(tr);
    _setAttrW(_ensureChildW(trPr, count, _trPrOrder), 'val', '$columns');
    final XmlElement w = _ensureChildW(trPr, width, _trPrOrder);
    _setAttrW(w, 'w', '$twips');
    _setAttrW(w, 'type', 'dxa');
  }
}

// The properties of the row [tr], made if it has none.
XmlElement _rowProperties(XmlElement tr) {
  XmlElement? trPr = _childW(tr, 'trPr');
  if (trPr == null) {
    trPr = _newW(tr, 'trPr');
    // after w:tblPrEx, before the cells
    final XmlElement? exceptions = _childW(tr, 'tblPrEx');
    tr.children.insert(exceptions == null ? 0 : tr.children.indexOf(exceptions) + 1, trPr);
  }
  return trPr;
}

XmlElement _cellProperties(XmlElement tc) {
  XmlElement? tcPr = _childW(tc, 'tcPr');
  if (tcPr == null) {
    tcPr = _newW(tc, 'tcPr');
    tc.children.insert(0, tcPr);
  }
  return tcPr;
}

// The cells that hold [node], the innermost first, with their rows and
// tables.
List<({XmlElement table, XmlElement row, XmlElement cell})> _cellsAround(XmlElement node) {
  final List<({XmlElement table, XmlElement row, XmlElement cell})> result =
      <({XmlElement table, XmlElement row, XmlElement cell})>[];
  XmlNode? n = node;
  while (n != null) {
    final XmlNode? row = n.parent;
    final XmlNode? table = row?.parent;
    if (_isW(n, 'tc') && row != null && _isW(row, 'tr') && table != null && _isW(table, 'tbl')) {
      result.add((table: table as XmlElement, row: row as XmlElement, cell: n as XmlElement));
    }
    n = n.parent;
  }
  return result;
}

/// Cells of a table in a rectangle of rows and grid columns: those from the
/// cell of one paragraph to the cell of another one, see
/// [WoDocumentTables.cellRange]. The rectangle is as large as it has to be
/// to hold every merged cell in it as a whole.
class WoCellRange {
  WoCellRange._(this.table, this._grid, this._rows, (int, int, int, int) range, {required this.isSingleCell})
      : firstRow = range.$1,
        lastRow = range.$2,
        firstColumn = range.$3,
        lastColumn = range.$4;

  /// The table: the innermost one that holds both paragraphs.
  final WoTable table;

  final _TableGrid _grid;

  // The rows of the two cells asked for (without the others that merged
  // cells reach into).
  final (int, int) _rows;

  /// Whether both paragraphs are in the same cell.
  final bool isSingleCell;

  /// The first row, from 0.
  final int firstRow;

  /// The last row.
  final int lastRow;

  /// The first grid column, from 0.
  final int firstColumn;

  /// The last grid column.
  final int lastColumn;

  /// Whether [other] is the same range of the same table.
  bool isSame(WoCellRange other) =>
      table == other.table &&
      firstRow == other.firstRow &&
      lastRow == other.lastRow &&
      firstColumn == other.firstColumn &&
      lastColumn == other.lastColumn;

  /// The number of rows of the table.
  int get rowCount => _grid.rows.length;

  /// The widths of the grid columns of the table in twips.
  List<int> get columnWidths => List<int>.unmodifiable(_grid.widths);

  /// The cells row by row, without those merged into the one above them.
  List<WoTableCell> get cells => <WoTableCell>[
        for (int r = firstRow; r <= lastRow; r++)
          for (final _GridCell cell in _cellsOf(r))
            if (!_grid.continues(r, cell)) WoTableCell._(table.document, cell.element),
      ];

  /// All cells of the range, also those merged into the one above them.
  List<WoTableCell> get allCells => <WoTableCell>[
        for (int r = firstRow; r <= lastRow; r++)
          for (final _GridCell cell in _cellsOf(r)) WoTableCell._(table.document, cell.element),
      ];

  /// The cells of every row, those merged into the one above them as null.
  List<List<WoTableCell?>> get cellRows => <List<WoTableCell?>>[
        for (int r = firstRow; r <= lastRow; r++)
          <WoTableCell?>[
            for (final _GridCell cell in _cellsOf(r))
              _grid.continues(r, cell) ? null : WoTableCell._(table.document, cell.element),
          ],
      ];

  /// The cell of the table at [row] and grid column [column]; of merged
  /// cells the first one, which has the text. Null if there is none.
  WoTableCell? cellAt(int row, int column) {
    if (row < 0 || row >= _grid.rows.length) return null;
    final _GridCell? cell = _grid.rows[row].at(column);
    if (cell == null) return null;
    final int first = _grid.block(row, cell).$1;
    return WoTableCell._(table.document, _grid.rows[first].at(cell.start)!.element);
  }

  /// Whether [cell] is one of the cells, or merged with one of them.
  bool contains(WoTableCell cell) {
    for (int r = firstRow; r <= lastRow; r++) {
      for (final _GridCell c in _cellsOf(r)) {
        if (identical(c.element, cell._container)) return true;
      }
    }
    return false;
  }

  Iterable<_GridCell> _cellsOf(int row) =>
      _grid.rows[row].cells.where((_GridCell c) => c.start <= lastColumn && c.end > firstColumn);

  /// The cell after the last one of the range (Tab), null at the end of the
  /// table. Cells merged into the one above them are passed over.
  WoTableCell? get next {
    int r = lastRow;
    int column = lastColumn;
    if (isSingleCell) r = _rows.$2;
    for (; r < _grid.rows.length; r++) {
      for (final _GridCell cell in _grid.rows[r].cells) {
        if (cell.start > column && !_grid.continues(r, cell)) return WoTableCell._(table.document, cell.element);
      }
      column = -1;
    }
    return null;
  }

  /// The cell before the first one of the range (Shift+Tab), null at the
  /// start of the table.
  WoTableCell? get previous {
    int column = firstColumn;
    for (int r = firstRow; r >= 0; r--) {
      for (final _GridCell cell in _grid.rows[r].cells.reversed) {
        if (cell.start < column && !_grid.continues(r, cell)) return WoTableCell._(table.document, cell.element);
      }
      column = _grid.widths.length;
    }
    return null;
  }
}

/// Finding the table cells of paragraphs.
extension WoDocumentTables on WoDocument {
  /// The innermost cell that holds [paragraph], null outside of tables.
  /// Quicker than [cellRange], which looks at the whole table.
  WoTableCell? cellOf(WoParagraph paragraph) {
    final ({XmlElement table, XmlElement row, XmlElement cell})? around = _cellsAround(paragraph._element).firstOrNull;
    return around == null ? null : WoTableCell._(this, around.cell);
  }

  /// The cells from the one that holds [a] to the one that holds [b] (that
  /// of [a] alone if [b] is not given), null if they are not in the same
  /// table.
  ///
  /// ```dart
  /// final WoCellRange? range = document.cellRange(caret.paragraph);
  /// if (range != null) print('row ${range.firstRow + 1} of ${range.rowCount}');
  /// ```
  WoCellRange? cellRange(WoParagraph a, [WoParagraph? b]) {
    final List<({XmlElement table, XmlElement row, XmlElement cell})> of = _cellsAround(a._element);
    if (of.isEmpty) return null;
    final List<({XmlElement table, XmlElement row, XmlElement cell})> to =
        b == null || b == a ? of : _cellsAround(b._element);
    for (final ({XmlElement table, XmlElement row, XmlElement cell}) from in of) {
      for (final ({XmlElement table, XmlElement row, XmlElement cell}) until in to) {
        if (!identical(from.table, until.table)) continue;
        final _TableGrid grid = _TableGrid(from.table);
        (int, _GridCell)? find(XmlElement tr, XmlElement tc) {
          for (int r = 0; r < grid.rows.length; r++) {
            if (!identical(grid.rows[r].element, tr)) continue;
            for (final _GridCell cell in grid.rows[r].cells) {
              if (identical(cell.element, tc)) return (r, cell);
            }
          }
          return null;
        }

        final (int, _GridCell)? p = find(from.row, from.cell);
        final (int, _GridCell)? q = find(until.row, until.cell);
        if (p == null || q == null) return null;
        final int r1 = min(p.$1, q.$1);
        final int r2 = max(p.$1, q.$1);
        return WoCellRange._(
            WoTable._(this, from.table),
            grid,
            (r1, r2),
            grid.expand(r1, r2, min(p.$2.start, q.$2.start), max(p.$2.end, q.$2.end) - 1),
            isSingleCell: identical(from.cell, until.cell));
      }
    }
    return null;
  }
}
