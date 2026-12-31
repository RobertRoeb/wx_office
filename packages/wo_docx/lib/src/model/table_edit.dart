// Inserting and editing tables. The rules are those of Word (Word for Mac,
// measured by having it edit tables) unless noted otherwise.

part of '../../wo_docx.dart';

/// Inserts a table of [rows] and [columns] at [offset] of [paragraph].
///
/// The table comes between the text before and after the point, as in Word:
/// the paragraph is split, at its start the table goes before it. After the
/// table there is always a paragraph; directly after another table an empty
/// one goes before it, so that the two do not become one. The columns share
/// the width of the text area (or of the table cell that the paragraph is
/// in) equally, the cells have the paragraph formatting of the paragraph,
/// but no page break and no list.
///
/// The table has the style "Table Grid", which is added to the styles if
/// the document does not define it. The caret goes into the first cell.
final class WoInsertTable extends WoEdit {
  /// Creates the edit.
  const WoInsertTable(this.paragraph, this.offset, {required this.rows, required this.columns});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the table goes.
  final int offset;

  /// The number of rows, 1 to [maxRows].
  final int rows;

  /// The number of columns, 1 to [maxColumns].
  final int columns;

  /// The most rows of a new table.
  static const int maxRows = 1000;

  /// The most columns of a table, as in Word.
  static const int maxColumns = 63;
}

/// What [WoEditTable] does with the cells of a range ([WoCellRange]).
enum WoTableAction {
  /// Inserts as many rows as the range has above it, as the first of them.
  insertRowsAbove,

  /// Inserts as many rows as the range has below it, as the last of them.
  insertRowsBelow,

  /// Inserts as many columns as the range has cells side by side left of
  /// it.
  insertColumnsLeft,

  /// The same right of it.
  insertColumnsRight,

  /// Deletes the rows; the table, if none is left.
  deleteRows,

  /// Deletes the columns; the table, if none is left.
  deleteColumns,

  /// Deletes the table.
  deleteTable,

  /// Merges the cells into one.
  mergeCells,

  /// Makes the columns equally wide (of a single cell: all columns).
  distributeColumns,

  /// Deletes what is in the cells; the cells stay.
  clearCells,
}

/// Changes the table around the cells from [start] to [end] (see
/// [WoDocumentTables.cellRange]); the offsets do not matter. Throws a
/// [WoDocxException] if the two are not in the same table.
///
/// - New rows and cells look like the ones beside them (height, header row,
///   background, borders, paragraph formatting). A new row inside a
///   vertically merged cell belongs to it.
/// - New columns are as wide as the ones of the range. If the table gets
///   wider than the text area with them, all its columns get narrower (Word
///   lets it stick out when it is told to insert a column by a program). A
///   cell that the new column goes through gets wider.
/// - Merged cells keep the content of all of them, cell by cell, without
///   the empty ones. Whole rows merged become one row.
/// - The caret goes into the first new cell, into the merged one, or into
///   the cell that takes the place of deleted ones.
final class WoEditTable extends WoEdit {
  /// Creates the edit.
  const WoEditTable(this.start, this.end, this.action);

  /// A place in the cell at one corner of the range.
  final WoTextPoint start;

  /// A place in the cell at the opposite corner.
  final WoTextPoint end;

  /// What is done.
  final WoTableAction action;
}

/// Splits the cell around [at] into [columns] side by side and [rows] one
/// below the other; its content stays in the first one. The other cells of
/// its row stay as they are (merged over the new rows).
final class WoSplitCell extends WoEdit {
  /// Creates the edit.
  const WoSplitCell(this.at, {required this.rows, required this.columns});

  /// A place in the cell.
  final WoTextPoint at;

  /// The number of rows, 1 to [maxRows].
  final int rows;

  /// The number of columns; the table may get [WoInsertTable.maxColumns].
  final int columns;

  /// The most rows a cell is split into.
  static const int maxRows = 100;
}

/// Gives the grid columns of the table around [at] the [widths] (twips, one
/// for every one of [WoCellRange.columnWidths], none below [minimum]).
final class WoSetColumnWidths extends WoEdit {
  /// Creates the edit.
  const WoSetColumnWidths(this.at, this.widths);

  /// A place in the table.
  final WoTextPoint at;

  /// The widths.
  final List<int> widths;

  /// The least width of a column.
  static const int minimum = 60;
}

/// Which borders [WoCellSettings.borders] sets.
enum WoCellBorders {
  /// No borders at all.
  none,

  /// All edges of all cells.
  all,

  /// The edges around the range.
  outside,

  /// The edges between the cells of the range.
  inside,

  /// The top edge of the range.
  top,

  /// The bottom edge of the range.
  bottom,

  /// The left edge of the range.
  left,

  /// The right edge of the range.
  right,
}

/// Formatting that [WoFormatCells] gives to table cells; null leaves a
/// property as it is.
class WoCellSettings {
  /// Creates the settings.
  const WoCellSettings({this.shading, this.borders, this.verticalAlignment});

  /// The background as `RRGGBB`, `none` for none.
  final String? shading;

  /// The borders to set: single lines of half a point (except
  /// [WoCellBorders.none], which removes them). The other borders stay.
  final WoCellBorders? borders;

  /// `top`, `center` or `bottom`.
  final String? verticalAlignment;
}

