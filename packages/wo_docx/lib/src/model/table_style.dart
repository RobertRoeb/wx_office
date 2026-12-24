// The built-in table styles and the options of a table style: choosing a
// style for a table, and samples of the styles for a gallery.

part of '../../wo_docx.dart';

/// Which parts of its style a table uses (`w:tblLook`): the options "Header
/// Row", "Total Row", "Banded Rows", … of Word.
class WoTableLook {
  /// Creates the options, as Word gives them to a new table.
  const WoTableLook({
    this.firstRow = true,
    this.lastRow = false,
    this.firstColumn = true,
    this.lastColumn = false,
    this.horizontalBands = true,
    this.verticalBands = false,
  });

  // By its attributes, in older files by the bits of `w:val`.
  factory WoTableLook._of(XmlElement? tblPr) {
    final XmlElement? look = tblPr == null ? null : _childW(tblPr, 'tblLook');
    final int bits = int.tryParse(_attrW(look, 'val') ?? '', radix: 16) ?? 0;
    bool flag(String name, int bit) {
      final String? value = _attrW(look, name);
      return value == null ? bits & bit != 0 : value == '1' || value == 'true' || value == 'on';
    }

    return WoTableLook(
        firstRow: flag('firstRow', 0x20),
        lastRow: flag('lastRow', 0x40),
        firstColumn: flag('firstColumn', 0x80),
        lastColumn: flag('lastColumn', 0x100),
        horizontalBands: !flag('noHBand', 0x200),
        verticalBands: !flag('noVBand', 0x400));
  }

  /// The first row looks different (header row).
  final bool firstRow;

  /// The last row looks different (total row).
  final bool lastRow;

  /// The first column looks different.
  final bool firstColumn;

  /// The last column looks different.
  final bool lastColumn;

  /// Rows alternate.
  final bool horizontalBands;

  /// Columns alternate.
  final bool verticalBands;

  /// These options with the given ones changed.
  WoTableLook copyWith({
    bool? firstRow,
    bool? lastRow,
    bool? firstColumn,
    bool? lastColumn,
    bool? horizontalBands,
    bool? verticalBands,
  }) =>
      WoTableLook(
        firstRow: firstRow ?? this.firstRow,
        lastRow: lastRow ?? this.lastRow,
        firstColumn: firstColumn ?? this.firstColumn,
        lastColumn: lastColumn ?? this.lastColumn,
        horizontalBands: horizontalBands ?? this.horizontalBands,
        verticalBands: verticalBands ?? this.verticalBands,
      );

