// Blocks: paragraphs, tables, content controls and everything else at block
// level, and the containers that hold them.

part of '../../wo_docx.dart';

/// Something that holds blocks: the body, a table cell, a content control.
abstract class WoBlockContainer {
  WoBlockContainer._(this.document, this._container);

  /// The document.
  final WoDocument document;

  // The element whose children are the blocks.
  final XmlElement _container;

  /// The blocks, in order. Properties of the container itself (`w:sectPr` at
  /// the end of the body, `w:tcPr` of a cell) are not blocks.
  List<WoBlock> get blocks => <WoBlock>[
        for (final XmlElement element in _container.childElements)
          if (!_isW(element, 'sectPr') && !_isW(element, 'tcPr') && !_isW(element, 'sdtPr') && !_isW(element, 'sdtEndPr'))
            WoBlock._wrap(document, element),
      ];

  /// All paragraphs in reading order, also those in tables and content
  /// controls.
  Iterable<WoParagraph> get paragraphs sync* {
    for (final WoBlock block in blocks) {
      switch (block) {
        case WoParagraph():
          yield block;
        case WoTable():
          for (final WoTableRow row in block.rows) {
            for (final WoTableCell cell in row.cells) {
              yield* cell.paragraphs;
            }
          }
        case WoContentControl():
          yield* block.content.paragraphs;
        case WoOtherBlock():
          break;
      }
    }
  }
}

/// The body of the document (`w:body`).
class WoBody extends WoBlockContainer {
  WoBody._(super.document, super.container) : super._();
}

/// A block: a paragraph, a table, a content control or another element at
/// block level. Equal blocks wrap the same element.
sealed class WoBlock {
  WoBlock._(this.document, this._element);

  static WoBlock _wrap(WoDocument document, XmlElement element) {
    if (_isW(element, 'p')) {
      return WoParagraph._(document, element);
    }
    if (_isW(element, 'tbl')) {
      return WoTable._(document, element);
    }
    if (_isW(element, 'sdt')) {
      return WoContentControl._(document, element);
    }
    return WoOtherBlock._(document, element);
  }

  /// The document.
  final WoDocument document;

  final XmlElement _element;

  @override
  bool operator ==(Object other) => other is WoBlock && identical(other._element, _element);

  @override
  int get hashCode => identityHashCode(_element);
}

/// A block the model does not know (a bookmark between paragraphs, custom
/// XML, a math paragraph, ...). It is kept as it is.
final class WoOtherBlock extends WoBlock {
  WoOtherBlock._(super.document, super.element) : super._();

  /// The name of the element (`w:bookmarkStart`, `m:oMathPara`).
  String get elementName => _element.name.qualified;
}

/// A content control at block level (`w:sdt`), e.g. a table of contents.
final class WoContentControl extends WoBlock {
  WoContentControl._(super.document, super.element) : super._();

  /// The blocks inside the control (`w:sdtContent`).
  WoBlockContainer get content {
    final XmlElement? content = _childW(_element, 'sdtContent');
    return _WoContentBlocks._(document, content ?? XmlElement.tag('w:sdtContent'));
  }

  /// The kind of building block (`w:docPartGallery`, e.g. `Table of
  /// Contents`), or null.
  String? get gallery {
    final XmlElement? pr = _childW(_element, 'sdtPr');
    final XmlElement? part = pr == null ? null : _childW(pr, 'docPartObj');
    return _childValW(part, 'docPartGallery');
  }
}

class _WoContentBlocks extends WoBlockContainer {
  _WoContentBlocks._(super.document, super.container) : super._();
}

// ---- Tables ----

/// A table (`w:tbl`).
final class WoTable extends WoBlock {
  WoTable._(super.document, super.element) : super._();

  /// The rows.
  List<WoTableRow> get rows => <WoTableRow>[
        for (final XmlElement row in _childrenW(_element, 'tr')) WoTableRow._(document, row),
      ];