/// Gives the cells from [start] to [end] (see [WoEditTable]) the formatting
/// [settings].
final class WoFormatCells extends WoEdit {
  /// Creates the edit.
  const WoFormatCells(this.start, this.end, this.settings);

  /// A place in the cell at one corner of the range.
  final WoTextPoint start;

  /// A place in the cell at the opposite corner.
  final WoTextPoint end;

  /// The formatting.
  final WoCellSettings settings;
}

extension on WoDocument {
  // ---- a new table

  WoChange _insertTable(WoInsertTable edit) {
    if (edit.rows < 1 || edit.rows > WoInsertTable.maxRows || edit.columns < 1 || edit.columns > WoInsertTable.maxColumns) {
      throw WoDocxException('a table of ${edit.rows} rows and ${edit.columns} columns');
    }
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    final XmlNode? parentNode = p.parent;
    if (parentNode is! XmlElement) throw const WoDocxException('the paragraph is not in the document');
    final XmlElement parent = parentNode;
    _editRoot = _rootOf(parent);
    final int available = _widthFor(edit.paragraph);
    final bool nested = _cellsAround(p).isNotEmpty;
    final String style = _tableGridStyle();
    final int start = parent.children.indexOf(p);

    // the paragraph after the table, and what goes before it
    final XmlElement after = p.copy();
    parent.children[start] = after;
    final List<XmlNode> nodes = <XmlNode>[];
    if (edit.offset > 0) {
      // split as Enter does; the first part keeps the paragraph id
      final XmlElement first = after;
      final XmlElement second = _newParagraph(first);
      final XmlElement? pPr = _childW(first, 'pPr');
      if (pPr != null) {
        second.children.add(pPr.copy());
        _removeChildrenW(pPr, 'sectPr');
      }
      _splitContent(first, edit.offset, second);
      _recorder?.insertMark(first);
      nodes.addAll(<XmlNode>[first, second]);
      parent.children.insert(start + 1, second);
    } else {
      final XmlElement? previous =
          parent.children.take(start).whereType<XmlElement>().lastOrNull;
      if (previous != null && _isW(previous, 'tbl')) {
        final XmlElement between = _blankLike(after, after);
        nodes.add(between);
        _recorder?.insertMark(between);
        parent.children.insert(start, between);
      }
      nodes.add(after);
    }

    final XmlElement model = nodes.last as XmlElement;
    final XmlElement table = _newW(parent, 'tbl');
    parent.children.insert(parent.children.indexOf(model), table);
    nodes.insert(nodes.length - 1, table);
    final XmlElement tblPr = _newW(table, 'tblPr');
    table.children.add(tblPr);
    tblPr.children.add(_newW(table, 'tblStyle', val: style));
    tblPr.children.add(_newW(table, 'tblW')
      ..attributes.addAll(<XmlAttribute>[_newAttrW(table, 'w', '0'), _newAttrW(table, 'type', 'auto')]));
    // header row, first column, banded rows (for a table style chosen later)
    final XmlElement look = _newW(table, 'tblLook', val: '04A0');
    for (final (String name, String value) in <(String, String)>[
      ('firstRow', '1'), ('lastRow', '0'), ('firstColumn', '1'), ('lastColumn', '0'), ('noHBand', '0'), ('noVBand', '1'), //
    ]) {
      _setAttrW(look, name, value);
    }
    tblPr.children.add(look);
    for (int r = 0; r < edit.rows; r++) {
      final XmlElement tr = _newW(table, 'tr');
      table.children.add(tr);
      for (int c = 0; c < edit.columns; c++) {
        final XmlElement tc = _newW(tr, 'tc');
        tr.children.add(tc);
        tc.children.add(_newW(tc, 'tcPr'));
        tc.children.add(_blankLike(model, tc));
      }
      _recorder?.insertRow(tr);
    }
    _changed(parent);
    // Before Word 2013 the text of the cells is in line with the text
    // around the table, which is wider by the margins of the cells.
    int width = available;
    final XmlElement firstCell = _childrenW(_childW(table, 'tr')!, 'tc').first;
    if (formats.compatibilityMode < 15 && !nested) {
      final WoCellFormat format = formats.cellFormat(WoTableCell._(this, firstCell));
      width += format.marginLeft + format.marginRight;
    }
    final _TableGrid grid = _TableGrid(table);
    grid.widths
      ..clear()
      ..addAll(_equalWidths(max(width, edit.columns * WoSetColumnWidths.minimum), edit.columns));
    grid.write();
    return WoChange._(this, edit, parent, start, <XmlNode>[p], nodes, (0, 0), (0, 0),
        fixedCaret: (paragraph: _firstParagraph(firstCell), offset: 0),
        undoneCaret: (paragraph: edit.paragraph, offset: edit.offset));
  }

  static List<int> _equalWidths(int width, int columns) => <int>[
        for (int c = 0; c < columns; c++) width * (c + 1) ~/ columns - width * c ~/ columns,
      ];

  // The width of the text area around [paragraph]: of the table cell or of
  // the section it is in. (Text columns: M8.5.)
  int _widthFor(WoParagraph paragraph) {
    final ({XmlElement table, XmlElement row, XmlElement cell})? around = _cellsAround(paragraph._element).firstOrNull;
    if (around != null) {
      final _TableGrid grid = _TableGrid(around.table);
      for (final _GridRow row in grid.rows) {
        for (final _GridCell cell in row.cells) {
          if (!identical(cell.element, around.cell)) continue;
          final WoCellFormat format = formats.cellFormat(WoTableCell._(this, around.cell));
          return grid.widthOf(cell.start, cell.end) - format.marginLeft - format.marginRight;
        }
      }
    }
    return _sectionWidth(paragraph);
  }

