// Effective formatting: document defaults, styles, theme fonts and direct
// formatting resolved into one value per property.

part of '../../wo_docx.dart';

/// Relationship type of the theme part.
const String woRelTheme = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme';

/// Relationship type of the font table part.
const String woRelFontTable = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/fontTable';

const String _woNsA = 'http://schemas.openxmlformats.org/drawingml/2006/main';

/// The effective character formatting of a run: what the document
/// defaults, the paragraph and character styles and the direct formatting
/// give together. Sizes are in half points, distances in twips.
///
/// ```dart
/// final WoRunFormat format = document.formats.runFormat(paragraph, run);
/// print('${format.font} ${format.fontSize / 2} pt');
/// ```
class WoRunFormat {
  /// Creates a format; the defaults are those of Word without a styles part
  /// (Times New Roman, 10 pt).
  const WoRunFormat({
    this.font = 'Times New Roman',
    this.fontOther = 'Times New Roman',
    this.fontKind,
    this.fontSize = 20,
    this.bold = false,
    this.italic = false,
    this.caps = false,
    this.smallCaps = false,
    this.hidden = false,
    this.strike = false,
    this.doubleStrike = false,
    this.underline,
    this.underlineColor,
    this.color,
    this.highlight,
    this.shading,
    this.verticalAlign,
    this.kern = 0,
    this.characterSpacing = 0,
    this.scale = 100,
    this.position = 0,
    this.language,
  });

  /// The font of ASCII characters (`w:rFonts/@w:ascii`, or the theme font).
  final String font;

  /// The font of other characters (`w:rFonts/@w:hAnsi`, or the theme font).
  final String fontOther;

  /// The generic kind of [font] from the font table (`w:family`): `roman`,
  /// `swiss`, `modern`, `script`, `decorative`, `auto`; null if unknown.
  /// Chooses a similar font when there are no metrics for [font].
  final String? fontKind;

  /// The font size in half points (`w:sz`).
  final int fontSize;

  /// Bold.
  final bool bold;

  /// Italic.
  final bool italic;

  /// All capitals.
  final bool caps;

  /// Small capitals.
  final bool smallCaps;

  /// Hidden (`w:vanish`): not shown and not laid out.
  final bool hidden;

  /// Strikethrough.
  final bool strike;

  /// Double strikethrough.
  final bool doubleStrike;

  /// The underline (`single`, `double`, …), null for none.
  final String? underline;

  /// The colour of the underline as `RRGGBB` (`w:u/@w:color`), null for
  /// the text colour.
  final String? underlineColor;

  /// The text colour as `RRGGBB`, null for automatic.
  final String? color;

  /// The highlight colour (`yellow`, …), null for none.
  final String? highlight;

  /// The background of the text (`w:shd`) as `RRGGBB`, null for none.
  final String? shading;

  /// `superscript` or `subscript`, null for the baseline.
  final String? verticalAlign;

  /// Kerning from this font size on, in half points (`w:kern`); 0 for none.
  final int kern;

  /// Extra space after each character in twips (`w:spacing`, may be
  /// negative).
  final int characterSpacing;

  /// Horizontal scale in percent (`w:w`).
  final int scale;

  /// Raised (positive) or lowered text in half points (`w:position`).
  final int position;

  /// The language of the text (`w:lang/@w:val`, e.g. `de-DE`), null if not
  /// given anywhere. Chooses the hyphenation patterns.
  final String? language;

  /// Whether pairs of characters are kerned at this size.
  bool get kerning => kern > 0 && fontSize >= kern;

  /// The same text as a tracked change shows it: in [color], underlined
  /// ([underline] in [underlineColor]) or struck through, whatever the text
  /// itself has of these.
  WoRunFormat tracked({required String color, String? underline, String? underlineColor, bool strike = false, bool doubleStrike = false}) =>
      WoRunFormat(
        font: font,
        fontOther: fontOther,
        fontKind: fontKind,
        fontSize: fontSize,
        bold: bold,
        italic: italic,
        caps: caps,
        smallCaps: smallCaps,
        hidden: hidden,
        strike: strike || this.strike && !doubleStrike,
        doubleStrike: doubleStrike || this.doubleStrike && !strike,
        underline: underline ?? this.underline,
        underlineColor: underline == null ? this.underlineColor : underlineColor,
        color: color,
        highlight: highlight,
        shading: shading,
        verticalAlign: verticalAlign,
        kern: kern,
        characterSpacing: characterSpacing,
        scale: scale,
        position: position,
        language: language,
      );

