// Tables of contents: finding them, their instruction, and the headings
// they list.

part of '../../wo_docx.dart';

/// Gives the page number shown for a heading in a table of contents: the
/// text at [heading] (`iv`), or null if the page is not known. `wo_layout`
/// makes one from the laid out pages.
typedef WoPageTextOf = String? Function(WoTextPoint heading);

/// What a table of contents lists: the instruction of its field.
///
/// ```dart
/// WoTocOptions.parse(r'TOC \o "1-3" \h \z \u').lastLevel; // 3
/// ```
///
/// | Switch | Meaning |
/// | --- | --- |
/// | `\o "1-3"` | paragraphs of heading styles, and of other styles with an outline level, of these levels |
/// | `\u` | also paragraphs that have an outline level themselves |
/// | `\t "Style,1"` | also paragraphs of these styles, with the level to list them at (`,` or `;` between them) |
/// | `\h` | the entries are links to the headings |
/// | `\n 2-3` | no page numbers for these levels (without levels: for all) |
/// | `\p "-"` | the text between entry and page number, instead of a tab |
/// | `\x` | line breaks in headings are kept |
/// | `\z`, `\w` | no meaning on pages (web view, tabs in headings) |
class WoTocOptions {
  /// Reads [instruction]; it begins with `TOC`.
  factory WoTocOptions.parse(String instruction) {
    int first = 1;
    int last = 9;
    bool headings = false;
    bool outline = false;
    bool links = false;
    bool lineBreaks = false;
    String? separator;
    (int, int)? unnumbered;
    bool supported = true;
    final Map<String, int> styles = <String, int>{};
    (int, int)? range(String? text) {
      final Match? m = text == null ? null : RegExp(r'^\s*([1-9])\s*-\s*([1-9])\s*$').firstMatch(text);
      return m == null ? null : (int.parse(m.group(1)!), int.parse(m.group(2)!));
    }

    for (final Match m in RegExp(r'\\(\S)\s*(?:"([^"]*)"|([^\s\\"][^\s\\]*))?').allMatches(instruction)) {
      final String? argument = m.group(2) ?? m.group(3);
      switch (m.group(1)!.toLowerCase()) {
        case 'o':
          headings = true;
          (first, last) = range(argument) ?? (1, 9);
        case 'u':
          outline = true;
        case 't':
          final List<String> parts =
              (argument ?? '').split(RegExp('[,;]')).map((String s) => s.trim()).toList();
          for (int i = 0; i + 1 < parts.length; i += 2) {
            final int? level = int.tryParse(parts[i + 1]);
            if (level != null && level >= 1 && level <= 9) styles[parts[i].toLowerCase()] = level;
          }
        case 'h':
          links = true;
        case 'n':
          unnumbered = range(argument) ?? (1, 9);
        case 'p':
          separator = argument;
        case 'x':
          lineBreaks = true;
        case 'z' || 'w' || '*':
          break;
        default:
          supported = false;
      }
    }
    return WoTocOptions._(first, last, headings || (!outline && styles.isEmpty), outline, styles, links, lineBreaks,
        separator, unnumbered, supported);
  }

  WoTocOptions._(this.firstLevel, this.lastLevel, this.headings, this.outlineLevels, this.styles, this.links,
      this.lineBreaks, this.separator, this._unnumbered, this.isSupported);

  /// The instruction of a new table of contents with the headings of the
  /// levels 1 to [levels], as Word writes it.
  static String instruction({int levels = 3, bool links = true, bool pageNumbers = true}) =>
      'TOC \\o "1-$levels" ${pageNumbers ? '' : r'\n '}${links ? r'\h ' : ''}\\z \\u';

  /// The first level listed.
  final int firstLevel;

  /// The last level listed.
  final int lastLevel;

  /// Whether paragraphs are listed by the outline level of their style.
  final bool headings;

  /// Whether paragraphs are listed by an outline level of their own.
  final bool outlineLevels;

  /// Styles listed in addition (names in lower case), with their levels.
  final Map<String, int> styles;

  /// Whether the entries are links.
  final bool links;

  /// Whether line breaks in headings are kept.
  final bool lineBreaks;

  /// The text between an entry and its page number, null for a tab.
  final String? separator;

  final (int, int)? _unnumbered;