  // The width of the text area of the section of [paragraph]; for a header
  // or footer of the first section that has it.
  int _sectionWidth(WoParagraph paragraph) {
    final WoSectionProperties section = _sectionFor(paragraph);
    return (section.pageWidth ?? _defaultSectionWidth) -
        max<int>(0, section.marginLeft ?? _defaultSectionMargin) -
        max<int>(0, section.marginRight ?? _defaultSectionMargin);
  }

  // The height of the text area, in the same way.
  int _sectionHeight(WoParagraph paragraph) {
    final WoSectionProperties section = _sectionFor(paragraph);
    return max(
        1440,
        (section.pageHeight ?? 16838) -
            (section.marginTop ?? _defaultSectionMargin).abs() -
            (section.marginBottom ?? _defaultSectionMargin).abs());
  }

  WoSectionProperties _sectionFor(WoParagraph paragraph) {
    final List<WoSection> all = sections;
    final String part = partOf(paragraph);
    final int index = part == mainPart || noteOf(paragraph) != null
        ? sectionIndexOf(paragraph)
        : all.indexWhere((WoSection s) =>
            s.properties.headerParts.containsValue(part) || s.properties.footerParts.containsValue(part));
    return all[index < 0 ? all.length - 1 : index].properties;
  }

  // The id of the style "Table Grid", added if the document has none.
  String _tableGridStyle() {
    final String? found = formats._styleIdByName('table', 'Table Grid');
    if (found != null) return found;
    final (String part, XmlElement root) = _stylesRoot();
    final Set<String> ids = <String>{for (final XmlElement s in _childrenW(root, 'style')) ?_attrW(s, 'styleId')};
    String id = 'TableGrid';
    for (int n = 1; ids.contains(id); n++) {
      id = 'TableGrid$n';
    }
    final String? base = formats._defaultStyles['table'];
    // Without a default table style the cell margins come with this one: a
    // default style added would change the other tables of the document.
    final String margins = base != null
        ? ''
        : '<w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/>'
            '<w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar>';
    final String borders = <String>[
      for (final String edge in <String>['top', 'left', 'bottom', 'right', 'insideH', 'insideV'])
        '<w:$edge w:val="single" w:sz="4" w:space="0" w:color="auto"/>',
    ].join();
    _addStyles(
        root,
        '<w:style w:type="table" w:styleId="$id"><w:name w:val="Table Grid"/>'
        '${base == null ? '' : '<w:basedOn w:val="$base"/>'}<w:uiPriority w:val="39"/>'
        '<w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>'
        '<w:tblPr><w:tblBorders>$borders</w:tblBorders>$margins</w:tblPr></w:style>');
    package.markXmlChanged(part);
    _formats = null;
    return id;
  }

  // ---- paragraphs of new cells

  // The w14 prefix for new elements in [context]. A table is made before it
  // is put into the document: then that of the part edited last counts,
  // see [_editIn].
  String _w14For(XmlElement context) => _ensureW14(_rootOf(context) ?? _editRoot ?? _root);

  // An empty paragraph with a new id, for a place in [context].
  XmlElement _newParagraph(XmlElement context) => _newW(context, 'p')
    ..attributes.add(XmlAttribute(XmlName.parse('${_w14For(context)}:paraId', namespaceUri: woNsW14), newParaId()));

  // An empty paragraph with the formatting of [p] (null: none), but without
  // its section, page break and list.
  XmlElement _blankLike(XmlElement? p, XmlElement context) {
    final XmlElement result = _newParagraph(context);
    final XmlElement? pPr = p == null ? null : _childW(p, 'pPr')?.copy();
    if (pPr == null) return result;
    for (final String local in <String>['sectPr', 'pPrChange', 'pageBreakBefore', 'framePr', 'numPr', 'cnfStyle']) {
      _removeChildrenW(pPr, local);
    }
    final XmlElement? mark = _childW(pPr, 'rPr');
    if (mark != null) {
      for (final String local in <String>['ins', 'del', 'moveFrom', 'moveTo', 'rPrChange']) {
        _removeChildrenW(mark, local);
      }
    }
    if (pPr.childElements.isNotEmpty) result.children.add(pPr);
    return result;
  }

  // An empty cell like [tc].
  XmlElement _emptyCell(XmlElement tc) {
    final XmlElement result = _newW(tc, 'tc');
    final XmlElement tcPr = _childW(tc, 'tcPr')?.copy() ?? _newW(tc, 'tcPr');
    for (final String local in <String>['cnfStyle', 'gridSpan', 'hMerge', 'vMerge', 'headers', 'cellIns', 'cellDel', 'cellMerge', 'tcPrChange']) {
      _removeChildrenW(tcPr, local);
    }
    result.children.add(tcPr);
    result.children.add(_blankLike(_childW(tc, 'p'), tc));
    return result;
  }

