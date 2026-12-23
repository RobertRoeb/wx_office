// Direct formatting of runs and paragraphs (w:rPr, w:pPr).

part of '../../wo_docx.dart';

/// The character formatting given directly on a run (`w:rPr`).
///
/// A value is null if the run does not set it (it then comes from the
/// paragraph or character style or the document defaults). Setting null
/// removes the setting. Sizes are in half points, as in the file.
class WoRunProperties {
  WoRunProperties._(this.run);

  /// The run.
  final WoRun run;

  XmlElement? get _rPr => _childW(run._element, 'rPr');

  XmlElement _ensureRPr() {
    final XmlElement? existing = _rPr;
    if (existing != null) {
      return existing;
    }
    final XmlElement rPr = _newW(run._element, 'rPr');
    run._element.children.insert(0, rPr);
    return rPr;
  }

  bool? _toggle(String local) {
    final XmlElement? rPr = _rPr;
    final XmlElement? element = rPr == null ? null : _childW(rPr, local);
    return element == null ? null : _onOff(element);
  }

  void _setToggle(List<String> locals, bool? value) {
    final XmlElement rPr = _ensureRPr();
    for (final String local in locals) {
      if (value == null) {
        _removeChildrenW(rPr, local);
      } else {
        final XmlElement element = _ensureChildW(rPr, local, _rPrOrder);
        _setAttrW(element, 'val', value ? null : '0');
      }
    }
    run.document._changed(run._element);
  }

  String? _val(String local) => _childValW(_rPr, local);

  void _setVal(List<String> locals, String? value) {
    final XmlElement rPr = _ensureRPr();
    for (final String local in locals) {
      if (value == null) {
        _removeChildrenW(rPr, local);
      } else {
        _setAttrW(_ensureChildW(rPr, local, _rPrOrder), 'val', value);
      }
    }
    run.document._changed(run._element);
  }

  /// Bold (`w:b`). Setting it also sets bold for complex scripts (`w:bCs`),
  /// as Word does.
  bool? get bold => _toggle('b');
  set bold(bool? value) => _setToggle(<String>['b', 'bCs'], value);

  /// Italic (`w:i`; setting it also sets `w:iCs`).
  bool? get italic => _toggle('i');
  set italic(bool? value) => _setToggle(<String>['i', 'iCs'], value);

  /// Strikethrough (`w:strike`).
  bool? get strike => _toggle('strike');
  set strike(bool? value) => _setToggle(<String>['strike'], value);

  /// Double strikethrough (`w:dstrike`).
  bool? get doubleStrike => _toggle('dstrike');
  set doubleStrike(bool? value) => _setToggle(<String>['dstrike'], value);

  /// All capitals (`w:caps`).
  bool? get caps => _toggle('caps');
  set caps(bool? value) => _setToggle(<String>['caps'], value);

  /// Small capitals (`w:smallCaps`).
  bool? get smallCaps => _toggle('smallCaps');
  set smallCaps(bool? value) => _setToggle(<String>['smallCaps'], value);

  /// Hidden text (`w:vanish`).
  bool? get hidden => _toggle('vanish');
  set hidden(bool? value) => _setToggle(<String>['vanish'], value);

  /// Underline (`w:u/@w:val`): `single`, `double`, `none`, ...
  String? get underline => _val('u');
  set underline(String? value) => _setVal(<String>['u'], value);

  /// The font size in half points (`w:sz`; setting it also sets `w:szCs`).
  int? get fontSize => _int(_val('sz'));
  set fontSize(int? value) => _setVal(<String>['sz', 'szCs'], value?.toString());

  /// The text colour as `RRGGBB` or `auto` (`w:color`). Setting it removes a
  /// theme colour of the run.
  String? get color => _val('color');
  set color(String? value) {
    final XmlElement? rPr = _rPr;
    final XmlElement? element = rPr == null ? null : _childW(rPr, 'color');
    if (element != null) {
      for (final String theme in <String>['themeColor', 'themeTint', 'themeShade']) {
        _setAttrW(element, theme, null);
      }
    }
    _setVal(<String>['color'], value);
  }

  /// The highlight colour (`w:highlight`): `yellow`, `green`, ...
  String? get highlight => _val('highlight');
  set highlight(String? value) => _setVal(<String>['highlight'], value);