  @override
  bool operator ==(Object other) =>
      other is WoRunFormat &&
      other.font == font &&
      other.fontOther == fontOther &&
      other.fontKind == fontKind &&
      other.fontSize == fontSize &&
      other.bold == bold &&
      other.italic == italic &&
      other.caps == caps &&
      other.smallCaps == smallCaps &&
      other.hidden == hidden &&
      other.strike == strike &&
      other.doubleStrike == doubleStrike &&
      other.underline == underline &&
      other.underlineColor == underlineColor &&
      other.color == color &&
      other.highlight == highlight &&
      other.shading == shading &&
      other.verticalAlign == verticalAlign &&
      other.kern == kern &&
      other.characterSpacing == characterSpacing &&
      other.scale == scale &&
      other.position == position &&
      other.language == language;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        font, fontOther, fontKind, fontSize, bold, italic, caps, smallCaps, hidden, strike,
        doubleStrike, underline, underlineColor, color, highlight, shading, verticalAlign, kern, characterSpacing, scale,
        position, language,
      ]);

  @override
  String toString() => 'WoRunFormat($font ${fontSize / 2}pt'
      '${bold ? ' bold' : ''}${italic ? ' italic' : ''})';
}

/// A tab stop: its position in twips from the left edge of the text area
/// (as in the file, not from the indent), its alignment
/// (`left`/`start`, `center`, `right`/`end`, `decimal`, `bar`) and
/// leader (`none`, `dot`, `hyphen`, `underscore`, …).
typedef WoTabStop = ({int position, String alignment, String leader});

/// The effective paragraph formatting: document defaults, paragraph style
/// (with the styles it is based on) and direct formatting together.
/// Distances are in twips.
class WoParagraphFormat {
  /// Creates a format; the defaults are those of Word without a styles part.
  const WoParagraphFormat({
    this.styleId,
    this.alignment = 'left',
    this.indentLeft = 0,
    this.indentRight = 0,
    this.indentFirstLine = 0,
    this.spaceBefore = 0,
    this.spaceAfter = 0,
    this.lineSpacing = 240,
    this.lineRule = 'auto',
    this.contextualSpacing = false,
    this.keepWithNext = false,
    this.keepLines = false,
    this.widowControl = true,
    this.pageBreakBefore = false,
    this.tabs = const <WoTabStop>[],
    this.suppressAutoHyphens = false,
    this.shading,
    this.borders,
  });

  /// The paragraph style, null for the default paragraph style.
  final String? styleId;

  /// `left`, `center`, `right`, `both` (justified), `distribute`;
  /// `start`/`end` are given as `left`/`right`.
  final String alignment;

  /// Indent of the left edge.
  final int indentLeft;

  /// Indent of the right edge.
  final int indentRight;

  /// Indent of the first line relative to [indentLeft]; negative for a
  /// hanging indent.
  final int indentFirstLine;

  /// Space before the paragraph.
  final int spaceBefore;

  /// Space after the paragraph.
  final int spaceAfter;

  /// Line spacing: in 240ths of a line for [lineRule] `auto`, else twips.
  final int lineSpacing;

  /// `auto`, `exact` or `atLeast`.
  final String lineRule;

  /// No space between paragraphs of the same style (`w:contextualSpacing`).
  final bool contextualSpacing;

  /// Keep with the next paragraph.
  final bool keepWithNext;

  /// Keep the lines of the paragraph on one page.
  final bool keepLines;

  /// Avoid single first or last lines on a page.
  final bool widowControl;

  /// Start the paragraph on a new page.
  final bool pageBreakBefore;

  /// The custom tab stops, sorted by position (cleared ones removed).
  final List<WoTabStop> tabs;

  /// No automatic hyphenation in this paragraph (`w:suppressAutoHyphens`).
  final bool suppressAutoHyphens;

  /// The background of the paragraph (`w:shd`) as `RRGGBB`, null for none.
  final String? shading;

  /// The borders of the paragraph (`w:pBdr`), null if it has none that can
  /// be seen.
  final WoParagraphBorders? borders;
}

/// A border of a paragraph: the line and its distance from the text in
/// points (`w:space`).
typedef WoParagraphBorder = ({WoBorder line, int space});

/// The borders of a paragraph; null where there is none (or only a hidden
/// one). [between] is the line between paragraphs that have the same
/// borders and indents: these share one box, see `WoParagraphFrame` in
/// `wo_layout`.
typedef WoParagraphBorders = ({
  WoParagraphBorder? top,
  WoParagraphBorder? left,
  WoParagraphBorder? bottom,
  WoParagraphBorder? right,
  WoParagraphBorder? between,
});

