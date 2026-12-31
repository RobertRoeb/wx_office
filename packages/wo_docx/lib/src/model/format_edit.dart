// Character formatting of a range of text as an edit (WoFormatText).

part of '../../wo_docx.dart';

/// Character formatting that [WoFormatText] gives to text. Every value that
/// is not null is applied; null leaves the property as it is.
///
/// The values say what the text looks like afterwards, not what is written:
/// direct formatting is written only where the styles do not already give
/// the value, and removed where they do (bold text in a bold heading needs
/// no `w:b`; text that is no longer bold in such a heading gets
/// `w:b w:val="0"`).
///
/// | Value | Meaning |
/// | --- | --- |
/// | [bold], [italic], [strike] | on or off |
/// | [underline] | `single`, `double`, `dotted`, …; `none` for no underline |
/// | [verticalAlign] | `superscript`, `subscript`, or `baseline` for neither |
/// | [font] | the font family (Latin, other, East Asian and complex script text) |
/// | [fontSize] | in half points, 1 to 3276 |
/// | [color] | `RRGGBB`, or `auto` for the automatic colour |
/// | [highlight] | `yellow`, `green`, `cyan`, `magenta`, `blue`, `red`, `darkBlue`, `darkCyan`, `darkGreen`, `darkMagenta`, `darkRed`, `darkYellow`, `darkGray`, `lightGray`, `black`, `white`; `none` for no highlight |
///
/// ```dart
/// document.apply(WoFormatText(start, end, const WoCharacterFormat(bold: true)));
/// ```
class WoCharacterFormat {
  /// Creates a format; values left out stay as they are.
  const WoCharacterFormat({
    this.bold,
    this.italic,
    this.strike,
    this.underline,
    this.verticalAlign,
    this.font,
    this.fontSize,
    this.color,
    this.highlight,
  });

  /// Bold.
  final bool? bold;

  /// Italic.
  final bool? italic;

  /// Strikethrough.
  final bool? strike;

  /// The underline (`w:u`), `none` for none.
  final String? underline;

  /// `superscript`, `subscript` or `baseline`.
  final String? verticalAlign;

  /// The font family.
  final String? font;

  /// The size in half points.
  final int? fontSize;

  /// `RRGGBB` or `auto`.
  final String? color;

  /// A highlight colour name, `none` for none.
  final String? highlight;

  /// Whether no value is given.
  bool get isEmpty =>
      bold == null &&
      italic == null &&
      strike == null &&
      underline == null &&
      verticalAlign == null &&
      font == null &&
      fontSize == null &&
      color == null &&
      highlight == null;

  /// The values of [other] where it gives them, else these.
  WoCharacterFormat merge(WoCharacterFormat other) => WoCharacterFormat(
        bold: other.bold ?? bold,
        italic: other.italic ?? italic,
        strike: other.strike ?? strike,
        underline: other.underline ?? underline,
        verticalAlign: other.verticalAlign ?? verticalAlign,
        font: other.font ?? font,
        fontSize: other.fontSize ?? fontSize,
        color: other.color ?? color,
        highlight: other.highlight ?? highlight,
      );

  @override
  bool operator ==(Object other) =>
      other is WoCharacterFormat &&
      other.bold == bold &&
      other.italic == italic &&
      other.strike == strike &&
      other.underline == underline &&
      other.verticalAlign == verticalAlign &&
      other.font == font &&
      other.fontSize == fontSize &&
      other.color == color &&
      other.highlight == highlight;

  @override
  int get hashCode => Object.hash(bold, italic, strike, underline, verticalAlign, font, fontSize, color, highlight);

  @override
  String toString() => 'WoCharacterFormat(${<String>[
        if (bold != null) 'bold: $bold',
        if (italic != null) 'italic: $italic',
        if (strike != null) 'strike: $strike',
        if (underline != null) 'underline: $underline',
        if (verticalAlign != null) 'verticalAlign: $verticalAlign',
        if (font != null) 'font: $font',
        if (fontSize != null) 'fontSize: $fontSize',
        if (color != null) 'color: $color',
        if (highlight != null) 'highlight: $highlight',
      ].join(', ')})';
}