  // Leaves an empty paragraph in [tc].
  void _clearCell(XmlElement tc) {
    final XmlElement blank = _blankLike(_childW(tc, 'p'), tc);
    tc.children.removeWhere((XmlNode n) => !_isW(n, 'tcPr'));
    tc.children.add(blank);
  }

  WoParagraph _firstParagraph(XmlElement tc) => WoParagraph._(
      this, _childW(tc, 'p') ?? tc.descendantElements.firstWhere((XmlElement e) => _isW(e, 'p')));

  // ---- editing

  // Lets [change] edit a copy of [table] put in its place; it returns the
  // cell the caret goes to, null to leave the caret where it was ([caret]).
  WoChange _recordTable(WoEdit edit, XmlElement table, WoTextPoint caret, XmlElement? Function(XmlElement copy) change) {
    final XmlElement parent = table.parent! as XmlElement;
    final int start = parent.children.indexOf(table);
    final XmlElement copy = table.copy();
    final Map<XmlElement, XmlElement> moved = Map<XmlElement, XmlElement>.identity();
    final Iterator<XmlElement> copies = copy.descendantElements.iterator;
    for (final XmlElement e in table.descendantElements) {
      copies.moveNext();
      if (_isW(e, 'p')) moved[e] = copies.current;
    }
    parent.children[start] = copy;
    final XmlElement? cell;
    try {
      cell = change(copy);
    } catch (_) {
      parent.children[start] = table;
      rethrow;
    }
    _changed(parent);
    return WoChange._(this, edit, parent, start, <XmlNode>[table], <XmlNode>[copy], (0, 0), (0, 0),
        fixedCaret: cell == null
            ? (paragraph: WoParagraph._(this, moved[caret.paragraph._element]!), offset: caret.offset)
            : (paragraph: _firstParagraph(cell), offset: 0),
        undoneCaret: caret,
        moved: moved);
  }

  WoCellRange _rangeOf(WoTextPoint a, WoTextPoint b) =>
      cellRange(a.paragraph, b.paragraph) ?? (throw const WoDocxException('the text is not in one table'));

  WoChange _editTable(WoEditTable edit) {
    final WoCellRange range = _rangeOf(edit.start, edit.end);
    final XmlElement table = range.table._element;
    final WoTextPoint caret = edit.end;
    final (int, int) rows = range._rows;
    WoChange record(XmlElement? Function(_TableGrid grid) change) => _recordTable(edit, table, caret, (XmlElement copy) {
          final _TableGrid grid = _TableGrid(copy);
          final XmlElement? cell = change(grid);
          grid.write();
          return cell == null ? null : _visibleCell(grid, cell);
        });
    switch (edit.action) {
      case WoTableAction.insertRowsAbove:
      case WoTableAction.insertRowsBelow:
        final bool below = edit.action == WoTableAction.insertRowsBelow;
        return record((_TableGrid grid) => _insertRows(grid, below ? rows.$2 : rows.$1, rows.$2 - rows.$1 + 1, below: below)
            .firstNewCell(range.firstColumn)
            .element);
      case WoTableAction.insertColumnsLeft:
      case WoTableAction.insertColumnsRight:
        final int limit = _tableLimit(table);
        return record((_TableGrid grid) =>
            _insertColumns(grid, range, rows.$1, limit, right: edit.action == WoTableAction.insertColumnsRight));
      case WoTableAction.deleteRows:
        if (rows.$1 == 0 && rows.$2 == range.rowCount - 1) return _deleteTable(edit, table, caret);
        if (_deleteRecorded(edit, table, caret, rows) case final WoChange change) return change;
        return record((_TableGrid grid) {
          for (int r = rows.$1; r <= rows.$2; r++) {
            grid.table.children.remove(grid.rows[r].element);
          }
          grid.rows.removeRange(rows.$1, rows.$2 + 1);
          final int r = min(rows.$1, grid.rows.length - 1);
          return _cellAtOrBefore(grid.rows[r], range.firstColumn);
        });
      case WoTableAction.deleteColumns:
        if (range.firstColumn == 0 && range.lastColumn >= range.columnWidths.length - 1) {
          return _deleteTable(edit, table, caret);
        }
        final int count = range.lastColumn - range.firstColumn + 1;
        // rows that have no other cells go
        if (range._grid.rows.every((_GridRow row) =>
            row.cells.every((_GridCell c) => c.start >= range.firstColumn && c.end <= range.lastColumn + 1))) {
          return _deleteTable(edit, table, caret);
        }
        return record((_TableGrid grid) {
          int caretRow = rows.$1;
          for (int r = grid.rows.length - 1; r >= 0; r--) {
            final _GridRow row = grid.rows[r];
            for (final _GridCell cell in row.cells.toList()) {
              final int inside = min(cell.end, range.lastColumn + 1) - max(cell.start, range.firstColumn);
              if (inside > 0) {
                if (inside == cell.span) {
                  row.element.children.remove(cell.element);
                  row.cells.remove(cell);
                  continue;
                }
                if (cell.start > range.firstColumn) cell.start = range.firstColumn;
                cell.span -= inside;
              } else if (cell.start > range.lastColumn) {
                cell.start -= count;
              }
            }
            if (row.cells.isEmpty) {
              grid.table.children.remove(row.element);
              grid.rows.removeAt(r);
              if (r < caretRow) caretRow--;
            }
          }
          grid.widths.removeRange(range.firstColumn, min(range.lastColumn + 1, grid.widths.length));
          return _cellAtOrBefore(grid.rows[min(caretRow, grid.rows.length - 1)], range.firstColumn);
        });
      case WoTableAction.deleteTable:
        return _deleteTable(edit, table, caret);
      case WoTableAction.mergeCells:
        if (range.cells.length < 2) throw const WoDocxException('there is only one cell to merge');
        return record((_TableGrid grid) => _mergeCells(grid, range));
      case WoTableAction.distributeColumns:
        return record((_TableGrid grid) {
          final int from = range.isSingleCell ? 0 : range.firstColumn;
          final int to = range.isSingleCell ? grid.widths.length : range.lastColumn + 1;
          final List<int> widths = _equalWidths(grid.widthOf(from, to), to - from);
          grid.widths.replaceRange(from, to, widths);
          return null;
        });
      case WoTableAction.clearCells:
        return _recordTable(edit, table, caret, (XmlElement copy) {
          final _TableGrid grid = _TableGrid(copy);
          XmlElement? first;
          for (int r = range.firstRow; r <= range.lastRow; r++) {
            for (final _GridCell cell in grid.rows[r].cells) {
              if (cell.end <= range.firstColumn || cell.start > range.lastColumn) continue;
              final _ChangeRecorder? recorder = _recorder;
              final Iterable<XmlElement> paragraphs = _childrenW(cell.element, 'p');
              if (recorder == null || paragraphs.isEmpty) {
                _clearCell(cell.element);
              } else {
                recorder.deleteAcross(paragraphs.first, 0, paragraphs.last, _lengthOf(paragraphs.last));
              }
              first ??= cell.element;
            }
          }
          return first;
        });
    }
  }