  /// Superscript or subscript (`w:vertAlign`): `superscript`, `subscript`,
  /// `baseline`.
  String? get verticalAlign => _val('vertAlign');
  set verticalAlign(String? value) => _setVal(<String>['vertAlign'], value);

  /// The character style (`w:rStyle`).
  String? get styleId => _val('rStyle');
  set styleId(String? value) => _setVal(<String>['rStyle'], value);

  /// The font for Latin text (`w:rFonts/@w:ascii`). Setting it sets the
  /// fonts for Latin, other (`hAnsi`), East Asian and complex script text
  /// and removes theme fonts.
  String? get font => _attrW(_rPr == null ? null : _childW(_rPr!, 'rFonts'), 'ascii');
  set font(String? value) {
    final XmlElement rPr = _ensureRPr();
    if (value == null) {
      _removeChildrenW(rPr, 'rFonts');
    } else {
      final XmlElement fonts = _ensureChildW(rPr, 'rFonts', _rPrOrder);
      for (final String local in <String>['ascii', 'hAnsi', 'eastAsia', 'cs']) {
        _setAttrW(fonts, local, value);
      }
      for (final String theme in <String>['asciiTheme', 'hAnsiTheme', 'eastAsiaTheme', 'cstheme']) {
        _setAttrW(fonts, theme, null);
      }
    }
    run.document._changed(run._element);
  }
}

/// Numbering of a paragraph: the list ([numId], from `numbering.xml`) and
/// its [level] (0 to 8).
typedef WoNumbering = ({int numId, int level});

/// The paragraph formatting given directly on a paragraph (`w:pPr`).
///
/// A value is null if the paragraph does not set it. Setting null removes
/// the setting. Distances are in twips.
class WoParagraphProperties {
  WoParagraphProperties._(this.paragraph);

  /// The paragraph.
  final WoParagraph paragraph;

  XmlElement? get _pPr => _childW(paragraph._element, 'pPr');

  XmlElement _ensurePPr() {
    final XmlElement? existing = _pPr;
    if (existing != null) {
      return existing;
    }
    final XmlElement pPr = _newW(paragraph._element, 'pPr');
    paragraph._element.children.insert(0, pPr);
    return pPr;
  }

  String? _val(String local) => _childValW(_pPr, local);

  void _setVal(String local, String? value) {
    final XmlElement pPr = _ensurePPr();
    if (value == null) {
      _removeChildrenW(pPr, local);
    } else {
      _setAttrW(_ensureChildW(pPr, local, _pPrOrder), 'val', value);
    }
    paragraph.document._changed(paragraph._element);
  }

  String? _attr(String child, String local) => _attrW(_pPr == null ? null : _childW(_pPr!, child), local);

  void _setAttr(String child, String local, String? value) {
    final XmlElement pPr = _ensurePPr();
    final XmlElement? existing = _childW(pPr, child);
    if (value == null && existing == null) {
      return;
    }
    final XmlElement element = existing ?? _ensureChildW(pPr, child, _pPrOrder);
    _setAttrW(element, local, value);
    if (element.attributes.isEmpty && element.children.isEmpty) {
      pPr.children.remove(element);
    }
    paragraph.document._changed(paragraph._element);
  }

  bool? _toggle(String local) {
    final XmlElement? pPr = _pPr;
    final XmlElement? element = pPr == null ? null : _childW(pPr, local);
    return element == null ? null : _onOff(element);
  }

  void _setToggle(String local, bool? value) {
    final XmlElement pPr = _ensurePPr();
    if (value == null) {
      _removeChildrenW(pPr, local);
    } else {
      _setAttrW(_ensureChildW(pPr, local, _pPrOrder), 'val', value ? null : '0');
    }
    paragraph.document._changed(paragraph._element);
  }

  /// The paragraph style (`w:pStyle`), e.g. `Heading1`.
  String? get styleId => _val('pStyle');
  set styleId(String? value) => _setVal('pStyle', value);

  /// The alignment (`w:jc`): `left`/`start`, `center`, `right`/`end`,
  /// `both` (justified), ...
  String? get alignment => _val('jc');
  set alignment(String? value) => _setVal('jc', value);

