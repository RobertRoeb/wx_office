// Page setup: paper size, orientation and margins of a section
// (`w:sectPr/w:pgSz`, `w:pgMar`).

part of '../../wo_docx.dart';

/// Paper size, orientation and margins, in twips; null leaves a value as it
/// is.
///
/// | Field | XML |
/// | --- | --- |
/// | [pageWidth], [pageHeight] | `w:pgSz/@w:w`, `@w:h` (as for portrait, see [landscape]) |
/// | [landscape] | `w:pgSz/@w:orient` |
/// | [marginTop], [marginBottom], [marginLeft], [marginRight] | `w:pgMar/@w:top`, … |
///
/// ```dart
/// // A4 landscape with margins of 2 cm
/// const WoPageSetup setup = WoPageSetup(pageWidth: 11906, pageHeight: 16838,
///     landscape: true, marginTop: 1134, marginBottom: 1134, marginLeft: 1134, marginRight: 1134);
/// ```
class WoPageSetup {
  /// Creates the setup.
  const WoPageSetup({
    this.pageWidth,
    this.pageHeight,
    this.landscape,
    this.marginTop,
    this.marginBottom,
    this.marginLeft,
    this.marginRight,
  });

  /// The paper size: the shorter and the longer edge. With [landscape] (or
  /// a page that is landscape already) the longer edge becomes the width.
  final int? pageWidth;

  /// See [pageWidth].
  final int? pageHeight;

  /// Landscape (true) or portrait (false) orientation.
  final bool? landscape;

  /// The margins.
  final int? marginTop;

  /// See [marginTop].
  final int? marginBottom;

  /// See [marginTop].
  final int? marginLeft;

  /// See [marginTop].
  final int? marginRight;

  /// Whether nothing would change.
  bool get isEmpty =>
      pageWidth == null &&
      pageHeight == null &&
      landscape == null &&
      marginTop == null &&
      marginBottom == null &&
      marginLeft == null &&
      marginRight == null;
}

/// Gives the section at [section] (an index into [WoDocument.sections])
/// the page setup [setup].
///
/// A section without size or margins in the file gets Word's defaults
/// first (A4 is not assumed: US Letter, 12240 × 15840, and margins of one
/// inch, as Word reads such a file). When [WoPageSetup.landscape] turns the
/// page, the margins turn with it as in Word: to landscape, the top margin
/// becomes the left one, right → top, bottom → right, left → bottom; to
/// portrait the other way round. Margins given in [setup] are those of the
/// turned page. Refused ([WoDocxException]) when less than half
/// an inch would be left for the text, or a value is not positive.
/// [caret] is where the caret stays (the text does not change).
final class WoSetPageSetup extends WoEdit {
  /// Creates the edit.
  const WoSetPageSetup(this.section, this.setup, {required this.caret});

  /// The index of the section.
  final int section;

  /// The page setup.
  final WoPageSetup setup;

  /// Where the caret is before and after the edit.
  final WoTextPoint caret;
}

// The children of w:sectPr in the order of the schema.
const List<String> _sectPrOrder = <String>[
  'headerReference', 'footerReference', 'footnotePr', 'endnotePr', 'type', 'pgSz', 'pgMar', //
  'paperSrc', 'pgBorders', 'lnNumType', 'pgNumType', 'cols', 'formProt', 'vAlign', 'noEndnote',
  'titlePg', 'textDirection', 'bidi', 'rtlGutter', 'docGrid', 'printerSettings', 'sectPrChange',
];

// Word's defaults for a section without them.
const int _defaultSectionWidth = 12240;
const int _defaultSectionHeight = 15840;
const int _defaultSectionMargin = 1440;
const int _minimumTextExtent = 720;

