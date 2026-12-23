// Effective formatting of tables: table styles with their conditional
// formatting (first row, banded rows, …), direct formatting of the table
// and of its cells.

part of '../../wo_docx.dart';

/// The effective formatting of a table as a whole. Distances are in twips.
class WoTableFormat {
  const WoTableFormat._({required this.indent, required this.alignment, required this.borders});

  /// Indent of the left edge (`w:tblInd`); used with [alignment] `left`.
  final int indent;

  /// `left`, `center` or `right` (`w:jc`).
  final String alignment;

  /// The borders ([WoFormats.tableBorders]).
  final WoBorders borders;
}

/// The effective formatting of a table cell: its own, that of the table
/// style for its place in the table, that of the table. Distances are in
/// twips.
class WoCellFormat {
  const WoCellFormat._({
    required this.borders,
    required this.breakTop,
    required this.breakBottom,
    required this.shading,
    required this.marginLeft,
    required this.marginTop,
    required this.marginRight,
    required this.marginBottom,
    required this.verticalAlignment,
  });

  /// The four edges of the cell (`insideH` and `insideV` are null). The
  /// neighbour of an edge may have another border for it; the wider one is
  /// drawn.
  final WoBorders borders;

  /// The top edge where the cell starts a page that the table goes on to:
  /// its own border, else the top border of the table.
  final WoBorder? breakTop;

  /// The bottom edge where the table goes on on the next page.
  final WoBorder? breakBottom;

  /// The background as `RRGGBB`, null for none.
  final String? shading;

  /// Distance of the text from the left edge.
  final int marginLeft;

  /// Distance of the text from the top edge.
  final int marginTop;

  /// Distance of the text from the right edge.
  final int marginRight;

  /// Distance of the text from the bottom edge.
  final int marginBottom;

  /// `top`, `center` or `bottom` (`w:vAlign`).
  final String verticalAlignment;
}

/// The place of a cell in its table.
class _CellPlace {
  _CellPlace(this.table, this.row, this.rows, this.column, this.span, this.isLast);

  final XmlElement table;
  final int row;
  final int rows;

  // The first grid column, the number of them, and whether the cell is the
  // last one of its row.
  final int column;
  final int span;
  final bool isLast;
}

// The rows of a table by element, valid while the table has the same
// children (a table has many rows; counting them for every cell would take
// quadratic time).
class _RowIndex {
  _RowIndex(XmlElement table) : length = table.children.length {
    for (int i = 0; i < table.children.length; i++) {
      final XmlNode node = table.children[i];
      if (!_isW(node, 'tr')) continue;
      rows[node] = (child: i, row: rows.length);
    }
  }

  final int length;
  final Map<XmlNode, ({int child, int row})> rows = Map<XmlNode, ({int child, int row})>.identity();

  static final Expando<_RowIndex> _cache = Expando<_RowIndex>();

  // The index of [row] and the number of rows.
  static ({int row, int rows}) of(XmlElement table, XmlElement row) {
    _RowIndex? index = _cache[table];
    ({int child, int row})? at = index?.rows[row];
    if (index == null || at == null || index.length != table.children.length || !identical(table.children[at.child], row)) {
      index = _cache[table] = _RowIndex(table);
      at = index.rows[row];
    }
    return (row: at?.row ?? 0, rows: index.rows.length);
  }
}

/// Table styles, for [WoFormats].
extension WoTableFormats on WoFormats {
  /// The effective formatting of [table].
  WoTableFormat tableFormat(WoTable table) {
    final XmlElement? direct = _childW(table._element, 'tblPr');
    final List<XmlElement> levels = <XmlElement>[?direct, ..._chain('table', table.styleId, 'tblPr')];
    int? indent;
    String? alignment;
    for (final XmlElement tblPr in levels) {
      final XmlElement? ind = _childW(tblPr, 'tblInd');
      if (ind != null && (_attrW(ind, 'type') ?? 'dxa') == 'dxa') indent ??= _int(_attrW(ind, 'w'));
      alignment ??= _childValW(tblPr, 'jc');
    }
    return WoTableFormat._(
      indent: indent ?? 0,
      alignment: switch (alignment) { 'center' => 'center', 'right' || 'end' => 'right', _ => 'left' },
      borders: tableBorders(table),
    );
  }