  /// Whether the headings can be collected: false for a table of figures
  /// (`\c`), of a part of the document (`\b`), of TC fields (`\f`) and with
  /// numbers of chapters (`\s`). Only the page numbers of such a table can
  /// be updated.
  final bool isSupported;

  /// Whether entries of [level] have a page number.
  bool hasPageNumber(int level) {
    final (int, int)? none = _unnumbered;
    return none == null || level < none.$1 || level > none.$2;
  }
}

/// A page number in a table of contents: the place of its heading (null if
/// the bookmark is gone) and the number shown.
typedef WoTocPageNumber = ({WoTextPoint? heading, String text});

/// A table of contents: a `TOC` field over one or several paragraphs, in Word
/// usually in a content control with a title. See
/// [WoTocs.tablesOfContents].
class WoTableOfContents {
  WoTableOfContents._(this.document, this.instruction, this._first, this._last, this._begin, this._end, this._codes);

  /// The document.
  final WoDocument document;

  /// The instruction of the field, `TOC \o "1-3" \h \z \u`.
  final String instruction;

  /// The instruction, read.
  late final WoTocOptions options = WoTocOptions.parse(instruction);

  // the paragraphs (siblings) the field begins and ends in, the runs of its
  // two ends, and those from the first to the separator
  final XmlElement _first;
  final XmlElement _last;
  final XmlElement _begin;
  final XmlElement _end;
  final List<XmlElement> _codes;

  // The siblings from the first to the last paragraph.
  List<XmlNode> get _nodes {
    final List<XmlNode> children = _first.parent!.children;
    return children.sublist(children.indexOf(_first), children.indexOf(_last) + 1);
  }

  // The content control around it, if it is that of a table of contents.
  XmlElement? get _control {
    for (final XmlNode node in _first.ancestors) {
      if (_isW(node, 'sdt') &&
          WoContentControl._(document, node as XmlElement).gallery?.toLowerCase() == 'table of contents') {
        return node;
      }
    }
    return null;
  }

  /// The paragraphs of the field: the entries, and as a rule an empty one
  /// at the end.
  List<WoParagraph> get paragraphs => <WoParagraph>[
        for (final XmlNode node in _nodes)
          if (_isW(node, 'p')) WoParagraph._(document, node as XmlElement),
      ];

  /// Whether [paragraph] is in the table of contents or its content control
  /// (the title).
  bool contains(WoParagraph paragraph) {
    final XmlElement? control = _control;
    if (control != null) return paragraph._element.ancestors.any((XmlNode n) => identical(n, control));
    return _nodes.any((XmlNode n) =>
        identical(n, paragraph._element) || paragraph._element.ancestors.any((XmlNode a) => identical(a, n)));
  }

  /// The page numbers shown, in order, with the headings they belong to.
  List<WoTocPageNumber> get pageNumbers {
    final Map<String, WoTextPoint> targets = document._bookmarkPlaces();
    return <WoTocPageNumber>[
      for (final WoParagraph p in paragraphs)
        for (final WoField f in p.fields)
          if (f.name == 'PAGEREF') (heading: targets[_pageRefTarget(f.instruction)], text: p.text.substring(f.start, f.end)),
    ];
  }
}

// The bookmark of a PAGEREF field.
String? _pageRefTarget(String instruction) =>
    RegExp(r'^\s*PAGEREF\s+"?([^\s"\\]+)', caseSensitive: false).firstMatch(instruction)?.group(1);

/// The tables of contents of a document.
extension WoTocs on WoDocument {
  /// The tables of contents in the body, in order.
  List<WoTableOfContents> get tablesOfContents {
    final List<WoTableOfContents> result = <WoTableOfContents>[];
    _findTocs(_body, result);
    return result;
  }

  /// The table of contents that [paragraph] is in, null if in none.
  WoTableOfContents? tableOfContentsAt(WoParagraph paragraph) =>
      tablesOfContents.where((WoTableOfContents t) => t.contains(paragraph)).firstOrNull;

  /// Where the link at [point] goes: the place of its bookmark in the
  /// document. In an entry of a table of contents without links it is the
  /// heading. Null if there is no link into the document.
  WoTextPoint? linkTargetAt(WoTextPoint point) {
    String? name;
    int offset = 0;
    for (final WoInline inline in point.paragraph.inlines) {
      final int end = offset + _lengthOf(inline._element);
      if (inline is WoHyperlink && offset <= point.offset && point.offset <= end) name = inline.anchor;
      offset = end;
    }
    name ??= point.paragraph.fields
        .where((WoField f) => f.name == 'PAGEREF')
        .map((WoField f) => _pageRefTarget(f.instruction))
        .firstOrNull;
    return name == null ? null : _bookmarkPlaces()[name];
  }