// The borders in the `w:pBdr` of [levels] (highest priority first): each
// edge from the first level that has it. Null if none can be seen.
WoParagraphBorders? _paragraphBorders(List<XmlElement> levels, WoFormats formats) {
  final List<XmlElement> given = <XmlElement>[
    for (final XmlElement pPr in levels) ?_childW(pPr, 'pBdr'),
  ];
  if (given.isEmpty) return null;
  WoParagraphBorder? edge(String name, [String? other]) {
    for (final XmlElement borders in given) {
      final XmlElement? element = _childW(borders, name) ?? (other == null ? null : _childW(borders, other));
      if (element == null) continue;
      final WoBorder? line = _border(element, formats);
      if (!woBorderVisible(line)) return null;
      return (line: line!, space: (_int(_attrW(element, 'space')) ?? 0).clamp(0, 31));
    }
    return null;
  }

  final WoParagraphBorders result = (
    top: edge('top'),
    left: edge('left', 'start'),
    bottom: edge('bottom'),
    right: edge('right', 'end'),
    between: edge('between'),
  );
  return result == (top: null, left: null, bottom: null, right: null, between: null) ? null : result;
}

/// A border line: its style (`single`, `double`, `dotted`, `dashed`,
/// `thick`, …; `nil` or `none` for no line, which hides a border given
/// elsewhere), width in eighths of a point (`w:sz`) and colour as `RRGGBB`
/// (null for automatic, i.e. black).
typedef WoBorder = ({String style, int size, String? color});

/// The borders of a table or a cell: the outer edges and, for a table, the
/// lines between rows ([insideH]) and columns ([insideV]). Null where
/// nothing is given.
typedef WoBorders = ({
  WoBorder? top,
  WoBorder? left,
  WoBorder? bottom,
  WoBorder? right,
  WoBorder? insideH,
  WoBorder? insideV,
});

/// Whether [border] draws a line (not null, `nil` or `none`).
bool woBorderVisible(WoBorder? border) =>
    border != null && border.style != 'nil' && border.style != 'none' && border.size > 0;

WoBorder? _border(XmlElement? element, WoFormats formats) {
  if (element == null) return null;
  final String style = _attrW(element, 'val') ?? 'single';
  final String? color = formats._colour(element, 'color');
  return (style: style, size: _int(_attrW(element, 'sz')) ?? 4, color: color);
}

// The borders in [levels] (`w:tblBorders` or `w:tcBorders` elements,
// highest priority first): each edge from the first level that has it.
WoBorders _borders(List<XmlElement> levels, WoFormats formats) {
  WoBorder? edge(List<String> names) {
    for (final XmlElement borders in levels) {
      for (final String name in names) {
        final XmlElement? element = _childW(borders, name);
        if (element != null) return _border(element, formats);
      }
    }
    return null;
  }

  return (
    top: edge(<String>['top']),
    left: edge(<String>['left', 'start']),
    bottom: edge(<String>['bottom']),
    right: edge(<String>['right', 'end']),
    insideH: edge(<String>['insideH']),
    insideV: edge(<String>['insideV']),
  );
}

// The colour of a `w:shd`: the fill, or the pattern colour of a solid
// pattern; null for none or automatic.
String? _shading(XmlElement? shd, WoFormats formats) {
  if (shd == null) return null;
  final String? pattern = _attrW(shd, 'val');
  if (pattern == 'nil') return null;
  final String? colour =
      pattern == 'solid' ? formats._colour(shd, 'color') : formats._colour(shd, 'fill', theme: 'themeFill');
  return colour == null || colour.length != 6 ? null : colour.toUpperCase();
}