  /// The effective formatting of [cell].
  WoCellFormat cellFormat(WoTableCell cell) {
    final XmlElement tc = cell._container;
    final XmlElement? own = _childW(tc, 'tcPr');
    final _CellPlace? place = _placeOf(tc);
    if (place == null) return _cellFormat(own, null, const <String>[]);
    return _cellFormat(own, place, _conditions(place));
  }

  WoCellFormat _cellFormat(XmlElement? own, _CellPlace? place, List<String> conditions) {
    final XmlElement? tblPr = place == null ? null : _childW(place.table, 'tblPr');
    final String? styleId = _childValW(tblPr, 'tblStyle');
    final List<XmlElement> styles = _styleElements('table', styleId);
    // The parts of the style that apply, highest priority first.
    final List<(String, XmlElement)> parts = <(String, XmlElement)>[
      for (final String type in conditions)
        for (final XmlElement style in styles)
          for (final XmlElement part in _childrenW(style, 'tblStylePr'))
            if (_attrW(part, 'type') == type) (type, part),
    ];

    String? shading;
    for (final XmlElement? tcPr in <XmlElement?>[
      own,
      for (final (String, XmlElement) part in parts) _childW(part.$2, 'tcPr'),
      for (final XmlElement style in styles) _childW(style, 'tcPr'),
    ]) {
      final XmlElement? shd = tcPr == null ? null : _childW(tcPr, 'shd');
      if (shd == null) continue;
      shading = _shading(shd, this);
      break;
    }

    final List<XmlElement> margins = <XmlElement>[
      ?(own == null ? null : _childW(own, 'tcMar')),
      for (final (String, XmlElement) part in parts) ..._cellMargins(part.$2),
      ?(tblPr == null ? null : _childW(tblPr, 'tblCellMar')),
      for (final XmlElement style in styles) ..._cellMargins(style),
    ];
    int margin(String edge, String? other, int fallback) {
      for (final XmlElement level in margins) {
        final XmlElement? element = _childW(level, edge) ?? (other == null ? null : _childW(level, other));
        final int? value = element == null || (_attrW(element, 'type') ?? 'dxa') != 'dxa' ? null : _int(_attrW(element, 'w'));
        if (value != null) return value;
      }
      return fallback;
    }

    String align = _childValW(own, 'vAlign') ?? '';
    if (align.isEmpty) {
      for (final (String, XmlElement) part in parts) {
        align = _childValW(_childW(part.$2, 'tcPr'), 'vAlign') ?? '';
        if (align.isNotEmpty) break;
      }
    }
    final ({WoBorders borders, WoBorder? breakTop, WoBorder? breakBottom}) borders =
        _cellBorders(own, place, parts, tblPr, styles);
    return WoCellFormat._(
      borders: borders.borders,
      breakTop: borders.breakTop,
      breakBottom: borders.breakBottom,
      shading: shading,
      // 108 twips: Word's "Normal Table"
      marginLeft: margin('left', 'start', 108),
      marginTop: margin('top', null, 0),
      marginRight: margin('right', 'end', 108),
      marginBottom: margin('bottom', null, 0),
      verticalAlignment: switch (align) { 'center' || 'both' => 'center', 'bottom' => 'bottom', _ => 'top' },
    );
  }

  // The cell margins of a table style or a conditional part of it.
  static List<XmlElement> _cellMargins(XmlElement style) {
    final XmlElement? tcPr = _childW(style, 'tcPr');
    final XmlElement? tblPr = _childW(style, 'tblPr');
    return <XmlElement>[
      ?(tcPr == null ? null : _childW(tcPr, 'tcMar')),
      ?(tblPr == null ? null : _childW(tblPr, 'tblCellMar')),
    ];
  }

