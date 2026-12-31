// Page setup: paper size, orientation, margins and columns of a section
// (`w:sectPr/w:pgSz`, `w:pgMar`, `w:cols`), page and section breaks.

part of '../../wo_docx.dart';

/// Paper size, orientation, margins (in twips), number of columns, own header
/// and footer of the first page and their distances; null leaves a value as
/// it is.
///
/// | Field | XML |
/// | --- | --- |
/// | [pageWidth], [pageHeight] | `w:pgSz/@w:w`, `@w:h` (as for portrait, see [landscape]) |
/// | [landscape] | `w:pgSz/@w:orient` |
/// | [marginTop], [marginBottom], [marginLeft], [marginRight] | `w:pgMar/@w:top`, … |
/// | [columns] | `w:cols/@w:num` |
/// | [titlePage] | `w:titlePg` |
/// | [headerDistance], [footerDistance] | `w:pgMar/@w:header`, `@w:footer` |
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
    this.columns,
    this.titlePage,
    this.headerDistance,
    this.footerDistance,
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

  /// The number of text columns of the same width. The space between them
  /// stays, half an inch if there is none.
  final int? columns;

  /// Whether the first page has a header and a footer of its own
  /// ([WoSectionProperties.titlePage]).
  final bool? titlePage;

  /// The distance of the header from the top edge of the page.
  final int? headerDistance;

  /// The distance of the footer from the bottom edge of the page.
  final int? footerDistance;

  /// Whether nothing would change.
  bool get isEmpty =>
      !_hasPage && columns == null && titlePage == null && headerDistance == null && footerDistance == null;

  // Whether the size or the margins change.
  bool get _hasPage => !(pageWidth == null &&
      pageHeight == null &&
      landscape == null &&
      marginTop == null &&
      marginBottom == null &&
      marginLeft == null &&
      marginRight == null);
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

/// Inserts a break at [offset] in [paragraph], as Word does.
///
/// - A page break stands in a paragraph of its own; the paragraph is split
///   around it. At the start of a paragraph it goes before it.
/// - A section break ([isSection]) splits the paragraph; the first part
///   (empty at the start of a paragraph) ends the new section, which has
///   the properties of the old one. How the section after it starts is set
///   with [WoContinueSection].
///
/// - [WoInsertBreak.sectionAfter] ends the section with [paragraph] as it
///   is, without splitting it.
///
/// The caret goes to the text after the break. Refused
/// ([WoDocxException]) in tables and content controls. (A column break is a character of the
/// text, U+000E.)
final class WoInsertBreak extends WoEdit {
  /// A page break.
  const WoInsertBreak.page(this.paragraph, this.offset)
      : isSection = false,
        splits = true;

  /// A section break.
  const WoInsertBreak.section(this.paragraph, this.offset)
      : isSection = true,
        splits = true;

  /// A section break at the end of [paragraph], which must not be the last
  /// one of its section.
  const WoInsertBreak.sectionAfter(this.paragraph)
      : offset = 0,
        isSection = true,
        splits = false;

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the break goes.
  final int offset;

  /// Whether it is a section break.
  final bool isSection;

  /// Whether the paragraph is split.
  final bool splits;
}

/// Lets the section at [section] (an index into [WoDocument.sections], not
/// the first one) go on after the one before: it starts as [startType] says
/// ([WoSectionProperties.startType]), and takes over the headers, footers
/// and page numbers of that section. [caret] is where the caret stays.
final class WoContinueSection extends WoEdit {
  /// Creates the edit.
  const WoContinueSection(this.section, {required this.startType, required this.caret});

  /// The index of the section.
  final int section;

  /// How it starts.
  final String startType;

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