  /// The widths of the grid columns in twips (`w:tblGrid`).
  List<int> get gridColumns {
    final XmlElement? grid = _childW(_element, 'tblGrid');
    if (grid == null) {
      return <int>[];
    }
    return <int>[for (final XmlElement col in _childrenW(grid, 'gridCol')) _int(_attrW(col, 'w')) ?? 0];
  }

  /// The table style (`w:tblStyle`), or null.
  String? get styleId => _childValW(_childW(_element, 'tblPr'), 'tblStyle');
}

/// A row of a table (`w:tr`).
class WoTableRow {
  WoTableRow._(this.document, this._element);

  /// The document.
  final WoDocument document;

  final XmlElement _element;

  /// The cells.
  List<WoTableCell> get cells => <WoTableCell>[
        for (final XmlElement cell in _childrenW(_element, 'tc')) WoTableCell._(document, cell),
      ];

  /// The number of grid columns left empty before the first cell
  /// (`w:gridBefore`).
  int get gridBefore => _int(_childValW(_childW(_element, 'trPr'), 'gridBefore')) ?? 0;

  /// Whether the row stays on one page (`w:cantSplit`).
  bool get cantSplit => _flag('cantSplit');

  /// Whether the row is repeated on every page the table goes on to
  /// (`w:tblHeader`); it counts for the first rows of a table only.
  bool get isHeader => _flag('tblHeader');

  bool _flag(String local) {
    final XmlElement? trPr = _childW(_element, 'trPr');
    final XmlElement? flag = trPr == null ? null : _childW(trPr, local);
    return flag != null && _onOff(flag);
  }

  /// Whether [height] is exact (`w:hRule`), not the least height.
  bool get exactHeight {
    final XmlElement? trPr = _childW(_element, 'trPr');
    return _attrW(trPr == null ? null : _childW(trPr, 'trHeight'), 'hRule') == 'exact';
  }

  /// The height in twips (`w:trHeight`), or null.
  int? get height {
    final XmlElement? trPr = _childW(_element, 'trPr');
    return _int(_childValW(trPr, 'trHeight'));
  }

  @override
  bool operator ==(Object other) => other is WoTableRow && identical(other._element, _element);

  @override
  int get hashCode => identityHashCode(_element);
}

/// A cell of a table (`w:tc`); holds blocks.
class WoTableCell extends WoBlockContainer {
  WoTableCell._(super.document, super.container) : super._();

  XmlElement? get _tcPr => _childW(_container, 'tcPr');

  /// The number of grid columns the cell spans (`w:gridSpan`), 1 if not
  /// given.
  int get gridSpan => _int(_childValW(_tcPr, 'gridSpan')) ?? 1;

  /// Vertical merge (`w:vMerge`): `restart` for the first cell of a merged
  /// range, `continue` for the cells below it, null if not merged.
  String? get verticalMerge {
    final XmlElement? pr = _tcPr;
    final XmlElement? merge = pr == null ? null : _childW(pr, 'vMerge');
    return merge == null ? null : (_attrW(merge, 'val') ?? 'continue');
  }

  /// The borders given on the cell itself (`w:tcBorders`); they override
  /// those of the table for this cell. All together:
  /// [WoTableFormats.cellFormat].
  WoBorders get borders {
    final XmlElement? pr = _tcPr;
    final XmlElement? borders = pr == null ? null : _childW(pr, 'tcBorders');
    return _borders(<XmlElement>[?borders], document.formats);
  }

  /// The background of the cell (`w:tcPr/w:shd`) as `RRGGBB`, null for
  /// none.
  String? get shading {
    final XmlElement? pr = _tcPr;
    return _shading(pr == null ? null : _childW(pr, 'shd'), document.formats);
  }

  /// The width in twips (`w:tcW` of type `dxa`), or null.
  int? get width {
    final XmlElement? pr = _tcPr;
    final XmlElement? w = pr == null ? null : _childW(pr, 'tcW');
    return (w == null || (_attrW(w, 'type') ?? 'dxa') != 'dxa') ? null : _int(_attrW(w, 'w'));
  }

  @override
  bool operator ==(Object other) => other is WoTableCell && identical(other._container, _container);

  @override
  int get hashCode => identityHashCode(_container);
}