/// Resolves the effective formatting of paragraphs and runs of a document
/// from `styles.xml`, the theme fonts, the font table and the direct
/// formatting ([WoDocument.formats]).
///
/// Toggle properties (bold, italic, caps, …) follow Word: the values of
/// the table, paragraph and character styles are combined with exclusive or; direct formatting sets the value.
///
/// Paragraphs in tables also take the formatting of the table style for
/// their cell, below that of their paragraph style. Colours of the theme
/// go before the `RRGGBB` value stored with them, as in Word.
class WoFormats {
  WoFormats._(this.document) {
    final WoDocxPackage package = document.package;
    final String? stylesPart = package.partOfType(document.mainPart, woRelStyles);
    if (stylesPart != null) {
      final XmlElement root = package.xmlOf(stylesPart).rootElement;
      final XmlElement? defaults = _childW(root, 'docDefaults');
      _defaultRPr = _childW(_childW(defaults ?? root, 'rPrDefault') ?? root, 'rPr');
      _defaultPPr = _childW(_childW(defaults ?? root, 'pPrDefault') ?? root, 'pPr');
      for (final XmlElement style in _childrenW(root, 'style')) {
        final String? id = _attrW(style, 'styleId');
        final String type = _attrW(style, 'type') ?? 'paragraph';
        if (id == null) continue;
        _styles['$type:$id'] = style;
        final String? isDefault = _attrW(style, 'default');
        if (isDefault == '1' || isDefault == 'true' || isDefault == 'on') {
          _defaultStyles[type] ??= id;
        }
      }
    }
    final String? themePart = package.partOfType(document.mainPart, woRelTheme);
    if (themePart != null) {
      for (final XmlElement element in package.xmlOf(themePart).rootElement.descendantElements) {
        if (element.name.namespaceUri != _woNsA) continue;
        final String local = element.name.local;
        if (local == 'clrScheme') {
          for (final XmlElement colour in element.childElements) {
            final XmlElement? value = colour.childElements.firstOrNull;
            final String? rgb = value?.getAttribute(value.name.local == 'sysClr' ? 'lastClr' : 'val');
            if (rgb != null && rgb.length == 6) _themeColours[colour.name.local] = rgb.toUpperCase();
          }
        }
        if (local != 'majorFont' && local != 'minorFont') continue;
        final String which = local == 'majorFont' ? 'major' : 'minor';
        for (final XmlElement script in element.childElements) {
          final String? face = script.getAttribute('typeface');
          if (face == null || face.isEmpty) continue;
          switch (script.name.local) {
            case 'latin':
              _themeFonts['${which}Latin'] = face;
            case 'ea':
              _themeFonts['${which}EastAsia'] = face;
            case 'cs':
              _themeFonts['${which}Bidi'] = face;
          }
        }
      }
    }
    final String? fontPart = package.partOfType(document.mainPart, woRelFontTable);
    if (fontPart != null) {
      for (final XmlElement font in _childrenW(package.xmlOf(fontPart).rootElement, 'font')) {
        final String? name = _attrW(font, 'name');
        final String? kind = _childValW(font, 'family');
        if (name != null && kind != null) _fontKinds[name] = kind;
      }
    }
    final String? settingsPart = package.partOfType(document.mainPart, woRelSettings);
    if (settingsPart != null) {
      final XmlElement root = package.xmlOf(settingsPart).rootElement;
      _defaultTabStop = _int(_childValW(root, 'defaultTabStop')) ?? 720;
      final XmlElement? hyphenation = _childW(root, 'autoHyphenation');
      _autoHyphenation = hyphenation != null && _onOff(hyphenation);
      _hyphenationZone = _int(_childValW(root, 'hyphenationZone')) ?? 360;
      _consecutiveHyphenLimit = _int(_childValW(root, 'consecutiveHyphenLimit')) ?? 0;
      final XmlElement? evenAndOdd = _childW(root, 'evenAndOddHeaders');
      _evenAndOddHeaders = evenAndOdd != null && _onOff(evenAndOdd);
      final XmlElement? caps = _childW(root, 'doNotHyphenateCaps');
      _doNotHyphenateCaps = caps != null && _onOff(caps);
      final XmlElement? mapping = _childW(root, 'clrSchemeMapping');
      for (final (String name, String attribute) in const <(String, String)>[
        ('background1', 'bg1'), ('text1', 't1'), ('background2', 'bg2'), ('text2', 't2'),
      ]) {
        final String? mapped = _attrW(mapping, attribute);
        if (mapped != null) _themeNames[name] = _themeNames[mapped] ?? mapped;
      }
      final XmlElement? compat = _childW(root, 'compat');
      if (compat != null) {
        for (final XmlElement setting in _childrenW(compat, 'compatSetting')) {
          if (_attrW(setting, 'name') == 'compatibilityMode' &&
              _attrW(setting, 'uri') == 'http://schemas.microsoft.com/office/word') {
            _compatibilityMode = _int(_attrW(setting, 'val')) ?? 0;
          }
        }
      }
    }
  }

  /// The document.
  final WoDocument document;

  XmlElement? _defaultRPr;
  XmlElement? _defaultPPr;
  final Map<String, XmlElement> _styles = <String, XmlElement>{};
  final Map<String, String> _defaultStyles = <String, String>{};
  final Map<String, String> _themeFonts = <String, String>{};
  final Map<String, String> _fontKinds = <String, String>{};

  // The colours of the theme by their name in it, and those names by the
  // values of `w:themeColor`.
  final Map<String, String> _themeColours = <String, String>{};
  final Map<String, String> _themeNames = <String, String>{
    'dark1': 'dk1', 'light1': 'lt1', 'dark2': 'dk2', 'light2': 'lt2', //
    'text1': 'dk1', 'background1': 'lt1', 'text2': 'dk2', 'background2': 'lt2',
    'hyperlink': 'hlink', 'followedHyperlink': 'folHlink',
  };
  int _defaultTabStop = 720;
  bool _autoHyphenation = false;
  int _hyphenationZone = 360;
  int _consecutiveHyphenLimit = 0;
  bool _evenAndOddHeaders = false;
  bool _doNotHyphenateCaps = false;
  int _compatibilityMode = 0;

  /// The distance of the default tab stops in twips (`w:defaultTabStop`,
  /// 720 = half an inch if not given).
  int get defaultTabStop => _defaultTabStop;

  /// Whether the document asks for automatic hyphenation
  /// (`w:autoHyphenation`).
  bool get autoHyphenation => _autoHyphenation;