  ({WoBorders borders, WoBorder? breakTop, WoBorder? breakBottom}) _cellBorders(XmlElement? own, _CellPlace? place,
      List<(String, XmlElement)> parts, XmlElement? tblPr, List<XmlElement> styles) {
    WoBorder? top;
    WoBorder? left;
    WoBorder? bottom;
    WoBorder? right;
    WoBorder? breakTop;
    WoBorder? breakBottom;
    // Edges of [b] that are still open; those inside the region that the
    // borders are given for take the inside lines.
    void take(WoBorders b, {bool atTop = true, bool atLeft = true, bool atBottom = true, bool atRight = true}) {
      top ??= atTop ? b.top : b.insideH;
      left ??= atLeft ? b.left : b.insideV;
      bottom ??= atBottom ? b.bottom : b.insideH;
      right ??= atRight ? b.right : b.insideV;
    }

    XmlElement? child(XmlElement? parent, String local) => parent == null ? null : _childW(parent, local);
    take(_borders(<XmlElement>[?child(own, 'tcBorders')], this));
    if (place != null) {
      final bool firstRow = place.row == 0;
      final bool lastRow = place.row == place.rows - 1;
      final bool firstColumn = place.column == 0;
      final ({int rows, int columns}) bands = _bandSizes(styles);
      final _TableLook look = _TableLook.of(tblPr);
      for (final (String type, XmlElement part) in parts) {
        final WoBorders b = _borders(<XmlElement>[
          ?child(_childW(part, 'tcPr'), 'tcBorders'),
          ?child(_childW(part, 'tblPr'), 'tblBorders'),
        ], this);
        switch (type) {
          case 'firstRow' || 'lastRow':
            take(b, atLeft: firstColumn, atRight: place.isLast);
          case 'firstCol' || 'lastCol':
            take(b, atTop: firstRow, atBottom: lastRow);
          case 'band1Horz' || 'band2Horz':
            final int r = place.row - (look.firstRow ? 1 : 0);
            take(b,
                atTop: r % bands.rows == 0,
                atBottom: lastRow || r % bands.rows == bands.rows - 1,
                atLeft: firstColumn,
                atRight: place.isLast);
          case 'band1Vert' || 'band2Vert':
            final int c = place.column - (look.firstColumn ? 1 : 0);
            take(b,
                atTop: firstRow,
                atBottom: lastRow,
                atLeft: c % bands.columns == 0,
                atRight: place.isLast || (c + place.span) % bands.columns == 0);
          default:
            take(b);
        }
      }
      final WoBorders whole = _borders(<XmlElement>[
        ?child(tblPr, 'tblBorders'),
        for (final XmlElement style in styles) ...<XmlElement>[
          ?child(_childW(style, 'tcPr'), 'tcBorders'),
          ?child(_childW(style, 'tblPr'), 'tblBorders'),
        ],
      ], this);
      breakTop = top ?? whole.top;
      breakBottom = bottom ?? whole.bottom;
      take(whole,
          atTop: firstRow,
          atBottom: lastRow,
          atLeft: firstColumn,
          atRight: place.isLast);
    }
    return (
      borders: (top: top, left: left, bottom: bottom, right: right, insideH: null, insideV: null),
      breakTop: breakTop ?? top,
      breakBottom: breakBottom ?? bottom,
    );
  }

  // The table styles from [id] down to the one all are based on, nearest
  // first.
  List<XmlElement> _styleElements(String type, String? id) {
    final List<XmlElement> result = <XmlElement>[];
    final Set<String> seen = <String>{};
    String? current = id != null && _styles.containsKey('$type:$id') ? id : _defaultStyles[type];
    while (current != null && seen.add(current)) {
      final XmlElement? style = _styles['$type:$current'];
      if (style == null) break;
      result.add(style);
      current = _childValW(style, 'basedOn');
    }
    return result;
  }

  // The number of rows and columns in a band; 0 if no style gives it (Word
  // then shows no bands, measured).
  static ({int rows, int columns}) _bandSizes(List<XmlElement> styles) {
    int? rows;
    int? columns;
    for (final XmlElement style in styles) {
      final XmlElement? tblPr = _childW(style, 'tblPr');
      rows ??= _int(_childValW(tblPr, 'tblStyleRowBandSize'));
      columns ??= _int(_childValW(tblPr, 'tblStyleColBandSize'));
    }
    return (rows: rows ?? 0, columns: columns ?? 0);
  }

  // Where the cell [tc] is in its table; null if it is in none.
  static _CellPlace? _placeOf(XmlElement tc) {
    final XmlNode? tr = tc.parent;
    if (tr is! XmlElement || !_isW(tr, 'tr')) return null;
    final XmlNode? tbl = tr.parent;
    if (tbl is! XmlElement || !_isW(tbl, 'tbl')) return null;
    final XmlElement? trPr = _childW(tr, 'trPr');
    int column = _int(_childValW(trPr, 'gridBefore')) ?? 0;
    int span = 1;
    bool found = false;
    bool isLast = true;
    for (final XmlElement cell in _childrenW(tr, 'tc')) {
      if (found) {
        isLast = false;
        break;
      }
      span = _int(_childValW(_childW(cell, 'tcPr'), 'gridSpan')) ?? 1;
      if (identical(cell, tc)) {
        found = true;
      } else {
        column += span;
      }
    }
    final ({int row, int rows}) index = _RowIndex.of(tbl, tr);
    return _CellPlace(tbl, index.row, index.rows, column, span, isLast);
  }