  /// The list the paragraph belongs to (`w:numPr`), or null. A `numId` of 0
  /// switches off the numbering of the style.
  WoNumbering? get numbering {
    final XmlElement? pPr = _pPr;
    final XmlElement? numPr = pPr == null ? null : _childW(pPr, 'numPr');
    final int? numId = _int(_childValW(numPr, 'numId'));
    if (numId == null) {
      return null;
    }
    return (numId: numId, level: _int(_childValW(numPr, 'ilvl')) ?? 0);
  }

  set numbering(WoNumbering? value) {
    final XmlElement pPr = _ensurePPr();
    _removeChildrenW(pPr, 'numPr');
    if (value != null) {
      final XmlElement numPr = _ensureChildW(pPr, 'numPr', _pPrOrder);
      numPr.children.add(_newW(numPr, 'ilvl', val: '${value.level}'));
      numPr.children.add(_newW(numPr, 'numId', val: '${value.numId}'));
    }
    paragraph.document._changed(paragraph._element);
  }

  /// Indentation of the start (left) edge (`w:ind/@w:left` or `@w:start`).
  int? get indentLeft => _int(_attr('ind', 'left') ?? _attr('ind', 'start'));
  set indentLeft(int? value) {
    _setAttr('ind', 'start', null);
    _setAttr('ind', 'left', value?.toString());
  }

  /// Indentation of the end (right) edge (`w:ind/@w:right` or `@w:end`).
  int? get indentRight => _int(_attr('ind', 'right') ?? _attr('ind', 'end'));
  set indentRight(int? value) {
    _setAttr('ind', 'end', null);
    _setAttr('ind', 'right', value?.toString());
  }

  /// Indentation of the first line relative to [indentLeft]: positive for a
  /// first line indent (`w:firstLine`), negative for a hanging indent
  /// (`w:hanging`).
  int? get indentFirstLine {
    final int? hanging = _int(_attr('ind', 'hanging'));
    return hanging != null ? -hanging : _int(_attr('ind', 'firstLine'));
  }

  set indentFirstLine(int? value) {
    _setAttr('ind', 'hanging', value != null && value < 0 ? '${-value}' : null);
    _setAttr('ind', 'firstLine', value != null && value >= 0 ? '$value' : null);
  }

  /// Space before the paragraph (`w:spacing/@w:before`).
  int? get spaceBefore => _int(_attr('spacing', 'before'));
  set spaceBefore(int? value) => _setAttr('spacing', 'before', value?.toString());

  /// Space after the paragraph (`w:spacing/@w:after`).
  int? get spaceAfter => _int(_attr('spacing', 'after'));
  set spaceAfter(int? value) => _setAttr('spacing', 'after', value?.toString());

  /// Line spacing (`w:spacing/@w:line`): with [lineRule] `auto` in 240ths of
  /// a line (240 = single, 360 = 1.5 lines), otherwise in twips.
  int? get lineSpacing => _int(_attr('spacing', 'line'));
  set lineSpacing(int? value) => _setAttr('spacing', 'line', value?.toString());

  /// How [lineSpacing] is meant (`w:spacing/@w:lineRule`): `auto`,
  /// `exact`, `atLeast`.
  String? get lineRule => _attr('spacing', 'lineRule');
  set lineRule(String? value) => _setAttr('spacing', 'lineRule', value);

  /// Keep with the next paragraph (`w:keepNext`).
  bool? get keepWithNext => _toggle('keepNext');
  set keepWithNext(bool? value) => _setToggle('keepNext', value);

  /// Keep the lines together (`w:keepLines`).
  bool? get keepLines => _toggle('keepLines');
  set keepLines(bool? value) => _setToggle('keepLines', value);

  /// Page break before the paragraph (`w:pageBreakBefore`).
  bool? get pageBreakBefore => _toggle('pageBreakBefore');
  set pageBreakBefore(bool? value) => _setToggle('pageBreakBefore', value);

  /// Right-to-left paragraph (`w:bidi`).
  bool? get rightToLeft => _toggle('bidi');
  set rightToLeft(bool? value) => _setToggle('bidi', value);

  /// Whether a section ends with this paragraph (`w:sectPr` in its
  /// properties).
  bool get endsSection {
    final XmlElement? pPr = _pPr;
    return pPr != null && _childW(pPr, 'sectPr') != null;
  }
}