  /// Whether even pages have their own headers and footers
  /// (`w:evenAndOddHeaders`), those of the type `even`.
  bool get evenAndOddHeaders => _evenAndOddHeaders;

  /// The hyphenation zone in twips (`w:hyphenationZone`, 360 = a quarter
  /// inch if not given): a word is hyphenated only where the line would
  /// otherwise leave more space than this at its end.
  int get hyphenationZone => _hyphenationZone;

  /// The most lines in a row that may end with a hyphen
  /// (`w:consecutiveHyphenLimit`); 0 for no limit.
  int get consecutiveHyphenLimit => _consecutiveHyphenLimit;

  /// Words in capitals are not hyphenated (`w:doNotHyphenateCaps`).
  bool get doNotHyphenateCaps => _doNotHyphenateCaps;

  /// The Word version whose layout the document asks for
  /// (`w:compatSetting` `compatibilityMode`): 15 for Word 2013 and later,
  /// 14 for Word 2010, 12 for Word 2007; 0 if the document does not say
  /// (Word then lays it out like an older version).
  int get compatibilityMode => _compatibilityMode;

  /// The generic kind of [font] from the font table (`roman`, `swiss`,
  /// `modern`, …), or null.
  String? fontKindOf(String font) => _fontKinds[font];

  /// The theme font for a `w:asciiTheme` value such as `minorHAnsi`, or
  /// null.
  String? themeFont(String theme) {
    final bool major = theme.startsWith('major');
    final String script = theme.endsWith('EastAsia')
        ? 'EastAsia'
        : theme.endsWith('Bidi')
            ? 'Bidi'
            : 'Latin';
    return _themeFonts['${major ? 'major' : 'minor'}$script'];
  }

  // A colour of [element]: that of the theme if one is named in
  // [theme] (made lighter by the attribute `…Tint`, darker by `…Shade`),
  // else the value of [attribute]; null for none or `auto`.
  String? _colour(XmlElement? element, String attribute, {String theme = 'themeColor'}) {
    if (element == null) return null;
    final String? name = _attrW(element, theme);
    final String? base = name == null ? null : _themeColours[_themeNames[name] ?? name];
    if (base != null) {
      final String prefix = theme == 'themeColor' ? 'theme' : theme;
      return _tinted(base, tint: int.tryParse(_attrW(element, '${prefix}Tint') ?? '', radix: 16),
          shade: int.tryParse(_attrW(element, '${prefix}Shade') ?? '', radix: 16));
    }
    final String? value = _attrW(element, attribute);
    return value == 'auto' ? null : value;
  }

  // [rgb] with its lightness (HSL) scaled: towards white by a [tint],
  // towards black by a [shade] (255 for no change), rounded down as Word
  // does.
  static String _tinted(String rgb, {int? tint, int? shade}) {
    if ((tint == null || tint == 255) && (shade == null || shade == 255)) return rgb;
    final int? value = int.tryParse(rgb, radix: 16);
    if (value == null) return rgb;
    final double r = ((value >> 16) & 0xff) / 255;
    final double g = ((value >> 8) & 0xff) / 255;
    final double b = (value & 0xff) / 255;
    final double high = max(r, max(g, b));
    final double low = min(r, min(g, b));
    double lightness = (high + low) / 2;
    final double chroma = high - low;
    final double saturation = chroma == 0 ? 0 : chroma / (1 - (2 * lightness - 1).abs());
    if (tint != null) lightness = lightness * tint / 255 + 1 - tint / 255;
    if (shade != null) lightness = lightness * shade / 255;
    // The hue stays, so every channel keeps its place between the lowest
    // and the highest one.
    final double newChroma = (1 - (2 * lightness - 1).abs()) * saturation;
    final double newLow = lightness - newChroma / 2;
    String channel(double c) => ((chroma == 0 ? lightness : newLow + (c - low) / chroma * newChroma) * 255 + 1e-6)
        .floor()
        .clamp(0, 255)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    return '${channel(r)}${channel(g)}${channel(b)}';
  }

  // ---------------------------------------------------------------- styles

  // The properties element [local] (`pPr` or `rPr`) of a style and the
  // styles it is based on, nearest first.
  List<XmlElement> _chain(String type, String? id, String local) {
    final List<XmlElement> result = <XmlElement>[];
    final Set<String> seen = <String>{};
    String? current = id ?? _defaultStyles[type];
    while (current != null && seen.add(current)) {
      final XmlElement? style = _styles['$type:$current'];
      if (style == null) break;
      final XmlElement? props = _childW(style, local);
      if (props != null) result.add(props);
      current = _childValW(style, 'basedOn');
    }
    return result;
  }

  String? _paragraphStyleOf(WoParagraph paragraph) {
    final String? id = paragraph.properties.styleId;
    return id != null && _styles.containsKey('paragraph:$id') ? id : null;
  }