  void _write(XmlElement tblPr) {
    final XmlElement look = _ensureChildW(tblPr, 'tblLook', _tblPrOrder);
    final int bits = (firstRow ? 0x20 : 0) |
        (lastRow ? 0x40 : 0) |
        (firstColumn ? 0x80 : 0) |
        (lastColumn ? 0x100 : 0) |
        (horizontalBands ? 0 : 0x200) |
        (verticalBands ? 0 : 0x400);
    _setAttrW(look, 'val', bits.toRadixString(16).padLeft(4, '0').toUpperCase());
    for (final (String name, bool value) in <(String, bool)>[
      ('firstRow', firstRow), ('lastRow', lastRow), ('firstColumn', firstColumn), ('lastColumn', lastColumn), //
      ('noHBand', !horizontalBands), ('noVBand', !verticalBands),
    ]) {
      _setAttrW(look, name, value ? '1' : '0');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is WoTableLook &&
      other.firstRow == firstRow &&
      other.lastRow == lastRow &&
      other.firstColumn == firstColumn &&
      other.lastColumn == lastColumn &&
      other.horizontalBands == horizontalBands &&
      other.verticalBands == verticalBands;

  @override
  int get hashCode => Object.hash(firstRow, lastRow, firstColumn, lastColumn, horizontalBands, verticalBands);
}

/// Formats the table around [at] as a whole; null leaves a property as it
/// is.
///
/// A new [style] takes the place of the borders and backgrounds set by hand
/// for the table and its cells, which would hide it (Word asks for that with
/// "Apply and clear formatting"); the formatting of the text stays. A style
/// of [woBuiltInTableStyles] that the document lacks is added to it.
///
/// ```dart
/// document.apply(WoFormatTable((paragraph: p, offset: 0), style: 'Grid Table 4 Accent 1', headerRows: 1));
/// ```
final class WoFormatTable extends WoEdit {
  /// Creates the edit.
  const WoFormatTable(this.at, {this.style, this.look, this.headerRows});

  /// A place in the table.
  final WoTextPoint at;

  /// The name of the table style.
  final String? style;

  /// The parts of the style that are used.
  final WoTableLook? look;

  /// How many rows from the first one on are repeated on every page the
  /// table goes on to, 0 for none.
  final int? headerRows;
}

/// The names of the built-in table styles that [WoFormatTable] can add to a
/// document, as Word writes them: seven without colour, then families of
/// seven, one in grey and one for each accent colour of the theme.
final List<String> woBuiltInTableStyles = List<String>.unmodifiable(<String>[
  'Table Grid', 'Grid Table Light', 'Plain Table 1', 'Plain Table 2', 'Plain Table 4', 'List Table 2', //
  'List Table 6 Colorful',
  for (final String family in _tableStyleFamilies) ...<String>[
    family,
    for (int accent = 1; accent <= 6; accent++) '$family Accent $accent',
  ],
]);

const List<String> _tableStyleFamilies = <String>[
  'Grid Table 1 Light', 'Grid Table 4', 'Grid Table 5 Dark', 'List Table 3', //
];

/// How one cell of a [WoTableStyleSample] looks.
typedef WoSampleCell = ({WoCellFormat cell, WoRunFormat text});

/// A table of five rows and columns in a table style, for a preview.
class WoTableStyleSample {
  WoTableStyleSample._(this.rows);

  /// The cells, row by row.
  final List<List<WoSampleCell>> rows;
}

/// Order of the children of `w:tblPr` (CT_TblPr).
const List<String> _tblPrOrder = <String>[
  'tblStyle', 'tblpPr', 'tblOverlap', 'bidiVisual', 'tblStyleRowBandSize', 'tblStyleColBandSize', 'tblW', 'jc', //
  'tblCellSpacing', 'tblInd', 'tblBorders', 'shd', 'tblLayout', 'tblCellMar', 'tblLook', 'tblCaption',
  'tblDescription', 'tblPrChange',
];

/// The style of a table.
extension WoTableStyles on WoTable {
  /// The parts of the table style that the table uses.
  WoTableLook get look => WoTableLook._of(_childW(_element, 'tblPr'));

  /// The name of the table style as in the document, null if the table has
  /// none (or one that is missing).
  String? get styleName {
    final XmlElement? style = document.formats._styles['table:$styleId'];
    return style == null ? null : _childValW(style, 'name') ?? styleId;
  }

  /// How many rows from the first one on are repeated on every page.
  int get headerRows => rows.takeWhile((WoTableRow row) => row.isHeader).length;
}

/// Samples of the built-in table styles.
extension WoTableStyleSamples on WoDocument {
  /// The [woBuiltInTableStyles] by name, in the colours of the theme of this
  /// document, with the options [look].
  Map<String, WoTableStyleSample> tableStyleSamples({WoTableLook look = const WoTableLook()}) {
    // a real table in a document of its own, so that the samples look like
    // tables do
    final WoDocument sample = WoDocument.blank();
    final WoTextPoint start = (paragraph: sample.body.paragraphs.first, offset: 0);
    WoTextPoint at = sample.apply(WoInsertTable(start.paragraph, 0, rows: 5, columns: 5)).caret;
    final Map<String, WoTableStyleSample> result = <String, WoTableStyleSample>{};
    for (final String name in woBuiltInTableStyles) {
      at = sample.apply(WoFormatTable(at, style: name, look: look)).caret;
      final WoFormats formats = sample.formats;
      formats._themeColours.addAll(this.formats._themeColours);
      final WoTable table = sample.body.blocks.whereType<WoTable>().first;
      result[name] = WoTableStyleSample._(<List<WoSampleCell>>[
        for (final WoTableRow row in table.rows)
          <WoSampleCell>[
            for (final WoTableCell cell in row.cells)
              (cell: formats.cellFormat(cell), text: formats.paragraphMarkFormat(cell.paragraphs.first)),
          ],
      ]);
    }
    return result;
  }
}

// A colour of a style: of the theme, made lighter or darker.
typedef _StyleColour = ({String theme, int? tint, int? shade});

extension on WoDocument {
  WoChange _formatTable(WoFormatTable edit) {
    final WoCellRange range = _rangeOf(edit.at, edit.at);
    final int? headerRows = edit.headerRows;
    if (headerRows != null && (headerRows < 0 || headerRows > range.rowCount)) {
      throw WoDocxException('$headerRows header rows of ${range.rowCount} rows');
    }
    final String? name = edit.style;
    final String? style = name == null ? null : _tableStyle(name);
    return _recordTable(edit, range.table._element, edit.at, (XmlElement table) {
      XmlElement? tblPr = _childW(table, 'tblPr');
      if (tblPr == null) {
        tblPr = _newW(table, 'tblPr');
        table.children.insert(0, tblPr);
      }
      if (style != null) {
        _setAttrW(_ensureChildW(tblPr, 'tblStyle', _tblPrOrder), 'val', style);
        _removeChildrenW(tblPr, 'tblBorders');
        _removeChildrenW(tblPr, 'shd');
        for (final XmlElement row in _childrenW(table, 'tr')) {
          final XmlElement? exceptions = _childW(row, 'tblPrEx');
          if (exceptions != null) {
            _removeChildrenW(exceptions, 'tblBorders');
            _removeChildrenW(exceptions, 'shd');
            if (exceptions.childElements.isEmpty) row.children.remove(exceptions);
          }
          for (final XmlElement cell in _childrenW(row, 'tc')) {
            final XmlElement? tcPr = _childW(cell, 'tcPr');
            if (tcPr == null) continue;
            _removeChildrenW(tcPr, 'tcBorders');
            _removeChildrenW(tcPr, 'shd');
          }
        }
      }
      edit.look?._write(tblPr);
      if (headerRows != null) {
        int n = 0;
        for (final XmlElement row in _childrenW(table, 'tr')) {
          final bool header = n++ < headerRows;
          final XmlElement? trPr = header ? _rowProperties(row) : _childW(row, 'trPr');
          if (trPr == null) continue;
          _removeChildrenW(trPr, 'tblHeader');
          if (header) {
            _ensureChildW(trPr, 'tblHeader', _trPrOrder);
          } else if (trPr.childElements.isEmpty) {
            row.children.remove(trPr);
          }
        }
      }
      return null;
    });
  }

  // The id of the table style [name], which is added to the styles if it is
  // a built-in one that the document lacks.
  String _tableStyle(String name) {
    final String? found = formats._styleIdByName('table', name);
    if (found != null) return found;
    final String? known =
        woBuiltInTableStyles.where((String s) => s.toLowerCase() == name.toLowerCase()).firstOrNull;
    if (known == null) throw WoDocxException('the document has no table style "$name"');
    if (known == 'Table Grid') return _tableGridStyle();

    final (String part, XmlElement root) = _stylesRoot();
    final Set<String> ids = <String>{for (final XmlElement s in _childrenW(root, 'style')) ?_attrW(s, 'styleId')};
    // as Word names them: GridTable4-Accent1
    final String wanted =
        known == 'Grid Table Light' ? 'TableGridLight' : known.replaceFirst(' Accent ', '-Accent').replaceAll(' ', '');
    String id = wanted;
    for (int n = 1; ids.contains(id); n++) {
      id = '$wanted$n';
    }
    _addStyles(root, _tableStyleXml(known, id));
    package.markXmlChanged(part);
    _formats = null;
    return id;
  }

  // The style as Word defines it.
  String _tableStyleXml(String name, String id) {
    final Match? accent = RegExp(r'^(.*) Accent ([1-6])$').firstMatch(name);
    final String family = accent?.group(1) ?? name;
    final String theme = accent == null ? 'text1' : 'accent${accent.group(2)}';

    // the value, for programs that do not know the theme, and its place in
    // the theme (not in a document without one)
    String colour(_StyleColour c, String attribute, String themeAttribute, String prefix) {
      final String own = formats._themeNames[c.theme] ?? c.theme;
      final String? inTheme = formats._themeColours[own];
      final String base = inTheme ?? _officeColours[c.theme]!;
      String hex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
      return 'w:$attribute="${WoFormats._tinted(base, tint: c.tint, shade: c.shade)}"'
          '${inTheme == null ? '' : ' w:$themeAttribute="${c.theme}"'}'
          '${inTheme == null || c.tint == null ? '' : ' w:${prefix}Tint="${hex(c.tint!)}"'}'
          '${inTheme == null || c.shade == null ? '' : ' w:${prefix}Shade="${hex(c.shade!)}"'}';
    }

    _StyleColour own([int? tint]) => (theme: theme, tint: tint, shade: null);
    _StyleColour white([int? shade]) => (theme: 'background1', tint: null, shade: shade);

    String edges(String names, _StyleColour c, {String line = 'single', int size = 4}) => <String>[
          for (final String edge in names.split(' '))
            '<w:$edge w:val="$line" w:sz="$size" w:space="0" ${colour(c, 'color', 'themeColor', 'theme')}/>',
        ].join();
    String fill(_StyleColour c) =>
        '<w:shd w:val="clear" w:color="auto" ${colour(c, 'fill', 'themeFill', 'themeFill')}/>';
    // the formatting of a part of the table
    String part(String type, {bool bold = false, bool light = false, String borders = '', String shading = ''}) {
      final String text = '${bold ? '<w:b/><w:bCs/>' : ''}'
          '${light ? '<w:color ${colour(white(), 'val', 'themeColor', 'theme')}/>' : ''}';
      return '<w:tblStylePr w:type="$type">'
          '${text.isEmpty ? '' : '<w:rPr>$text</w:rPr>'}<w:tblPr/>'
          '<w:tcPr>${borders.isEmpty ? '' : '<w:tcBorders>$borders</w:tcBorders>'}$shading</w:tcPr></w:tblStylePr>';
    }

    String bands(String shading) => part('band1Vert', shading: shading) + part('band1Horz', shading: shading);
    final String boldColumns = part('firstCol', bold: true) + part('lastCol', bold: true);
    const String all = 'top left bottom right insideH insideV';
    const String noInside = '<w:insideH w:val="nil"/><w:insideV w:val="nil"/>';

    final (String borders, String cells, String parts) = switch (family) {
      'Grid Table Light' => (edges(all, white(0xBF)), '', ''),
      'Plain Table 1' => (
          edges(all, white(0xBF)),
          '',
          part('firstRow', bold: true) +
              part('lastRow', bold: true, borders: edges('top', white(0xBF), line: 'double')) +
              boldColumns +
              bands(fill(white(0xF2))),
        ),
      'Plain Table 2' => (
          edges('top bottom', own(0x80)),
          '',
          part('firstRow', bold: true, borders: edges('bottom', own(0x80))) +
              part('lastRow', bold: true, borders: edges('top', own(0x80))) +
              boldColumns +
              part('band1Vert', borders: edges('left right', own(0x80))) +
              part('band2Vert', borders: edges('left right', own(0x80))) +
              part('band1Horz', borders: edges('top bottom', own(0x80))),
        ),
      'Plain Table 4' => (
          '',
          '',
          part('firstRow', bold: true) + part('lastRow', bold: true) + boldColumns + bands(fill(white(0xF2))),
        ),
      'List Table 2' => (
          edges('top bottom insideH', own(0x99)),
          '',
          part('firstRow', bold: true) + part('lastRow', bold: true) + boldColumns + bands(fill(own(0x33))),
        ),
      'List Table 6 Colorful' => (
          edges('top bottom', own()),
          '',
          part('firstRow', bold: true, borders: edges('bottom', own())) +
              part('lastRow', bold: true, borders: edges('top', own(), line: 'double')) +
              boldColumns +
              bands(fill(own(0x33))),
        ),
      'Grid Table 1 Light' => (
          edges(all, own(0x66)),
          '',
          part('firstRow', bold: true, borders: edges('bottom', own(0x99), size: 12)) +
              part('lastRow', bold: true, borders: edges('top', own(0x99), line: 'double', size: 2)) +
              boldColumns,
        ),
      'Grid Table 4' => (
          edges(all, own(0x99)),
          '',
          part('firstRow',
                  bold: true,
                  light: true,
                  borders: edges('top left bottom right', own()) + noInside,
                  shading: fill(own())) +
              part('lastRow', bold: true, borders: edges('top', own(), line: 'double')) +
              boldColumns +
              bands(fill(own(0x33))),
        ),
      'Grid Table 5 Dark' => (
          edges(all, white()),
          fill(own(0x33)),
          part('firstRow',
                  bold: true,
                  light: true,
                  borders: edges('top left right', white()) + noInside,
                  shading: fill(own())) +
              part('lastRow',
                  bold: true,
                  light: true,
                  borders: edges('left bottom right', white()) + noInside,
                  shading: fill(own())) +
              part('firstCol',
                  bold: true,
                  light: true,
                  borders: '${edges('top left bottom', white())}<w:insideV w:val="nil"/>',
                  shading: fill(own())) +
              part('lastCol',
                  bold: true,
                  light: true,
                  borders: '${edges('top bottom right', white())}<w:insideV w:val="nil"/>',
                  shading: fill(own())) +
              bands(fill(own(0x66))),
        ),
      'List Table 3' => (
          edges('top left bottom right', own()),
          '',
          part('firstRow', bold: true, light: true, shading: fill(own())) +
              part('lastRow', bold: true, borders: edges('top', own(), line: 'double')) +
              boldColumns +
              part('band1Vert', borders: edges('left right', own())) +
              part('band1Horz', borders: edges('top bottom', own())),
        ),
      _ => throw WoDocxException('no definition of the table style "$name"'),
    };

    final String? base = formats._defaultStyles['table'];
    // without a default table style the cell margins come with this one
    final String margins = base != null
        ? ''
        : '<w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/>'
            '<w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar>';
    return '<w:style w:type="table" w:styleId="$id"><w:name w:val="$name"/>'
        '${base == null ? '' : '<w:basedOn w:val="$base"/>'}<w:uiPriority w:val="${_tableStylePriority(family)}"/>'
        '<w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>'
        '<w:tblPr><w:tblStyleRowBandSize w:val="1"/><w:tblStyleColBandSize w:val="1"/>'
        '${borders.isEmpty ? '' : '<w:tblBorders>$borders</w:tblBorders>'}$margins</w:tblPr>'
        '${cells.isEmpty ? '' : '<w:tcPr>$cells</w:tcPr>'}$parts</w:style>';
  }

  // The place in the list of styles, as in Word.
  static int _tableStylePriority(String family) => switch (family) {
        'Grid Table Light' => 40,
        'Plain Table 1' => 41,
        'Plain Table 2' => 42,
        'Plain Table 4' => 44,
        'Grid Table 1 Light' => 46,
        'List Table 2' => 47,
        'List Table 3' => 48,
        'Grid Table 4' => 49,
        'Grid Table 5 Dark' => 50,
        _ => 51,
      };
}

// The colours of the Office theme (2013 to 2021), for documents without a
// theme.
const Map<String, String> _officeColours = <String, String>{
  'text1': '000000', 'background1': 'FFFFFF', 'accent1': '4472C4', 'accent2': 'ED7D31', 'accent3': 'A5A5A5', //
  'accent4': 'FFC000', 'accent5': '5B9BD5', 'accent6': '70AD47',
};