/// Gives the text from [start] to [end] (in either order) the character
/// formatting [format].
///
/// Runs are split where the range begins and ends inside them; afterwards
/// neighbouring runs with the same formatting and plain content are joined
/// again. Across paragraphs the paragraph marks inside the range (of all
/// paragraphs but the last) get the formatting too, as in Word: it is the
/// formatting of an empty paragraph, of text typed at its end and of the
/// label of a list item. The mark of the last paragraph gets it when the
/// range goes over several paragraphs and holds all of its text. Both ends
/// must be in the same container (the body, the same table cell); tables
/// between them are formatted as a whole. An empty range changes nothing.
final class WoFormatText extends WoEdit {
  /// Creates the edit.
  const WoFormatText(this.start, this.end, this.format, {this.withMark = false});

  /// One end of the text.
  final WoTextPoint start;

  /// The other end.
  final WoTextPoint end;

  /// The formatting.
  final WoCharacterFormat format;

  /// Whether the mark of the last paragraph gets the formatting in any case
  /// (for the whole content of a table cell, which may be empty).
  final bool withMark;
}

// Every paragraph from [first] to [last] (in the same container), also
// those in tables between, but not those in text boxes (inside runs).
List<XmlElement> _paragraphsFromTo(XmlElement first, XmlElement last) {
  final XmlElement container = first.parent! as XmlElement;
  final int i1 = container.children.indexOf(first);
  final int ik = container.children.indexOf(last);
  final List<XmlElement> paragraphs = <XmlElement>[];
  for (final XmlNode node in container.children.sublist(i1, ik + 1)) {
    if (node is! XmlElement) continue;
    if (_isW(node, 'p')) {
      paragraphs.add(node);
    } else {
      for (final XmlElement p in node.descendantElements) {
        if (_isW(p, 'p') && !p.ancestors.takeWhile((XmlNode n) => !identical(n, node)).any((XmlNode n) => _isW(n, 'p'))) {
          paragraphs.add(p);
        }
      }
    }
  }
  return paragraphs;
}

// The two ends of a range in the same container, in document order.
(WoTextPoint, WoTextPoint) _orderedEnds(WoTextPoint a, WoTextPoint b) {
  final XmlElement pa = a.paragraph._element;
  final XmlElement pb = b.paragraph._element;
  _checkOffset(pa, a.offset);
  _checkOffset(pb, b.offset);
  final XmlNode? parent = pa.parent;
  if (parent == null || !identical(parent, pb.parent)) {
    throw const WoDocxException('the paragraphs are not in the same container');
  }
  final int ia = parent.children.indexOf(pa);
  final int ib = parent.children.indexOf(pb);
  return ib < ia || (ia == ib && b.offset < a.offset) ? (b, a) : (a, b);
}

extension on WoDocument {
  WoChange _formatText(WoFormatText edit) {
    final _WoCharacterFormatter formatter = _WoCharacterFormatter(this, edit.format);
    formatter.check();
    final (WoTextPoint a, WoTextPoint b) = _orderedEnds(edit.start, edit.end);
    final int from = a.offset;
    final int to = b.offset;
    return _record(edit, a.paragraph._element, b.paragraph._element, (List<XmlElement> working) {
      final XmlElement first = working.first;
      final XmlElement last = working.last;
      // The range goes over several paragraphs and holds all the text of
      // the last one: its mark too, so that the label of the last item of
      // a list follows its text (a single paragraph keeps its mark, as
      // before; whether Word changes the label there is not checked).
      final bool lastWhole = !identical(first, last) && to == _lengthOf(last) || edit.withMark;
      for (final XmlElement p in _paragraphsFromTo(first, last)) {
        final int start = identical(p, first) ? from : 0;
        final int end = identical(p, last) ? to : _lengthOf(p);
        formatter.formatRuns(p, start, end);
        if (!identical(p, last) || lastWhole) formatter.formatMark(p);
        _joinRuns(p);
      }
      return (working, (0, from), (working.length - 1, to));
    });
  }
}

// Applies a [WoCharacterFormat] to run properties.
class _WoCharacterFormatter {
  _WoCharacterFormatter(this.document, this.format);

  final WoDocument document;
  final WoCharacterFormat format;

  static const Set<String> _highlights = <String>{
    'black', 'blue', 'cyan', 'green', 'magenta', 'red', 'yellow', 'white', 'darkBlue', 'darkCyan', //
    'darkGreen', 'darkMagenta', 'darkRed', 'darkYellow', 'darkGray', 'lightGray', 'none',
  };