  // The conditional formats of the table style that apply at [place],
  // highest priority first (the order as measured in Word: rows before
  // columns, vertical bands before horizontal ones).
  List<String> _conditions(_CellPlace place) {
    final XmlElement? tblPr = _childW(place.table, 'tblPr');
    final List<XmlElement> styles = _styleElements('table', _childValW(tblPr, 'tblStyle'));
    if (!styles.any((XmlElement s) => _childW(s, 'tblStylePr') != null)) return const <String>[];
    final _TableLook look = _TableLook.of(tblPr);
    final bool firstRow = look.firstRow && place.row == 0;
    final bool lastRow = look.lastRow && !firstRow && place.row == place.rows - 1;
    final bool firstColumn = look.firstColumn && place.column == 0;
    final bool lastColumn = look.lastColumn && !firstColumn && place.isLast;
    final ({int rows, int columns}) bands = _bandSizes(styles);
    final int r = place.row - (look.firstRow ? 1 : 0);
    final int c = place.column - (look.firstColumn ? 1 : 0);
    return <String>[
      if (firstRow && firstColumn) 'nwCell',
      if (firstRow && lastColumn) 'neCell',
      if (lastRow && firstColumn) 'swCell',
      if (lastRow && lastColumn) 'seCell',
      if (firstRow) 'firstRow',
      if (lastRow) 'lastRow',
      if (firstColumn) 'firstCol',
      if (lastColumn) 'lastCol',
      if (look.verticalBands && bands.columns > 0 && c >= 0 && !lastColumn)
        (c ~/ bands.columns).isEven ? 'band1Vert' : 'band2Vert',
      if (look.horizontalBands && bands.rows > 0 && r >= 0 && !lastRow)
        (r ~/ bands.rows).isEven ? 'band1Horz' : 'band2Horz',
    ];
  }

  // The properties [local] (`pPr` or `rPr`) that the table style gives to
  // the paragraphs of the cell that holds [paragraph], highest priority
  // first; empty outside tables.
  List<XmlElement> _tableStyleLevels(XmlElement paragraph, String local) {
    XmlNode? node = paragraph.parent;
    while (node is XmlElement && !_isW(node, 'tc')) {
      if (_isW(node, 'body')) return const <XmlElement>[];
      node = node.parent;
    }
    if (node is! XmlElement) return const <XmlElement>[];
    final _CellPlace? place = _placeOf(node);
    if (place == null) return const <XmlElement>[];
    final List<XmlElement> styles = _styleElements('table', _childValW(_childW(place.table, 'tblPr'), 'tblStyle'));
    return <XmlElement>[
      for (final String type in _conditions(place))
        for (final XmlElement style in styles)
          for (final XmlElement part in _childrenW(style, 'tblStylePr'))
            if (_attrW(part, 'type') == type) ?_childW(part, local),
      for (final XmlElement style in styles) ?_childW(style, local),
    ];
  }
}

// Which conditional formats a table uses (`w:tblLook`): by its attributes,
// in older files by the bits of `w:val`.
class _TableLook {
  _TableLook._(this.firstRow, this.lastRow, this.firstColumn, this.lastColumn, this.horizontalBands, this.verticalBands);

  factory _TableLook.of(XmlElement? tblPr) {
    final XmlElement? look = tblPr == null ? null : _childW(tblPr, 'tblLook');
    final int bits = int.tryParse(_attrW(look, 'val') ?? '', radix: 16) ?? 0;
    bool flag(String name, int bit) {
      final String? value = _attrW(look, name);
      return value == null ? bits & bit != 0 : value == '1' || value == 'true' || value == 'on';
    }

    return _TableLook._(flag('firstRow', 0x20), flag('lastRow', 0x40), flag('firstColumn', 0x80),
        flag('lastColumn', 0x100), !flag('noHBand', 0x200), !flag('noVBand', 0x400));
  }

  final bool firstRow;
  final bool lastRow;
  final bool firstColumn;
  final bool lastColumn;
  final bool horizontalBands;
  final bool verticalBands;
}