  // ------------------------------------------------------------ paragraphs

  /// The name of the paragraph style of [paragraph] (`w:name`, as Word
  /// writes it: "Normal", "heading 1"), that of the default paragraph
  /// style if it has none; null if the document defines none.
  String? paragraphStyleName(WoParagraph paragraph) {
    final String? id = _paragraphStyleOf(paragraph) ?? _defaultStyles['paragraph'];
    final XmlElement? style = id == null ? null : _styles['paragraph:$id'];
    return style == null ? null : _childValW(style, 'name') ?? id;
  }

  /// The names of the paragraph styles the document defines, as Word writes
  /// them ("Normal", "heading 1").
  List<String> get paragraphStyleNames => <String>[
        for (final MapEntry<String, XmlElement> entry in _styles.entries)
          if (entry.key.startsWith('paragraph:')) _childValW(entry.value, 'name') ?? entry.key.substring(10),
      ];

  /// The name of the style that follows the paragraph style of
  /// [paragraph] after Enter at its end (`w:next`), null if it is the same
  /// style or none is given (Heading 1 is followed by Normal).
  String? nextParagraphStyleName(WoParagraph paragraph) {
    final String? id = _paragraphStyleOf(paragraph) ?? _defaultStyles['paragraph'];
    final XmlElement? style = id == null ? null : _styles['paragraph:$id'];
    final String? next = style == null ? null : _childValW(style, 'next');
    if (next == null || next == id) return null;
    final XmlElement? nextStyle = _styles['paragraph:$next'];
    return nextStyle == null ? null : _childValW(nextStyle, 'name') ?? next;
  }

  // The id of the style of [type] named [name] (case ignored).
  String? _styleIdByName(String type, String name) {
    final String wanted = name.toLowerCase();
    for (final MapEntry<String, XmlElement> entry in _styles.entries) {
      if (!entry.key.startsWith('$type:')) continue;
      if (_childValW(entry.value, 'name')?.toLowerCase() == wanted) return entry.key.substring(type.length + 1);
    }
    return null;
  }

  /// The id of the paragraph style named [name] (case ignored), null if the
  /// document has no such style.
  String? paragraphStyleId(String name) {
    final String wanted = name.toLowerCase();
    for (final MapEntry<String, XmlElement> entry in _styles.entries) {
      if (!entry.key.startsWith('paragraph:')) continue;
      if (_childValW(entry.value, 'name')?.toLowerCase() == wanted) return entry.key.substring(10);
    }
    return null;
  }

  /// The effective paragraph formatting of [paragraph].
  WoParagraphFormat paragraphFormat(WoParagraph paragraph) {
    final XmlElement? direct = _childW(paragraph._element, 'pPr');
    final String? styleId = _paragraphStyleOf(paragraph);
    final WoListItem? item = listOf(paragraph);
    // Highest priority first; the level of a list between the paragraph
    // and its style.
    final List<XmlElement> levels = <XmlElement>[
      ?direct,
      ?(item == null ? null : document._numbering.level(item.numId, item.level)?._pPr),
      ..._chain('paragraph', styleId, 'pPr'),
      ..._tableStyleLevels(paragraph._element, 'pPr'),
      ?_defaultPPr,
    ];
    String? attr(String child, String local) {
      for (final XmlElement pPr in levels) {
        final String? value = _attrW(_childW(pPr, child), local);
        if (value != null) return value;
      }
      return null;
    }

    bool toggle(String local, bool fallback) {
      for (final XmlElement pPr in levels) {
        final XmlElement? element = _childW(pPr, local);
        if (element != null) return _onOff(element);
      }
      return fallback;
    }

    String? val(String local) {
      for (final XmlElement pPr in levels) {
        final String? value = _childValW(pPr, local);
        if (value != null) return value;
      }
      return null;
    }

    // Indents: the attributes of one w:ind belong together (firstLine and
    // hanging exclude each other), so take each from the nearest level.
    int indentFirst = 0;
    for (final XmlElement pPr in levels) {
      final XmlElement? ind = _childW(pPr, 'ind');
      final int? hanging = _int(_attrW(ind, 'hanging'));
      final int? first = _int(_attrW(ind, 'firstLine'));
      if (hanging != null) {
        indentFirst = -hanging;
        break;
      }
      if (first != null) {
        indentFirst = first;
        break;
      }
    }
    String alignment = val('jc') ?? 'left';
    if (alignment == 'start') alignment = 'left';
    if (alignment == 'end') alignment = 'right';
    final int? line = _int(attr('spacing', 'line'));
    return WoParagraphFormat(
      styleId: styleId,
      alignment: alignment,
      indentLeft: _int(attr('ind', 'left') ?? attr('ind', 'start')) ?? 0,
      indentRight: _int(attr('ind', 'right') ?? attr('ind', 'end')) ?? 0,
      indentFirstLine: indentFirst,
      spaceBefore: _int(attr('spacing', 'before')) ?? 0,
      spaceAfter: _int(attr('spacing', 'after')) ?? 0,
      lineSpacing: line ?? 240,
      lineRule: line == null ? 'auto' : (attr('spacing', 'lineRule') ?? 'auto'),
      contextualSpacing: toggle('contextualSpacing', false),
      keepWithNext: toggle('keepNext', false),
      keepLines: toggle('keepLines', false),
      widowControl: toggle('widowControl', true),
      pageBreakBefore: toggle('pageBreakBefore', false),
      tabs: _tabs(levels),
      suppressAutoHyphens: toggle('suppressAutoHyphens', false),
      shading: _shading(() {
        for (final XmlElement pPr in levels) {
          final XmlElement? shd = _childW(pPr, 'shd');
          if (shd != null) return shd;
        }
        return null;
      }(), this),
      borders: _paragraphBorders(levels, this),
    );
  }