  // [tc], or the first of the cells it is merged with.
  static XmlElement _visibleCell(_TableGrid grid, XmlElement tc) {
    for (int r = 0; r < grid.rows.length; r++) {
      for (final _GridCell cell in grid.rows[r].cells) {
        if (identical(cell.element, tc)) return grid.rows[grid.block(r, cell).$1].at(cell.start)!.element;
      }
    }
    return tc;
  }

  static XmlElement _cellAtOrBefore(_GridRow row, int column) =>
      (row.at(column) ?? (row.cells.last.start < column ? row.cells.last : row.cells.first)).element;

  // How wide [table] may get with new columns: as the text area around it,
  // before Word 2013 with the margins of its cells; as it is, if it is
  // wider already.
  int _tableLimit(XmlElement table) {
    final XmlElement cell = _childrenW(table, 'tr').expand((XmlElement tr) => _childrenW(tr, 'tc')).first;
    final ({XmlElement table, XmlElement row, XmlElement cell})? around = _cellsAround(table).firstOrNull;
    int width;
    if (around != null) {
      width = _widthFor(_firstParagraph(around.cell));
    } else {
      width = _sectionWidth(_firstParagraph(cell));
      if (formats.compatibilityMode < 15) {
        final WoCellFormat format = formats.cellFormat(WoTableCell._(this, cell));
        width += format.marginLeft + format.marginRight;
      }
    }
    return max(width, _TableGrid(table).total);
  }

  // Adds [count] rows like row [like] below (or above) it; returns the
  // first of them.
  _GridRow _insertRows(_TableGrid grid, int like, int count, {required bool below}) {
    final _GridRow model = grid.rows[like];
    final int at = below ? like + 1 : like;
    final XmlElement table = grid.table;
    int index = table.children.indexOf(model.element) + (below ? 1 : 0);
    final List<_GridRow> added = <_GridRow>[];
    for (int n = 0; n < count; n++) {
      final XmlElement tr = _newW(table, 'tr');
      final XmlElement? trPr = _childW(model.element, 'trPr')?.copy();
      if (trPr != null) {
        for (final String local in <String>['cnfStyle', 'ins', 'del', 'trPrChange']) {
          _removeChildrenW(trPr, local);
        }
        tr.children.add(trPr);
      }
      final List<_GridCell> cells = <_GridCell>[];
      for (final _GridCell cell in model.cells) {
        final XmlElement tc = _emptyCell(cell.element);
        tr.children.add(tc);
        // inside a merged cell the new one belongs to it
        final bool merged = below ? grid.block(like, cell).$2 > like : grid.continues(like, cell);
        cells.add(_GridCell(tc, cell.start, cell.span, merged ? 'continue' : null));
      }
      added.add(_GridRow(tr, cells));
      table.children.insert(index++, tr);
    }
    grid.rows.insertAll(at, added);
    for (final _GridRow row in added) {
      _recorder?.insertRow(row.element);
    }
    return added.first;
  }

