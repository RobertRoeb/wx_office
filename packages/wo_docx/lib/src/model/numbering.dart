// Lists: the levels of the numbering part and the labels of the paragraphs.

part of '../../wo_docx.dart';

/// One level of a list (`w:lvl` of an abstract numbering, with the
/// overrides of the concrete numbering `w:num`).
///
/// | Value | Meaning |
/// | --- | --- |
/// | [start] | the first number |
/// | [format] | `decimal`, `lowerLetter`, `upperLetter`, `lowerRoman`, `upperRoman`, `decimalZero`, `bullet`, `none`, … (`w:numFmt`) |
/// | [text] | the label with `%1` … `%9` for the numbers of the levels (`w:lvlText`) |
/// | [alignment] | of the label at its position: `left`, `center`, `right` (`w:lvlJc`) |
/// | [suffix] | after the label: `tab`, `space` or `nothing` (`w:suff`) |
/// | [legal] | the numbers of all levels in the label as decimal (`w:isLgl`) |
/// | [restart] | the level (1–9) after which the numbers start again; 0 for never; null for after any higher level (`w:lvlRestart`) |
class WoListLevel {
  WoListLevel._(XmlElement lvl, this.level, {int? startOverride})
      : _pPr = _childW(lvl, 'pPr'),
        _rPr = _childW(lvl, 'rPr'),
        start = startOverride ?? _int(_childValW(lvl, 'start')) ?? 0,
        format = _childValW(lvl, 'numFmt') ?? 'decimal',
        text = _childValW(lvl, 'lvlText') ?? '',
        alignment = switch (_childValW(lvl, 'lvlJc')) {
          'center' => 'center',
          'right' || 'end' => 'right',
          _ => 'left',
        },
        suffix = _childValW(lvl, 'suff') ?? 'tab',
        legal = _childW(lvl, 'isLgl') != null && _onOff(_childW(lvl, 'isLgl')!),
        restart = _int(_childValW(lvl, 'lvlRestart'));

  /// The level, 0 to 8.
  final int level;

  /// The first number.
  final int start;

  /// The number format.
  final String format;

  /// The label text with `%1` … `%9`.
  final String text;

  /// The alignment of the label.
  final String alignment;

  /// What follows the label.
  final String suffix;

  /// Whether the numbers of all levels are shown as decimal.
  final bool legal;

  /// After which level the numbers start again.
  final int? restart;

  // The paragraph properties of the level (indents, tabs) and the run
  // properties of its label.
  final XmlElement? _pPr;
  final XmlElement? _rPr;

  /// Whether the level shows a bullet rather than a number.
  bool get isBullet => format == 'bullet';

  /// The font the level names for its number or bullet (`Symbol`), null for
  /// that of the paragraph. [WoListLabel.format] has another one if the
  /// bullet was mapped to Unicode.
  String? get font {
    final XmlElement? rPr = _rPr;
    final XmlElement? fonts = rPr == null ? null : _childW(rPr, 'rFonts');
    return _attrW(fonts, 'ascii') ?? _attrW(fonts, 'hAnsi');
  }
}

/// The label of a paragraph in a list ([WoDocument.listLabel]): its text,
/// as drawn (bullets of symbol fonts mapped to Unicode), the formatting it
/// is drawn with, the level, the list (`w:numId`) and the number of the
/// paragraph in its level.
typedef WoListLabel = ({String text, WoRunFormat format, WoListLevel level, int numId, int number});

/// The list of a paragraph: its concrete numbering and level.
typedef WoListItem = ({int numId, int level});

// The definitions of the numbering part.
class _WoNumbering {
  _WoNumbering(this.document) {
    final String? part = document.package.numberingPart;
    if (part == null) return;
    final XmlElement root = document.package.xmlOf(part).rootElement;
    for (final XmlElement element in root.childElements) {
      if (_isW(element, 'abstractNum')) {
        final int? id = _int(_attrW(element, 'abstractNumId'));
        if (id != null) abstracts[id] = element;
      } else if (_isW(element, 'num')) {
        final int? id = _int(_attrW(element, 'numId'));
        if (id != null) nums[id] = element;
      }
    }
  }

  final WoDocument document;
  final Map<int, XmlElement> abstracts = <int, XmlElement>{};
  final Map<int, XmlElement> nums = <int, XmlElement>{};