  /// The list of [paragraph]: from its own `w:numPr`, else from its
  /// paragraph style (and the styles it is based on); null if it is in no
  /// list (none given, `numId` 0, or a list without that level).
  WoListItem? listOf(WoParagraph paragraph) {
    int? numId;
    int? level;
    final XmlElement? direct = _childW(paragraph._element, 'pPr');
    for (final XmlElement pPr in <XmlElement>[
      ?direct,
      ..._chain('paragraph', _paragraphStyleOf(paragraph), 'pPr'),
    ]) {
      final XmlElement? numPr = _childW(pPr, 'numPr');
      if (numPr == null) continue;
      numId ??= _int(_childValW(numPr, 'numId'));
      level ??= _int(_childValW(numPr, 'ilvl'));
      if (numId != null && level != null) break;
    }
    if (numId == null || numId == 0) return null;
    final int l = (level ?? 0).clamp(0, 8);
    if (document._numbering.level(numId, l) == null) return null;
    return (numId: numId, level: l);
  }

  // The formatting of the label of a list: that of the paragraph mark with
  // the run properties of the level over it; without the fonts of the
  // level where a bullet of a symbol font was mapped to Unicode.
  WoRunFormat _labelFormat(WoParagraph paragraph, WoListLevel level, {required bool symbolMapped}) {
    XmlElement? rPr = level._rPr;
    if (rPr != null && symbolMapped) {
      rPr = rPr.copy()..children.removeWhere((XmlNode n) => _isW(n, 'rFonts'));
    }
    final XmlElement? mark = _childW(_childW(paragraph._element, 'pPr') ?? paragraph._element, 'rPr');
    return _runFormat(paragraph, rPr, below: mark);
  }

  List<WoTabStop> _tabs(List<XmlElement> levels) {
    // From the lowest level up: later levels add stops or clear them.
    final Map<int, WoTabStop> stops = <int, WoTabStop>{};
    for (final XmlElement pPr in levels.reversed) {
      final XmlElement? tabs = _childW(pPr, 'tabs');
      if (tabs == null) continue;
      for (final XmlElement tab in _childrenW(tabs, 'tab')) {
        final int? position = _int(_attrW(tab, 'pos'));
        if (position == null) continue;
        String alignment = _attrW(tab, 'val') ?? 'left';
        if (alignment == 'clear') {
          stops.remove(position);
          continue;
        }
        if (alignment == 'start') alignment = 'left';
        if (alignment == 'end') alignment = 'right';
        stops[position] = (position: position, alignment: alignment, leader: _attrW(tab, 'leader') ?? 'none');
      }
    }
    final List<int> positions = stops.keys.toList()..sort();
    return <WoTabStop>[for (final int p in positions) stops[p]!];
  }

  // ---------------------------------------------------------------- tables

  /// The borders of [table]: direct formatting (`w:tblPr/w:tblBorders`),
  /// then the table style and the styles it is based on. The conditional
  /// formatting of the style (first row, banded rows, …) belongs to the
  /// cells: [WoTableFormats.cellFormat].
  WoBorders tableBorders(WoTable table) {
    final XmlElement? direct = _childW(table._element, 'tblPr');
    final List<XmlElement> levels = <XmlElement>[
      ?(direct == null ? null : _childW(direct, 'tblBorders')),
      for (final XmlElement tblPr in _chain('table', table.styleId, 'tblPr')) ?_childW(tblPr, 'tblBorders'),
    ];
    return _borders(levels, this);
  }

  // ------------------------------------------------------------------ runs

  /// The effective character formatting of [run] in [paragraph].
  WoRunFormat runFormat(WoParagraph paragraph, WoRun run) =>
      _runFormat(paragraph, _childW(run._element, 'rPr'));