  XmlElement _insertColumns(_TableGrid grid, WoCellRange range, int caretRow, int limit, {required bool right}) {
    final int at = right ? range.lastColumn + 1 : range.firstColumn;
    // one column for every cell of the first row of the range
    final List<int> widths = <int>[
      for (final _GridCell cell in range._cellsOf(range.firstRow)) grid.widthOf(cell.start, cell.end),
    ];
    if (grid.widths.length + widths.length > WoInsertTable.maxColumns) {
      throw const WoDocxException('a table has at most ${WoInsertTable.maxColumns} columns');
    }
    // what stands beside the new cells, taken before the columns move
    final List<_GridCell?> models = <_GridCell?>[
      for (final _GridRow row in grid.rows) _beside(row, at, right: right),
    ];
    for (final int width in widths.reversed) {
      grid.insertColumn(at, width, split: false);
    }
    final int count = widths.length;
    XmlElement? caret;
    for (int r = 0; r < grid.rows.length; r++) {
      final _GridRow row = grid.rows[r];
      final _GridCell? model = models[r];
      // no cell there: the row ends before, or a cell has got wider
      if (model == null) continue;
      final int index = row.cells.indexOf(model) + (right ? 1 : 0);
      int child = row.element.children.indexOf(model.element) + (right ? 1 : 0);
      for (int n = 0; n < count; n++) {
        final XmlElement tc = _emptyCell(model.element);
        row.element.children.insert(child++, tc);
        row.cells.insert(index + n, _GridCell(tc, at + n, 1, null));
        if (caret == null || r <= caretRow && n == 0) caret = tc;
      }
    }
    // as wide as the text area at most
    final int total = grid.total;
    if (total > limit) {
      int x = 0;
      int scaled = 0;
      for (int c = 0; c < grid.widths.length; c++) {
        x += grid.widths[c];
        final int to = (x * limit / total).round();
        grid.widths[c] = max(WoSetColumnWidths.minimum, to - scaled);
        scaled = to;
      }
    }
    return caret ?? range._cellsOf(range.firstRow).first.element;
  }

  // The cell of [row] that ends ([right]) or starts at the edge [at]; the
  // new cells look like it. Null if a cell goes over the edge or none is
  // there.
  static _GridCell? _beside(_GridRow row, int at, {required bool right}) {
    for (final _GridCell cell in row.cells) {
      if ((right ? cell.end : cell.start) == at) return cell;
    }
    return null;
  }

  XmlElement _mergeCells(_TableGrid grid, WoCellRange range) {
    final int c1 = range.firstColumn;
    final int c2 = range.lastColumn;
    final _GridCell target = grid.rows[range.firstRow].cells.firstWhere((_GridCell c) => c.start >= c1);
    bool isBlank(XmlNode node) => _isW(node, 'p') && _lengthOf(node) == 0;
    final List<XmlNode> content = <XmlNode>[];
    XmlElement? blank;
    final bool wholeRows = grid.rows
        .sublist(range.firstRow, range.lastRow + 1)
        .every((_GridRow row) => row.cells.first.start >= c1 && row.cells.last.end <= c2 + 1);
    for (int r = range.firstRow; r <= range.lastRow; r++) {
      final _GridRow row = grid.rows[r];
      final List<_GridCell> cells = <_GridCell>[
        for (final _GridCell cell in row.cells)
          if (cell.start <= c2 && cell.end > c1) cell,
      ];
      for (final _GridCell cell in cells) {
        final List<XmlNode> nodes = <XmlNode>[
          for (final XmlNode n in cell.element.children)
            if (!_isW(n, 'tcPr')) n,
        ];
        // empty paragraphs go, but for those after a table
        for (int i = 0; i < nodes.length; i++) {
          final XmlNode node = nodes[i];
          if (isBlank(node) && !(i > 0 && _isW(nodes[i - 1], 'tbl'))) {
            blank ??= node as XmlElement;
            continue;
          }
          content.add(node);
        }
        cell.element.children.removeWhere((XmlNode n) => !_isW(n, 'tcPr'));
      }
      if (cells.isEmpty) continue;
      // one cell of every row stays
      final _GridCell kept = cells.first;
      for (final _GridCell cell in cells.skip(1)) {
        row.element.children.remove(cell.element);
        row.cells.remove(cell);
      }
      kept.start = c1;
      kept.span = c2 - c1 + 1;
      if (r == range.firstRow) {
        kept.merge = range.lastRow > range.firstRow && !wholeRows ? 'restart' : null;
      } else if (wholeRows) {
        grid.table.children.remove(row.element);
      } else {
        kept.merge = 'continue';
        kept.element.children.add(_blankLike(null, kept.element));
      }
    }
    if (wholeRows && range.lastRow > range.firstRow) {
      // the height of the row: that of all of them, where given
      int height = 0;
      for (int r = range.firstRow; r <= range.lastRow; r++) {
        height += _int(_childValW(_childW(grid.rows[r].element, 'trPr'), 'trHeight')) ?? 0;
      }
      final XmlElement? trPr = _childW(grid.rows[range.firstRow].element, 'trPr');
      final XmlElement? trHeight = trPr == null ? null : _childW(trPr, 'trHeight');
      if (trHeight != null) _setAttrW(trHeight, 'val', '$height');
      grid.rows.removeRange(range.firstRow + 1, range.lastRow + 1);
    }
    if (content.isEmpty || !_isW(content.last, 'p')) {
      content.add(content.isEmpty && blank != null ? blank : _blankLike(blank, target.element));
    }
    target.element.children.addAll(content);
    return target.element;
  }