  void check() {
    final int? size = format.fontSize;
    if (size != null && (size < 1 || size > 3276)) {
      throw WoDocxException('font size $size is outside 1..3276 half points');
    }
    final String? color = format.color;
    if (color != null && color != 'auto' && !RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(color)) {
      throw WoDocxException('colour $color is not RRGGBB or auto');
    }
    final String? highlight = format.highlight;
    if (highlight != null && !_highlights.contains(highlight)) {
      throw WoDocxException('highlight $highlight is not a highlight colour');
    }
    final String? font = format.font;
    if (font != null && font.trim().isEmpty) {
      throw const WoDocxException('the font name is empty');
    }
  }

  // Formats the runs of [p] from [start] to [end].
  void formatRuns(XmlElement p, int start, int end) {
    if (end <= start) return;
    _splitRunAt(p, end);
    _splitRunAt(p, start);
    final WoParagraph paragraph = WoParagraph._(document, p);
    for (final (XmlElement run, int at) in _runsWithStarts(p)) {
      final int length = _lengthOf(run);
      if (length == 0 || at < start || at + length > end) continue;
      _apply(paragraph, run, insertAt: 0);
    }
    // the instruction of a field gives the formatting of its next result
    for (final _OpenField f in _wholeFields(p)) {
      if (f.begin < start || f.end! > end || f.end == f.begin) continue;
      for (final XmlElement run in f.runs(p)) {
        if (_lengthOf(run) == 0) _apply(paragraph, run, insertAt: 0);
      }
    }
  }

  // Formats the paragraph mark of [p] (`w:pPr/w:rPr`).
  void formatMark(XmlElement p) {
    XmlElement? pPr = _childW(p, 'pPr');
    if (pPr == null) {
      pPr = _newW(p, 'pPr');
      p.children.insert(0, pPr);
      _apply(WoParagraph._(document, p), pPr, ordered: true);
      if (pPr.children.isEmpty) p.children.remove(pPr);
      return;
    }
    _apply(WoParagraph._(document, p), pPr, ordered: true);
  }

  // Applies the format to the rPr of [owner] (a run, or a pPr for the
  // paragraph mark). The rPr is created where needed and removed again if
  // it ends up empty.
  void _apply(WoParagraph paragraph, XmlElement owner, {int insertAt = 0, bool ordered = false}) {
    final XmlElement? existing = _childW(owner, 'rPr');
    final XmlElement? before = document._recorder == null ? null : existing?.copy();
    final XmlElement rPr = existing ?? _newW(owner, 'rPr');
    if (existing == null) {
      if (ordered) {
        _insertOrdered(owner, rPr, 'rPr', _pPrOrder);
      } else {
        owner.children.insert(insertAt, rPr);
      }
    }
    WoRunFormat effective() => document.formats._runFormat(paragraph, rPr);

    // Removes the direct setting; sets it again if the styles do not give
    // the wanted value.
    void property<T>(T? wanted, T Function(WoRunFormat f) read, List<String> locals, void Function() write) {
      if (wanted == null || read(effective()) == wanted) return;
      for (final String local in locals) {
        _removeChildrenW(rPr, local);
      }
      if (read(effective()) != wanted) write();
    }

    void toggle(bool? wanted, bool Function(WoRunFormat f) read, List<String> locals) {
      property<bool>(wanted, read, locals, () {
        for (final String local in locals) {
          _setAttrW(_ensureChildW(rPr, local, _rPrOrder), 'val', wanted! ? null : '0');
        }
      });
    }

    void value(String? wanted, String? Function(WoRunFormat f) read, String local, String? none) {
      // the effective format gives null for the "none" values
      final String? normalized = wanted == none ? null : wanted;
      if (wanted == null || read(effective()) == normalized) return;
      _removeChildrenW(rPr, local);
      if (read(effective()) != normalized) {
        _setAttrW(_ensureChildW(rPr, local, _rPrOrder), 'val', wanted);
      }
    }

    toggle(format.bold, (WoRunFormat f) => f.bold, <String>['b', 'bCs']);
    toggle(format.italic, (WoRunFormat f) => f.italic, <String>['i', 'iCs']);
    toggle(format.strike, (WoRunFormat f) => f.strike, <String>['strike']);
    value(format.underline, (WoRunFormat f) => f.underline, 'u', 'none');
    value(format.verticalAlign, (WoRunFormat f) => f.verticalAlign, 'vertAlign', 'baseline');
    value(format.highlight, (WoRunFormat f) => f.highlight, 'highlight', 'none');
    final String? color = format.color;
    if (color != null) {
      final String? normalized = color == 'auto' ? null : color.toUpperCase();
      if (effective().color?.toUpperCase() != normalized) {
        // a theme colour of the run goes with it
        _removeChildrenW(rPr, 'color');
        if (effective().color?.toUpperCase() != normalized) {
          _setAttrW(_ensureChildW(rPr, 'color', _rPrOrder), 'val', normalized ?? 'auto');
        }
      }
    }
    final int? size = format.fontSize;
    if (size != null && effective().fontSize != size) {
      _removeChildrenW(rPr, 'sz');
      _removeChildrenW(rPr, 'szCs');
      if (effective().fontSize != size) {
        _setAttrW(_ensureChildW(rPr, 'sz', _rPrOrder), 'val', '$size');
        _setAttrW(_ensureChildW(rPr, 'szCs', _rPrOrder), 'val', '$size');
      }
    }
    final String? font = format.font;
    if (font != null && (effective().font != font || effective().fontOther != font)) {
      // all four scripts, without theme fonts (as Word does when a font is
      // chosen)
      final XmlElement fonts = _ensureChildW(rPr, 'rFonts', _rPrOrder);
      for (final String local in <String>['ascii', 'hAnsi', 'eastAsia', 'cs']) {
        _setAttrW(fonts, local, font);
      }
      for (final String theme in <String>['asciiTheme', 'hAnsiTheme', 'eastAsiaTheme', 'cstheme']) {
        _setAttrW(fonts, theme, null);
      }
    }
    if (rPr.children.isEmpty && rPr.attributes.isEmpty) owner.children.remove(rPr);
    document._recorder?.formatted(owner, before);
  }
}