  // The abstract numbering of the list [numId], following a link to a
  // numbering style (`w:numStyleLink`).
  int? abstractOf(int numId, [int depth = 0]) {
    final XmlElement? num = nums[numId];
    final int? id = _int(_childValW(num, 'abstractNumId'));
    if (id == null || depth > 4) return id;
    final String? link = _childValW(abstracts[id], 'numStyleLink');
    if (link == null) return id;
    final XmlElement? style = document.formats._styles['numbering:$link'];
    final XmlElement? pPr = style == null ? null : _childW(style, 'pPr');
    final int? linked = _int(_childValW(pPr == null ? null : _childW(pPr, 'numPr'), 'numId'));
    return linked == null || linked == numId ? id : abstractOf(linked, depth + 1);
  }

  WoListLevel? level(int numId, int level) {
    final XmlElement? num = nums[numId];
    if (num == null) return null;
    int? startOverride;
    for (final XmlElement override in _childrenW(num, 'lvlOverride')) {
      if (_int(_attrW(override, 'ilvl')) != level) continue;
      final XmlElement? lvl = _childW(override, 'lvl');
      startOverride = _int(_childValW(override, 'startOverride'));
      if (lvl != null) return WoListLevel._(lvl, level, startOverride: startOverride);
    }
    final int? id = abstractOf(numId);
    final XmlElement? abstract = id == null ? null : abstracts[id];
    if (abstract == null) return null;
    for (final XmlElement lvl in _childrenW(abstract, 'lvl')) {
      if (_int(_attrW(lvl, 'ilvl')) == level) return WoListLevel._(lvl, level, startOverride: startOverride);
    }
    return null;
  }

  // The levels whose numbers a list starts again with where it is first
  // used (`w:startOverride`).
  Iterable<int> overriddenLevels(int numId) sync* {
    final XmlElement? num = nums[numId];
    if (num == null) return;
    for (final XmlElement override in _childrenW(num, 'lvlOverride')) {
      final int? level = _int(_attrW(override, 'ilvl'));
      if (level != null && (_childW(override, 'startOverride') != null || _childW(override, 'lvl') != null)) {
        yield level;
      }
    }
  }
}

extension on WoDocument {
  // The labels of all numbered paragraphs of the body, the headers and the
  // footers, counted in reading order; kept until the document changes.
  Map<XmlElement, WoListLabel> _listLabels() {
    final Map<XmlElement, WoListLabel>? cached = _labels;
    if (cached != null && _labelsAt == _changes) return cached;
    final Map<XmlElement, WoListLabel> labels = <XmlElement, WoListLabel>{};
    final _WoNumbering numbering = _numbering;
    if (numbering.nums.isNotEmpty) {
      _addLabels(labels, numbering, paragraphs);
      for (final String part in storyParts) {
        final XmlElement? root = part == mainPart ? null : package.xmlOf(part).rootElement;
        if (root == null || !(_isW(root, 'hdr') || _isW(root, 'ftr'))) continue;
        _addLabels(labels, numbering, WoHeaderFooter._(this, part, root).paragraphs);
      }
    }
    _labels = labels;
    _labelsAt = _changes;
    return labels;
  }

  // The labels in the text box with the text [content], counted for itself.
  Map<XmlElement, WoListLabel> _boxLabels(XmlElement content) {
    if (_boxLabelsAt != _changes) {
      _boxLabelsOf.clear();
      _boxLabelsAt = _changes;
    }
    return _boxLabelsOf.putIfAbsent(content, () {
      final Map<XmlElement, WoListLabel> labels = <XmlElement, WoListLabel>{};
      final _WoNumbering numbering = _numbering;
      if (numbering.nums.isNotEmpty) _addLabels(labels, numbering, WoTextBox._(this, content).paragraphs);
      return labels;
    });
  }

  // Adds the labels of [paragraphs], counted from the start.
  void _addLabels(Map<XmlElement, WoListLabel> labels, _WoNumbering numbering, Iterable<WoParagraph> paragraphs) {
    // the numbers of the levels of each abstract numbering: lists that
    // share one continue each other's numbers, as in Word
    final Map<int, List<int?>> counters = <int, List<int?>>{};
    final Set<int> started = <int>{};
    for (final WoParagraph paragraph in paragraphs) {
      final WoListItem? item = formats.listOf(paragraph);
      if (item == null) continue;
      final WoListLevel? level = numbering.level(item.numId, item.level);
      if (level == null) continue;
      final int key = numbering.abstractOf(item.numId) ?? -item.numId;
      final List<int?> numbers = counters.putIfAbsent(key, () => List<int?>.filled(9, null));
      if (started.add(item.numId)) {
        for (final int l in numbering.overriddenLevels(item.numId)) {
          if (l >= 0 && l < 9) numbers[l] = null;
        }
      }
      final int l = item.level;
      numbers[l] = (numbers[l] ?? level.start - 1) + 1;
      for (int deeper = l + 1; deeper < 9; deeper++) {
        final int? restart = numbering.level(item.numId, deeper)?.restart;
        if (restart == null || (restart > 0 && l < restart)) numbers[deeper] = null;
      }
      final (String text, bool mapped) = _labelText(level, (int n) {
        final WoListLevel? other = n == l ? level : numbering.level(item.numId, n);
        final int value = numbers[n] ?? other?.start ?? 1;
        return _formatNumber(value, level.legal ? 'decimal' : (other?.format ?? 'decimal'));
      });
      labels[paragraph._element] =
          (text: text, format: formats._labelFormat(paragraph, level, symbolMapped: mapped), level: level,
              numId: item.numId, number: numbers[l]!);
    }
  }
}