  // The table and nothing else; the caret goes to the paragraph after it.
  // Marks the [rows] (from, to) of [table] as deleted, if changes are recorded;
  // null if not, and for rows that the same person has inserted.
  WoChange? _deleteRecorded(WoEdit edit, XmlElement table, WoTextPoint caret, (int, int) rows) {
    final _ChangeRecorder? recorder = _recorder;
    if (recorder == null ||
        _TableGrid(table).rows.sublist(rows.$1, rows.$2 + 1).every((_GridRow r) => recorder.isMyRow(r.element))) {
      return null;
    }
    return _recordTable(edit, table, caret, (XmlElement copy) {
      final _TableGrid grid = _TableGrid(copy);
      for (int r = rows.$1; r <= rows.$2; r++) {
        recorder.deleteRow(grid.rows[r].element);
      }
      return _cellAtOrBefore(grid.rows[rows.$1], 0);
    });
  }

  WoChange _deleteTable(WoEdit edit, XmlElement table, WoTextPoint caret) {
    if (_deleteRecorded(edit, table, caret, (0, _TableGrid(table).rows.length - 1)) case final WoChange change) {
      return change;
    }
    final XmlElement parent = table.parent! as XmlElement;
    final int start = parent.children.indexOf(table);
    XmlElement? paragraphIn(XmlNode node) => _isW(node, 'p')
        ? node as XmlElement
        : node is XmlElement
            ? node.descendantElements.where((XmlElement e) => _isW(e, 'p')).firstOrNull
            : null;
    XmlElement? next;
    for (final XmlNode node in parent.children.skip(start + 1)) {
      if ((next = paragraphIn(node)) != null) break;
    }
    // a file without a paragraph after the table: an empty one takes its
    // place
    final List<XmlNode> after = <XmlNode>[];
    if (next == null) after.add(next = _newParagraph(parent));
    parent.children.removeAt(start);
    parent.children.insertAll(start, after);
    _changed(parent);
    return WoChange._(this, edit, parent, start, <XmlNode>[table], after, (0, 0), (0, 0),
        fixedCaret: (paragraph: WoParagraph._(this, next), offset: 0), undoneCaret: caret);
  }

  WoChange _splitCell(WoSplitCell edit) {
    if (edit.rows < 1 || edit.rows > WoSplitCell.maxRows || edit.columns < 1 || edit.columns > WoInsertTable.maxColumns) {
      throw WoDocxException('a cell split into ${edit.rows} rows and ${edit.columns} columns');
    }
    final WoCellRange range = _rangeOf(edit.at, edit.at);
    return _recordTable(edit, range.table._element, edit.at, (XmlElement copy) {
      final _TableGrid grid = _TableGrid(copy);
      int end = range.lastColumn + 1;
      if (edit.columns > 1) end = _splitIntoColumns(grid, range.firstRow, range.lastRow, range.firstColumn, edit.columns);
      if (edit.rows > 1) _splitIntoRows(grid, range.firstRow, range.lastRow, range.firstColumn, end, edit.rows);
      grid.write();
      return grid.rows[range.firstRow].at(range.firstColumn)!.element;
    });
  }

  // Splits the cells of the rows [first] to [last] that start at the grid
  // column [start] (one, or merged ones) into [count] cells side by side of
  // the same width. Returns the grid column after them.
  int _splitIntoColumns(_TableGrid grid, int first, int last, int start, int count) {
    final _GridCell cell = grid.rows[first].at(start)!;
    final int left = grid.widthOf(0, start);
    final int width = grid.widthOf(start, cell.end);
    if (width < count * WoSetColumnWidths.minimum) throw WoDocxException('the cell is too narrow for $count columns');
    // (new grid columns only come after the ones found before)
    final List<int> starts = <int>[
      start,
      for (int i = 1; i < count; i++) grid.boundary(left + width * i ~/ count),
      0,
    ];
    if (grid.widths.length > WoInsertTable.maxColumns) {
      throw const WoDocxException('a table has at most ${WoInsertTable.maxColumns} columns');
    }
    final int end = starts[count] = cell.end;
    for (int r = first; r <= last; r++) {
      final _GridRow row = grid.rows[r];
      final _GridCell whole = row.at(start)!;
      whole.span = starts[1] - start;
      final int index = row.cells.indexOf(whole);
      final int child = row.element.children.indexOf(whole.element);
      for (int i = 1; i < count; i++) {
        final XmlElement tc = _emptyCell(whole.element);
        row.element.children.insert(child + i, tc);
        row.cells.insert(index + i, _GridCell(tc, starts[i], starts[i + 1] - starts[i], whole.merge));
      }
    }
    return end;
  }

  void _splitIntoRows(_TableGrid grid, int first, int last, int from, int to, int count) {
    final int had = last - first + 1;
    final int added = count - had;
    if (added > 0) {
      // new rows below; the cells beside the split one are merged over them
      final _GridRow model = grid.rows[last];
      final XmlElement? trPr = _childW(model.element, 'trPr');
      final XmlElement? trHeight = trPr == null ? null : _childW(trPr, 'trHeight');
      final int? height = trHeight == null ? null : _int(_attrW(trHeight, 'val'));
      if (height != null) _setAttrW(trHeight!, 'val', '${height ~/ (added + 1)}');
      _insertRows(grid, last, added, below: true);
      for (final _GridCell cell in model.cells) {
        if (cell.start >= from && cell.end <= to) continue;
        cell.merge ??= 'restart';
        for (int r = last + 1; r <= last + added; r++) {
          grid.rows[r].at(cell.start)!.merge = 'continue';
        }
      }
    }
    // the rows of the split cells: one each, the last one gets the rest
    for (int r = first; r <= max(last, first + count - 1); r++) {
      final int part = r - first;
      for (final _GridCell cell in grid.rows[r].cells) {
        if (cell.start < from || cell.end > to) continue;
        cell.merge = part < count ? 'restart' : 'continue';
      }
    }
  }