  // Fields run over the paragraphs of one container.
  void _findTocs(XmlElement container, List<WoTableOfContents> result) {
    final List<_TocField> open = <_TocField>[];
    for (final XmlElement child in container.childElements) {
      if (!_isW(child, 'p')) {
        // rows, cells, content controls
        if (_isW(child, 'tbl') || _isW(child, 'tr') || _isW(child, 'tc') || _isW(child, 'sdt') || _isW(child, 'sdtContent')) {
          _findTocs(child, result);
        }
        continue;
      }
      for (final XmlElement run in WoParagraph._runElements(child)) {
        final _TocField? inCode = open.lastOrNull;
        if (inCode != null && !inCode.separated) inCode.codes.add(run);
        for (final XmlElement e in run.childElements) {
          if (_isW(e, 'instrText')) {
            if (open.isNotEmpty && !open.last.separated) open.last.instruction.write(e.innerText);
          } else if (_isW(e, 'fldChar')) {
            switch (_attrW(e, 'fldCharType')) {
              case 'begin':
                open.add(_TocField(child, run));
              case 'separate':
                if (open.isNotEmpty) open.last.separated = true;
              case 'end':
                if (open.isEmpty) break;
                final _TocField f = open.removeLast();
                final String instruction = f.instruction.toString().trim();
                if (RegExp(r'^TOC(\s|\\|$)', caseSensitive: false).hasMatch(instruction)) {
                  result.add(WoTableOfContents._(this, instruction, f.paragraph, child, f.begin, run, f.codes));
                }
            }
          }
        }
      }
    }
  }

  // The places of all bookmarks in the body.
  Map<String, WoTextPoint> _bookmarkPlaces() {
    final Map<String, WoTextPoint> result = <String, WoTextPoint>{};
    for (final WoParagraph paragraph in paragraphs) {
      int offset = 0;
      void visit(XmlElement parent) {
        for (final XmlElement e in parent.childElements) {
          if (_isW(e, 'bookmarkStart')) {
            final String? name = _attrW(e, 'name');
            if (name != null) result.putIfAbsent(name, () => (paragraph: paragraph, offset: offset));
          } else if (_isW(e, 'r') || _isProperties(e)) {
            offset += _lengthOf(e);
          } else {
            visit(e);
          }
        }
      }

      visit(paragraph._element);
    }
    return result;
  }

  // The level at which the style [id] is listed by its outline level (1 to
  // 9), null for none.
  int? _outlineLevelOf(String? id) {
    for (final XmlElement pPr in formats._chain('paragraph', id, 'pPr')) {
      final int? level = _int(_childValW(pPr, 'outlineLvl'));
      if (level != null) return level >= 0 && level < 9 ? level + 1 : null;
    }
    final XmlElement? style = formats._styles['paragraph:$id'];
    final Match? m = RegExp(r'^heading ([1-9])$', caseSensitive: false).firstMatch(_childValW(style, 'name') ?? '');
    return m == null ? null : int.parse(m.group(1)!);
  }

  // The headings that a table with [options] lists.
  List<_TocHeading> _tocHeadings(WoTocOptions options) {
    final Set<XmlElement> tocs = Set<XmlElement>.identity();
    for (final WoTableOfContents toc in tablesOfContents) {
      final XmlElement? control = toc._control;
      for (final XmlNode node in control == null ? toc._nodes : <XmlNode>[control]) {
        if (node is! XmlElement) continue;
        tocs.add(node);
        tocs.addAll(node.descendantElements.where((XmlElement e) => _isW(e, 'p')));
      }
    }
    final Map<String?, int?> levels = <String?, int?>{};
    final List<_TocHeading> result = <_TocHeading>[];
    for (final WoParagraph paragraph in paragraphs) {
      if (tocs.contains(paragraph._element)) continue;
      final String? id = formats._paragraphStyleOf(paragraph);
      int? level;
      if (options.styles.isNotEmpty) {
        level = options.styles[formats.paragraphStyleName(paragraph)?.toLowerCase()] ?? options.styles[id?.toLowerCase()];
      }
      if (level == null && (options.headings || options.outlineLevels)) {
        level = levels.putIfAbsent(id, () => _outlineLevelOf(id));
        if (level == null && options.outlineLevels) {
          final int? own = _int(_childValW(_childW(paragraph._element, 'pPr'), 'outlineLvl'));
          if (own != null && own >= 0 && own < 9) level = own + 1;
        }
        if (level != null && (level < options.firstLevel || level > options.lastLevel)) level = null;
      }
      if (level == null) continue;
      final _TocHeading heading = _TocHeading(paragraph, level, options);
      if (heading.pieces.isNotEmpty) result.add(heading);
    }
    return result;
  }
}