// The label of [level]: its text with the numbers of the levels; bullets
// of symbol fonts mapped to Unicode (and whether that was done).
(String, bool) _labelText(WoListLevel level, String Function(int level) number) {
  if (level.isBullet) {
    final String font = (level.font ?? '').toLowerCase();
    final StringBuffer out = StringBuffer();
    bool mapped = false;
    for (final int c in level.text.runes) {
      final int code = c >= 0xF000 && c <= 0xF0FF ? c - 0xF000 : c;
      final bool symbolFont = font.contains('symbol') || font.contains('wingdings');
      if (symbolFont || c >= 0xF000 && c <= 0xF0FF) {
        final Map<int, int> table = font.contains('wingdings') ? _wingdings : _symbol;
        out.writeCharCode(table[code] ?? (c >= 0xF000 ? 0x2022 : c));
        mapped = true;
      } else {
        out.writeCharCode(c);
      }
    }
    return (out.toString(), mapped);
  }
  final String text = level.text.replaceAllMapped(RegExp('%([1-9])'), (Match m) => number(int.parse(m.group(1)!) - 1));
  return (text, false);
}

// Characters of the Symbol and Wingdings fonts used as bullets.
const Map<int, int> _symbol = <int, int>{
  0xB7: 0x2022, 0xA7: 0x2663, 0xA8: 0x2666, 0xA9: 0x2665, 0xAA: 0x2660, 0x2D: 0x2212, 0xD8: 0x00AC, //
};
const Map<int, int> _wingdings = <int, int>{
  0xA7: 0x25AA, 0xA8: 0x25FB, 0x6E: 0x25A0, 0x6F: 0x25A1, 0x71: 0x2751, 0x76: 0x2756, 0xD8: 0x27A2, //
  0xFC: 0x2713, 0xFB: 0x2717, 0xE0: 0x2794, 0x9F: 0x2022, 0x77: 0x2B25, 0xA1: 0x25CB, 0x6C: 0x25CF,
};

/// The number [n] in the number format [format] of Word (`w:numFmt`:
/// `lowerRoman`, `upperLetter`, …; null and unknown ones: decimal).
String woFormatNumber(int n, String? format) => _formatNumber(n, format ?? 'decimal');

// A number in a list format.
String _formatNumber(int n, String format) {
  switch (format) {
    case 'none' || 'bullet':
      return '';
    case 'decimalZero':
      return n >= 0 && n < 10 ? '0$n' : '$n';
    case 'upperRoman':
      return _roman(n);
    case 'lowerRoman':
      return _roman(n).toLowerCase();
    case 'upperLetter':
      return _letters(n);
    case 'lowerLetter':
      return _letters(n).toLowerCase();
    case 'numberInDash':
      return '- $n -';
    case 'decimalEnclosedCircle':
      return n >= 1 && n <= 20 ? String.fromCharCode(0x2460 + n - 1) : '$n';
    default:
      return '$n';
  }
}

// Roman numerals (Word writes larger numbers with more M).
String _roman(int n) {
  if (n <= 0) return '$n';
  const List<(int, String)> values = <(int, String)>[
    (1000, 'M'), (900, 'CM'), (500, 'D'), (400, 'CD'), (100, 'C'), (90, 'XC'), //
    (50, 'L'), (40, 'XL'), (10, 'X'), (9, 'IX'), (5, 'V'), (4, 'IV'), (1, 'I'),
  ];
  final StringBuffer out = StringBuffer();
  int rest = n;
  for (final (int value, String digits) in values) {
    while (rest >= value) {
      out.write(digits);
      rest -= value;
    }
  }
  return out.toString();
}

// Letters as Word counts them: A … Z, AA … ZZ, AAA …
String _letters(int n) {
  if (n <= 0) return '$n';
  final String letter = String.fromCharCode(0x41 + (n - 1) % 26);
  return letter * ((n - 1) ~/ 26 + 1);
}