extension on WoDocument {
  WoChange _setPageSetup(WoSetPageSetup edit) {
    final List<WoSection> sections = this.sections;
    if (edit.section < 0 || edit.section >= sections.length) {
      throw WoDocxException('there is no section ${edit.section}');
    }
    final WoPageSetup setup = edit.setup;
    for (final int? value in <int?>[
      setup.pageWidth,
      setup.pageHeight,
      setup.marginTop,
      setup.marginBottom,
      setup.marginLeft,
      setup.marginRight,
    ]) {
      if (value != null && (value <= 0 || value > 31680)) {
        throw WoDocxException('page size or margin $value is outside 1..31680 twips');
      }
    }
    final WoSectionProperties old = sections[edit.section].properties;

    // where the w:sectPr is (or goes): in the properties of the last
    // paragraph of a section, or at the end of the body
    final XmlElement? element = old._element;
    final XmlElement parent = element == null ? _body : element.parent! as XmlElement;
    final int start = element == null ? parent.children.length : parent.children.indexOf(element);
    final XmlElement sectPr = element == null ? _newW(_body, 'sectPr') : element.copy();

    // the new values
    final bool landscape = setup.landscape ?? old.isLandscape;
    int width = setup.pageWidth ?? old.pageWidth ?? _defaultSectionWidth;
    int height = setup.pageHeight ?? old.pageHeight ?? _defaultSectionHeight;
    if ((landscape && width < height) || (!landscape && width > height)) {
      final int w = width;
      width = height;
      height = w;
    }
    int top = old.marginTop ?? _defaultSectionMargin;
    int bottom = old.marginBottom ?? _defaultSectionMargin;
    int left = old.marginLeft ?? _defaultSectionMargin;
    int right = old.marginRight ?? _defaultSectionMargin;
    // The margins turn with the page (measured in Word for Mac). The shape
    // of the page counts, not w:orient, which may be missing. A negative
    // margin means something else at the top and bottom (text may not push
    // it) than at the sides (text beyond the edge), so the sign is not kept.
    final int oldWidth = old.pageWidth ?? _defaultSectionWidth;
    final int oldHeight = old.pageHeight ?? _defaultSectionHeight;
    if (setup.landscape != null && oldWidth != oldHeight && (oldWidth > oldHeight) != landscape) {
      final int sideLeft = left < 0 ? 0 : left;
      final int sideRight = right < 0 ? 0 : right;
      (top, bottom, left, right) = landscape
          ? (sideRight, sideLeft, top.abs(), bottom.abs())
          : (sideLeft, sideRight, bottom.abs(), top.abs());
    }
    top = setup.marginTop ?? top;
    bottom = setup.marginBottom ?? bottom;
    left = setup.marginLeft ?? left;
    right = setup.marginRight ?? right;
    // (a negative top or bottom margin is one that text may not push)
    if (width - left - right < _minimumTextExtent || height - top.abs() - bottom.abs() < _minimumTextExtent) {
      throw const WoDocxException('the margins leave too little room for the text');
    }

    final XmlElement pgSz = _ensureChildW(sectPr, 'pgSz', _sectPrOrder);
    _setAttrW(pgSz, 'w', '$width');
    _setAttrW(pgSz, 'h', '$height');
    _setAttrW(pgSz, 'orient', landscape ? 'landscape' : null);
    final XmlElement pgMar = _ensureChildW(sectPr, 'pgMar', _sectPrOrder);
    _setAttrW(pgMar, 'top', '$top');
    _setAttrW(pgMar, 'right', '$right');
    _setAttrW(pgMar, 'bottom', '$bottom');
    _setAttrW(pgMar, 'left', '$left');
    // the schema requires these too
    for (final (String name, String value) in <(String, String)>[('header', '708'), ('footer', '708'), ('gutter', '0')]) {
      if (_attrW(pgMar, name) == null) _setAttrW(pgMar, name, value);
    }

    final List<XmlNode> before = element == null ? <XmlNode>[] : <XmlNode>[element];
    if (element == null) {
      parent.children.add(sectPr);
    } else {
      parent.children[start] = sectPr;
    }
    _changed();
    final (int, int) caret = (0, edit.caret.offset);
    return WoChange._(this, edit, parent, start, before, <XmlNode>[sectPr], caret, caret,
        fixedCaret: edit.caret);
  }
}