  /// The effective character formatting of the paragraph mark of
  /// [paragraph] (`w:pPr/w:rPr`); it gives the height of an empty
  /// paragraph.
  WoRunFormat paragraphMarkFormat(WoParagraph paragraph) =>
      _runFormat(paragraph, _childW(_childW(paragraph._element, 'pPr') ?? paragraph._element, 'rPr'));

  // Word shows the links in a table of contents as plain text, though they
  // have the style "Hyperlink". (It goes by the field; here it is the style
  // of the entries.)
  bool _isPlainLink(String? styleId, String characterStyleId) {
    if (_childValW(_styles['character:$characterStyleId'], 'name')?.toLowerCase() != 'hyperlink') return false;
    final String name = (_childValW(_styles['paragraph:$styleId'], 'name') ?? '').toLowerCase();
    return name.startsWith('toc ') || name == 'table of figures';
  }

  WoRunFormat _runFormat(WoParagraph paragraph, XmlElement? direct, {XmlElement? below}) {
    final String? styleId = _paragraphStyleOf(paragraph);
    final List<XmlElement> paragraphStyle = _chain('paragraph', styleId, 'rPr');
    final String? characterStyleId = direct == null ? null : _childValW(direct, 'rStyle');
    final List<XmlElement> characterStyle = characterStyleId == null || _isPlainLink(styleId, characterStyleId)
        ? <XmlElement>[]
        : _chain('character', characterStyleId, 'rPr');
    final List<XmlElement> tableStyle = _tableStyleLevels(paragraph._element, 'rPr');
    // Highest priority first, for properties that are not toggles.
    final List<XmlElement> levels = <XmlElement>[
      ?direct,
      ?below,
      ...characterStyle,
      ...paragraphStyle,
      ...tableStyle,
      ?_defaultRPr,
    ];

    XmlElement? child(String local) {
      for (final XmlElement rPr in levels) {
        final XmlElement? element = _childW(rPr, local);
        if (element != null) return element;
      }
      return null;
    }

    String? val(String local) => _attrW(child(local), 'val');

    bool? nearest(List<XmlElement> chain, String local) {
      for (final XmlElement rPr in chain) {
        final XmlElement? element = _childW(rPr, local);
        if (element != null) return _onOff(element);
      }
      return null;
    }

    bool toggle(String local) {
      for (final XmlElement rPr in <XmlElement>[?direct, ?below]) {
        final XmlElement? element = _childW(rPr, local);
        if (element != null) return _onOff(element);
      }
      final bool? inParagraphStyle = nearest(paragraphStyle, local);
      final bool? inCharacterStyle = nearest(characterStyle, local);
      final bool? inTableStyle = nearest(tableStyle, local);
      if (inParagraphStyle == null && inCharacterStyle == null && inTableStyle == null) {
        return nearest(<XmlElement>[?_defaultRPr], local) ?? false;
      }
      return ((inParagraphStyle ?? false) != (inCharacterStyle ?? false)) != (inTableStyle ?? false);
    }

    String? fontOf(String attribute, String themeAttribute) {
      for (final XmlElement rPr in levels) {
        final XmlElement? fonts = _childW(rPr, 'rFonts');
        if (fonts == null) continue;
        final String? theme = _attrW(fonts, themeAttribute);
        if (theme != null) {
          final String? face = themeFont(theme);
          if (face != null) return face;
        }
        final String? name = _attrW(fonts, attribute);
        if (name != null) return name;
      }
      return null;
    }

    final String font = fontOf('ascii', 'asciiTheme') ?? 'Times New Roman';
    final String fontOther = fontOf('hAnsi', 'hAnsiTheme') ?? font;
    String? underline = val('u');
    if (underline == 'none') underline = null;
    final String? underlineColor = _colour(child('u'), 'color');
    final String? color = _colour(child('color'), 'val');
    String? highlight = val('highlight');
    if (highlight == 'none') highlight = null;
    String? verticalAlign = val('vertAlign');
    if (verticalAlign == 'baseline') verticalAlign = null;
    return WoRunFormat(
      font: font,
      fontOther: fontOther,
      fontKind: _fontKinds[font],
      fontSize: _int(val('sz')) ?? 20,
      bold: toggle('b'),
      italic: toggle('i'),
      caps: toggle('caps'),
      smallCaps: toggle('smallCaps'),
      hidden: toggle('vanish'),
      strike: toggle('strike'),
      doubleStrike: toggle('dstrike'),
      underline: underline,
      underlineColor: underlineColor,
      color: color,
      highlight: highlight,
      shading: _shading(child('shd'), this),
      verticalAlign: verticalAlign,
      kern: _int(val('kern')) ?? 0,
      characterSpacing: _int(val('spacing')) ?? 0,
      scale: _int(val('w')) ?? 100,
      position: _int(val('position')) ?? 0,
      language: val('lang'),
    );
  }
}