class _TocField {
  _TocField(this.paragraph, this.begin) {
    codes.add(begin);
  }

  final XmlElement paragraph;
  final XmlElement begin;
  final List<XmlElement> codes = <XmlElement>[];
  final StringBuffer instruction = StringBuffer();
  bool separated = false;
}

// A piece of the text of an entry: characters (tab, line break, U+2011
// among them) or a symbol, with its formatting.
typedef _TocPiece = ({String text, XmlElement? symbol, WoRunFormat format, XmlElement? direct});

// A heading as a table of contents shows it.
class _TocHeading {
  _TocHeading(this.paragraph, this.level, WoTocOptions options)
      : label = paragraph.document.listLabel(paragraph),
        base = paragraph.document.formats._runFormat(paragraph, null) {
    final WoFormats formats = paragraph.document.formats;
    int offset = 0;
    for (final XmlElement run in WoParagraph._runElements(paragraph._element)) {
      final XmlElement? direct = _childW(run, 'rPr');
      final WoRunFormat format = formats._runFormat(paragraph, direct);
      for (final XmlElement e in run.childElements) {
        final String all = WoRun._textOfElement(e);
        final int at = offset;
        offset += _lengthOf(e);
        if (format.hidden || all.isEmpty) continue;
        final bool symbol = _isW(e, 'sym');
        String text = switch (all) {
          '\f' || '\x0E' || '\u00AD' => '',
          '\n' => options.lineBreaks ? '\n' : ' ',
          woObjectCharacter => symbol ? ' ' : '',
          _ => all,
        };
        if (text.isEmpty) continue;
        int skipped = 0;
        if (pieces.isEmpty && !symbol) {
          skipped = text.length - text.trimLeft().length;
          text = text.substring(skipped);
          if (text.isEmpty) continue;
        }
        if (pieces.isEmpty) start = at + skipped;
        if (symbol || text.trim().isNotEmpty) end = at + all.length;
        pieces.add((text: symbol ? '' : text, symbol: symbol ? e : null, format: format, direct: direct));
      }
    }
    while (pieces.isNotEmpty && pieces.last.symbol == null) {
      final _TocPiece last = pieces.removeLast();
      final String text = last.text.trimRight();
      if (text.isEmpty) continue;
      pieces.add((text: text, symbol: null, format: last.format, direct: last.direct));
      break;
    }
  }

  final WoParagraph paragraph;
  final int level;
  final WoListLabel? label;
  // the formatting that the heading has from its style
  final WoRunFormat base;
  final List<_TocPiece> pieces = <_TocPiece>[];
  // where the text listed begins and ends in the paragraph
  int start = 0;
  int end = 0;
  late String bookmark;

  // The text before the first tab of the entry, null without a tab.
  String? get beforeTab {
    if (label != null && label!.text.isNotEmpty && label!.level.suffix == 'tab') return label!.text;
    final String text = pieces.map((_TocPiece p) => p.text).join();
    final int tab = text.indexOf('\t');
    return tab < 0 ? null : text.substring(0, tab);
  }

  // The tab stop after a number, as Word sets it: at a multiple of 240
  // twips, with the number measured as in Calibri 12 pt.
  int get tabStop {
    double ems = 0.03;
    for (final int c in beforeTab!.runes) {
      final String char = String.fromCharCode(c);
      ems += switch (char) {
        'i' || 'j' || 'l' || 'I' || ' ' || '.' || ',' || ':' => 0.24,
        '(' || ')' || '-' || 't' || 'f' || 'r' => 0.335,
        'W' || 'M' || 'm' || 'w' => 0.9,
        _ => char != char.toLowerCase() ? 0.6 : 0.507,
      };
    }
    return 240 * (level + ems.ceil());
  }
}