    final int? columns = setup.columns;
    if (columns != null && (columns < 1 || columns > 45)) throw WoDocxException('$columns columns');
    for (final int? distance in <int?>[setup.headerDistance, setup.footerDistance]) {
      if (distance != null && (distance < 0 || distance > 31680)) {
        throw WoDocxException('distance $distance is outside 0..31680 twips');
      }
    }
    return _changeSection(edit, edit.section, edit.caret, (XmlElement sectPr) {
      if (setup._hasPage || setup.headerDistance != null || setup.footerDistance != null) {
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
        if (setup.headerDistance != null) _setAttrW(pgMar, 'header', '${setup.headerDistance}');
        if (setup.footerDistance != null) _setAttrW(pgMar, 'footer', '${setup.footerDistance}');
      }
      if (setup.titlePage != null) {
        _removeChildrenW(sectPr, 'titlePg');
        if (setup.titlePage!) _insertOrdered(sectPr, _newW(sectPr, 'titlePg'), 'titlePg', _sectPrOrder);
      }
      if (columns != null) {
        final XmlElement cols = _ensureChildW(sectPr, 'cols', _sectPrOrder);
        _removeChildrenW(cols, 'col');
        _setAttrW(cols, 'equalWidth', null);
        _setAttrW(cols, 'num', columns == 1 ? null : '$columns');
        if (_attrW(cols, 'space') == null) _setAttrW(cols, 'space', '720');
      }
    });
  }

  // Replaces the properties of a section by a copy that [change] edits.
  // The caret goes to [fixedCaret]; when the change is undone, to
  // [undoneCaret] if that is another place.
  WoChange _changeSection(WoEdit edit, int section, WoTextPoint fixedCaret, void Function(XmlElement sectPr) change,
      {WoTextPoint? undoneCaret}) {
    // where the w:sectPr is (or goes): in the properties of the last
    // paragraph of a section, or at the end of the body
    final XmlElement? element = sections[section].properties._element;
    final XmlElement parent = element == null ? _body : element.parent! as XmlElement;
    final int start = element == null ? parent.children.length : parent.children.indexOf(element);
    final XmlElement sectPr = element == null ? _newW(_body, 'sectPr') : element.copy();
    change(sectPr);
    final List<XmlNode> before = element == null ? <XmlNode>[] : <XmlNode>[element];
    if (element == null) {
      parent.children.add(sectPr);
    } else {
      parent.children[start] = sectPr;
    }
    _changed(parent);
    final (int, int) caret = (0, fixedCaret.offset);
    return WoChange._(this, edit, parent, start, before, <XmlNode>[sectPr], caret, caret,
        fixedCaret: fixedCaret, undoneCaret: undoneCaret);
  }

  WoChange _continueSection(WoContinueSection edit) {
    if (edit.section < 1 || edit.section >= sections.length) {
      throw WoDocxException('no section ${edit.section} after another one');
    }
    return _changeSection(edit, edit.section, edit.caret, (XmlElement sectPr) {
      _removeChildrenW(sectPr, 'type');
      if (edit.startType != 'nextPage') {
        _insertOrdered(sectPr, _newW(sectPr, 'type', val: edit.startType), 'type', _sectPrOrder);
      }
      _removeChildrenW(sectPr, 'headerReference');
      _removeChildrenW(sectPr, 'footerReference');
      final XmlElement? numbers = _childW(sectPr, 'pgNumType');
      if (numbers != null) _setAttrW(numbers, 'start', null);
    });
  }

  WoChange _insertBreak(WoInsertBreak edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    if (!identical(p.parent, _body)) throw const WoDocxException('page and section breaks are only possible in the body text, not in tables');
    if (!edit.splits && _childW(_childW(p, 'pPr') ?? p, 'sectPr') != null) {
      throw const WoDocxException('the paragraph ends a section already');
    }
    final XmlElement? properties = edit.isSection ? sections[sectionIndexOf(edit.paragraph)].properties._element : null;
    return _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement last = working.first;
      final List<XmlElement> result = <XmlElement>[last];
      if (!edit.splits) {
        _insertOrdered(_ensureProperties(last), properties?.copy() ?? _newW(last, 'sectPr'), 'sectPr', _pPrOrder);
        return (result, (0, 0), (0, 0));
      }
      if (edit.isSection || edit.offset > 0) {
        // split as Enter does; the first part keeps the paragraph id
        final XmlElement first = last;
        final XmlElement second = _newParagraph(first);
        final XmlElement? pPr = _childW(first, 'pPr');
        if (pPr != null) {
          second.children.add(pPr.copy());
          _removeChildrenW(pPr, 'sectPr');
        }
        _splitContent(first, edit.offset, second);
        result.add(second);
        if (edit.isSection) {
          _insertOrdered(_ensureProperties(first), properties?.copy() ?? _newW(first, 'sectPr'), 'sectPr', _pPrOrder);
        }
      }
      if (!edit.isSection) {
        final XmlElement line = _newParagraph(p);
        final XmlElement run = _newW(line, 'r');
        run.children.add(_newW(run, 'br')..attributes.add(_newAttrW(run, 'type', 'page')));
        line.children.add(run);
        result.insert(result.length - 1, line);
      }
      if (_recorder case final _ChangeRecorder recorder) {
        for (final XmlElement q in result.take(result.length - 1)) {
          recorder.insertMark(q);
        }
        if (!edit.isSection) recorder.insertRuns(WoParagraph._runElements(result[result.length - 2]));
      }
      final int at = _body.children.indexOf(last);
      _body.children.removeAt(at);
      _body.children.insertAll(at, result);
      return (result, (0, edit.offset), (result.length - 1, 0));
    });
  }

  static XmlElement _ensureProperties(XmlElement paragraph) {
    final XmlElement? pPr = _childW(paragraph, 'pPr');
    if (pPr != null) return pPr;
    final XmlElement result = _newW(paragraph, 'pPr');
    paragraph.children.insert(0, result);
    return result;
  }
}