// Splits the run of [p] that [offset] falls inside (not at its ends), so
// that a run begins there.
void _splitRunAt(XmlElement p, int offset) {
  for (final (XmlElement run, int at) in _runsWithStarts(p)) {
    final int length = _lengthOf(run);
    if (at < offset && offset < at + length) {
      final XmlElement? second = _splitElement(run, offset - at);
      if (second != null) {
        final XmlElement parent = run.parent! as XmlElement;
        parent.children.insert(parent.children.indexOf(run) + 1, second);
      }
      return;
    }
  }
}

// Content of a run that may be joined with that of a neighbour.
const Set<String> _joinable = <String>{'t', 'tab', 'br', 'noBreakHyphen', 'softHyphen'};

// Joins neighbouring runs in [element] (a paragraph or a wrapper in it)
// that have the same attributes and properties and only text, tabs and
// breaks.
void _joinRuns(XmlElement element) {
  bool plain(XmlElement run) => run.childElements.every((XmlElement e) =>
      _isW(e, 'rPr') || (e.name.namespaceUri == woNsW && _joinable.contains(e.name.local)));
  String key(XmlElement run) {
    final XmlElement? rPr = _childW(run, 'rPr');
    final List<String> attributes = <String>[for (final XmlAttribute a in run.attributes) a.toXmlString()]..sort();
    return '${attributes.join(' ')}|${rPr?.toXmlString() ?? ''}';
  }

  final List<XmlNode> children = element.children;
  for (int i = 0; i < children.length; i++) {
    final XmlNode node = children[i];
    if (node is! XmlElement || node.name.namespaceUri != woNsW) continue;
    if (_wrappers.contains(node.name.local)) {
      _joinRuns(node);
      continue;
    }
    if (node.name.local != 'r' || !plain(node)) continue;
    while (i + 1 < children.length) {
      final XmlNode next = children[i + 1];
      if (!_isW(next, 'r') || !plain(next as XmlElement) || key(next) != key(node)) break;
      for (final XmlNode child in next.children.toList()) {
        if (_isW(child, 'rPr')) continue;
        next.children.remove(child);
        node.children.add(child);
      }
      children.removeAt(i + 1);
    }
    _normalizeRun(node);
  }
}