  // ---- widths and formatting

  WoChange _setColumnWidths(WoSetColumnWidths edit) {
    final WoCellRange range = _rangeOf(edit.at, edit.at);
    if (edit.widths.length != range.columnWidths.length) {
      throw WoDocxException('${edit.widths.length} widths for ${range.columnWidths.length} columns');
    }
    for (final int width in edit.widths) {
      if (width < WoSetColumnWidths.minimum || width > 31680) {
        throw WoDocxException('column width $width is outside ${WoSetColumnWidths.minimum}..31680');
      }
    }
    return _recordTable(edit, range.table._element, edit.at, (XmlElement copy) {
      final _TableGrid grid = _TableGrid(copy);
      grid.widths.setAll(0, edit.widths);
      grid.write();
      return null;
    });
  }

  WoChange _formatCells(WoFormatCells edit) {
    final WoCellSettings settings = edit.settings;
    final String? shading = settings.shading;
    if (shading != null && shading != 'none' && !RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(shading)) {
      throw WoDocxException('shading $shading is not RRGGBB or none');
    }
    final String? vertical = settings.verticalAlignment;
    if (vertical != null && !const <String>{'top', 'center', 'bottom'}.contains(vertical)) {
      throw WoDocxException('vertical alignment $vertical is not top, center or bottom');
    }
    final WoCellRange range = _rangeOf(edit.start, edit.end);
    return _recordTable(edit, range.table._element, edit.end, (XmlElement copy) {
      final _TableGrid grid = _TableGrid(copy);
      for (int r = range.firstRow; r <= range.lastRow; r++) {
        for (final _GridCell cell in grid.rows[r].cells) {
          if (cell.start > range.lastColumn || cell.end <= range.firstColumn) continue;
          final XmlElement tcPr = _cellProperties(cell.element);
          if (shading != null) {
            _removeChildrenW(tcPr, 'shd');
            final XmlElement shd = _ensureChildW(tcPr, 'shd', _tcPrOrder);
            _setAttrW(shd, 'val', 'clear');
            _setAttrW(shd, 'color', 'auto');
            // `auto` also hides the background of the table style
            _setAttrW(shd, 'fill', shading == 'none' ? 'auto' : shading.toUpperCase());
          }
          if (vertical != null) _setAttrW(_ensureChildW(tcPr, 'vAlign', _tcPrOrder), 'val', vertical);
          final WoCellBorders? borders = settings.borders;
          if (borders != null) _setBorders(grid, range, r, cell, borders);
        }
      }
      return null;
    });
  }

  void _setBorders(_TableGrid grid, WoCellRange range, int r, _GridCell cell, WoCellBorders borders) {
    final bool none = borders == WoCellBorders.none;
    // whether the edge is set: one on the outside of the range or inside
    bool sets(WoCellBorders edge, {required bool outer}) => switch (borders) {
          WoCellBorders.none || WoCellBorders.all => true,
          WoCellBorders.outside => outer,
          WoCellBorders.inside => !outer,
          _ => borders == edge && outer,
        };
    if (sets(WoCellBorders.top, outer: r == range.firstRow) && !grid.continues(r, cell)) {
      _setEdge(cell, 'top', none);
      if (none && r > 0) {
        for (final _GridCell above in grid.rows[r - 1].cells) {
          if (above.start < cell.end && above.end > cell.start) _setEdge(above, 'bottom', none);
        }
      }
    }
    if (sets(WoCellBorders.bottom, outer: r == range.lastRow) && grid.block(r, cell).$2 == r) {
      _setEdge(cell, 'bottom', none);
      if (none && r + 1 < grid.rows.length) {
        for (final _GridCell below in grid.rows[r + 1].cells) {
          if (below.start < cell.end && below.end > cell.start) _setEdge(below, 'top', none);
        }
      }
    }
    if (sets(WoCellBorders.left, outer: cell.start == range.firstColumn)) {
      _setEdge(cell, 'left', none);
      final _GridCell? before = none && cell.start > 0 ? grid.rows[r].at(cell.start - 1) : null;
      if (before != null) _setEdge(before, 'right', none);
    }
    if (sets(WoCellBorders.right, outer: cell.end == range.lastColumn + 1)) {
      _setEdge(cell, 'right', none);
      final _GridCell? after = none ? grid.rows[r].at(cell.end) : null;
      if (after != null) _setEdge(after, 'left', none);
    }
  }

  static void _setEdge(_GridCell cell, String edge, bool none) {
    final XmlElement borders = _ensureChildW(_cellProperties(cell.element), 'tcBorders', _tcPrOrder);
    if (edge == 'left') _removeChildrenW(borders, 'start');
    if (edge == 'right') _removeChildrenW(borders, 'end');
    _removeChildrenW(borders, edge);
    final XmlElement border = _ensureChildW(borders, edge, _tcBordersOrder);
    if (none) {
      _setAttrW(border, 'val', 'nil');
      return;
    }
    _setAttrW(border, 'val', 'single');
    _setAttrW(border, 'sz', '4');
    _setAttrW(border, 'space', '0');
    _setAttrW(border, 'color', 'auto');
  }
}
