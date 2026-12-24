// Fragments as HTML, for other programs (the clipboard).

part of '../../wo_docx.dart';

/// Writing HTML.
extension WoFragmentHtml on WoFragment {
  /// The fragment as HTML for other programs, with the formatting it has in
  /// its document (styles resolved): headings, lists and tables as such,
  /// everything else as CSS. A few properties of Word (`mso-…`) keep tabs,
  /// spaces and highlights there.
  ///
  /// A part of one paragraph gives only its text without a `<p>`, so that
  /// it goes into the line where it is pasted.
  String toHtml() {
    final StringBuffer out = StringBuffer();
    _HtmlWriter(_source ?? WoDocument.blank(), this, out).write();
    final String body = out.toString();
    // Word makes headings bold unless a style sheet says that they are not
    final String style = body.contains('<h') ? '<style>h1,h2,h3,h4,h5,h6{font-weight:normal}</style>' : '';
    return '<meta charset="utf-8">$style$body';
  }
}

class _HtmlWriter {
  _HtmlWriter(this.document, this.fragment, this.out);

  final WoDocument document;
  final WoFragment fragment;
  final StringBuffer out;

  // The open lists, outermost first: `ul` or `ol`, each with an open item.
  final List<String> _lists = <String>[];

  // The pictures for the object characters of the paragraph being written.
  final List<String> _pictures = <String>[];

  void write() {
    final List<XmlElement> blocks = fragment._blocks;
    if (blocks.length == 1) {
      _runs(WoParagraph._(document, blocks.first));
      return;
    }
    // an empty paragraph at the end stands for the paragraph mark before it
    final bool mark = WoFragment._textOf(blocks.last).isEmpty;
    _blocks(mark ? blocks.take(blocks.length - 1) : blocks);
  }

  void _blocks(Iterable<XmlElement> blocks) {
    for (final XmlElement block in blocks) {
      if (_isW(block, 'p')) {
        _paragraph(WoParagraph._(document, block));
      } else if (_isW(block, 'tbl')) {
        _closeLists(0);
        _table(WoTable._(document, block));
      }
    }
    _closeLists(0);
  }

  // ---- Paragraphs ----

  void _paragraph(WoParagraph paragraph) {
    final WoParagraphFormat format = document.formats.paragraphFormat(paragraph);
    final WoListItem? item = document.formats.listOf(paragraph);
    final int heading = _headingLevel(paragraph);
    final List<String> css = <String>[
      'margin:${_pt(format.spaceBefore)} ${item != null ? '0' : _pt(format.indentRight)} ${_pt(format.spaceAfter)} '
          '${item != null ? '0' : _pt(format.indentLeft)}',
      if (item == null && format.indentFirstLine != 0) 'text-indent:${_pt(format.indentFirstLine)}',
      if (format.alignment != 'left')
        'text-align:${switch (format.alignment) { 'center' => 'center', 'right' => 'right', _ => 'justify' }}',
      if (format.lineRule == 'auto')
        'line-height:${(format.lineSpacing / 2.4).round()}%'
      else
        'line-height:${_pt(format.lineSpacing)}',
      if (format.shading != null) 'background:#${format.shading}',
      if (format.pageBreakBefore) 'page-break-before:always',
    ];
    if (item == null) {
      _closeLists(0);
    } else {
      _openItem(item, fragment._numbers[paragraph._element]);
      if (heading == 0) {
        out.write(' style="${css.join(';')}">');
        _runs(paragraph);
        return; // the item stays open for a list in it
      }
      out.write('>');
    }
    final String tag = heading > 0 ? 'h$heading' : 'p';
    out.write('<$tag style="${css.join(';')}">');
    _runs(paragraph, heading: heading > 0);
    out.write('</$tag>');
  }

  // 1 to 6 for a paragraph with a heading style, else 0.
  int _headingLevel(WoParagraph paragraph) {
    final String name = (document.formats.paragraphStyleName(paragraph) ?? '').toLowerCase();
    return name.length == 9 && name.startsWith('heading ') ? int.tryParse(name[8])?.clamp(0, 6) ?? 0 : 0;
  }

  // Opens and closes lists for [item] and writes `<li` (without `>`).
  void _openItem(WoListItem item, int? number) {
    final WoListLevel level = document._numbering.level(item.numId, item.level)!;
    final String tag = level.isBullet ? 'ul' : 'ol';
    _closeLists(item.level + 1);
    if (_lists.length == item.level + 1 && _lists.last != tag) _closeLists(item.level);
    if (_lists.length == item.level + 1) {
      out.write('</li>');
    } else {
      while (_lists.length <= item.level) {
        final bool own = _lists.length == item.level;
        final String type = switch (level.format) {
          'lowerLetter' => ' type="a"',
          'upperLetter' => ' type="A"',
          'lowerRoman' => ' type="i"',
          'upperRoman' => ' type="I"',
          _ => '',
        };
        out.write('<$tag${tag == 'ol' ? type : ''}${own && tag == 'ol' && number != null && number > 1 ? ' start="$number"' : ''}'
            ' style="margin-top:0;margin-bottom:0">');
        _lists.add(tag);
        // a deeper list without an item above it
        if (!own) out.write('<li style="list-style-type:none">');
      }
    }
    out.write('<li');
  }

  void _closeLists(int count) {
    while (_lists.length > count) {
      out.write('</li></${_lists.removeLast()}>');
    }
  }

  // ---- Text ----

  void _runs(WoParagraph paragraph, {bool heading = false}) {
    final List<(WoRunFormat, StringBuffer, String?)> pieces = <(WoRunFormat, StringBuffer, String?)>[];
    for (final WoRun run in paragraph.runs) {
      final XmlNode? parent = run._element.parent;
      final String? url = parent != null && _isW(parent, 'hyperlink') ? _attrW(parent as XmlElement, 'url') : null;
      final WoRunFormat format = document.formats.runFormat(paragraph, run);
      if (format.hidden) continue;
      final String content = _textOf(run);
      if (content.isEmpty) continue;
      if (pieces.isEmpty || pieces.last.$1 != format || pieces.last.$3 != url) pieces.add((format, StringBuffer(), url));
      pieces.last.$2.write(content);
    }
    // an empty paragraph has no height in HTML
    if (pieces.isEmpty) pieces.add((document.formats.paragraphMarkFormat(paragraph), StringBuffer('\u00A0'), null));
    for (int i = 0; i < pieces.length; i++) {
      final String? url = pieces[i].$3;
      if (url != null && (i == 0 || pieces[i - 1].$3 != url)) out.write('<a href="${_escape(url)}">');
      _span(pieces[i].$1, pieces[i].$2.toString(), first: i == 0, last: i == pieces.length - 1, heading: heading);
      if (url != null && (i + 1 == pieces.length || pieces[i + 1].$3 != url)) out.write('</a>');
    }
  }

  // The text of [run], symbols of the symbol fonts as Unicode.
  String _textOf(WoRun run) {
    final String text = run.text;
    if (!text.contains(woObjectCharacter)) return text;
    final StringBuffer out = StringBuffer();
    for (final XmlElement e in run._element.childElements) {
      if (!_isW(e, 'sym')) {
        final String part = WoRun._textOfElement(e);
        if (part != woObjectCharacter) {
          out.write(part);
        } else if (_isW(e, 'drawing')) {
          final String? picture = _picture(e);
          if (picture == null) continue;
          _pictures.add(picture);
          out.write(woObjectCharacter);
        }
        continue;
      }
      final int? code = int.tryParse(_attrW(e, 'char') ?? '', radix: 16);
      if (code == null) continue;
      final String font = (_attrW(e, 'font') ?? '').toLowerCase();
      final int c = code >= 0xF000 && code <= 0xF0FF ? code - 0xF000 : code;
      out.writeCharCode((font.contains('wingdings') ? _wingdings : _symbol)[c] ?? (code == c ? c : 0x25A1));
    }
    return out.toString();
  }

  // A picture of the fragment (see [_setPicture]) as `<img>`, which holds the
  // image. Cropped pictures are shown whole; browsers turn photos upright
  // themselves.
  String? _picture(XmlElement e) {
    final WoImageData? image = fragment._images[_attrW(e, 'image')];
    if (image == null) return null;
    final List<double> crop = (_attrW(e, 'crop') ?? '0,0,0,0').split(',').map((String c) => int.parse(c) / 100000).toList();
    double width = int.parse(_attrW(e, 'cx')!) / 9525 / max(0.01, 1 - crop[0] - crop[2]);
    double height = int.parse(_attrW(e, 'cy')!) / 9525 / max(0.01, 1 - crop[1] - crop[3]);
    if (image.orientation >= 5) (width, height) = (height, width);
    final String description = _attrW(e, 'descr') ?? '';
    return '<img width="${width.round()}" height="${height.round()}" alt="${_escape(description)}" '
        'src="data:${image.format.contentType};base64,${base64.encode(image.bytes)}">';
  }

  void _span(WoRunFormat f, String text, {required bool first, required bool last, required bool heading}) {
    final String font = f.font.replaceAll(RegExp('["\';<>&]'), '');
    final String kind = switch (f.fontKind) { 'roman' => ',serif', 'swiss' => ',sans-serif', 'modern' => ',monospace', _ => '' };
    final String? background = f.highlight != null ? _highlightColours[f.highlight] : null;
    final List<String> css = <String>[
      "font-family:'$font'$kind",
      'font-size:${_number(f.fontSize / 2)}pt',
      if (f.color != null) 'color:#${f.color}',
      if (background != null)
        'background:#$background;mso-highlight:${f.highlight!.toLowerCase()}'
      else if (f.shading != null)
        'background:#${f.shading}',
      if (f.caps) 'text-transform:uppercase',
      if (f.smallCaps) 'font-variant:small-caps',
      if (heading && !f.bold) 'font-weight:normal',
    ];
    final List<String> tags = <String>[
      if (f.bold) 'b',
      if (f.italic) 'i',
      if (f.underline != null) 'u',
      if (f.strike || f.doubleStrike) 's',
      if (f.verticalAlign == 'superscript') 'sup',
      if (f.verticalAlign == 'subscript') 'sub',
    ];
    out.write('<span style="${_escape(css.join(';'))}">');
    for (final String tag in tags) {
      out.write('<$tag>');
    }
    _text(text, first: first, last: last);
    for (final String tag in tags.reversed) {
      out.write('</$tag>');
    }
    out.write('</span>');
  }

  // Tabs, breaks, and spaces that HTML would drop: several, and one at the
  // start ([first]) or the end ([last]) of the paragraph.
  void _text(String text, {required bool first, required bool last}) {
    for (final Match m in RegExp('\t+| {2,}|^ | \$|[\n\f\x0E\uFFFC]|[^\t\n\f\x0E\uFFFC ]+(?: [^\t\n\f\x0E\uFFFC ]+)*| ').allMatches(text)) {
      final String part = m.group(0)!;
      switch (part[0]) {
        case '\t':
          out.write('<span style="mso-tab-count:${part.length}">${'&nbsp;&nbsp;&nbsp; ' * part.length}</span>');
        case '\n':
          out.write('<br>');
        case '\f':
          out.write('<br clear="all" style="mso-special-character:line-break;page-break-before:always">');
        case woObjectCharacter:
          out.write(_pictures.removeAt(0));
        case '\x0E':
          break;
        case ' ' when part.length > 1 || first && m.start == 0 || last && m.end == text.length:
          final bool end = last && m.end == text.length;
          out.write('<span style="mso-spacerun:yes">${'&nbsp;' * (part.length - 1)}${end || part.length == 1 ? '&nbsp;' : ' '}</span>');
        default:
          out.write(_escape(part));
      }
    }
  }

  // ---- Tables ----

  void _table(WoTable table) {
    final _TableGrid grid = _TableGrid(table._element);
    final WoTableFormat format = document.formats.tableFormat(table);
    out.write('<table cellspacing="0" cellpadding="0"${format.alignment == 'left' ? '' : ' align="${format.alignment}"'} '
        'style="border-collapse:collapse;width:${_pt(grid.total)}">');
    for (int r = 0; r < grid.rows.length; r++) {
      out.write('<tr>');
      for (final _GridCell cell in grid.rows[r].cells) {
        if (grid.continues(r, cell)) continue;
        final int rows = grid.block(r, cell).$2 - r + 1;
        final WoTableCell tc = WoTableCell._(document, cell.element);
        final WoCellFormat f = document.formats.cellFormat(tc);
        final List<String> css = <String>[
          'width:${_pt(grid.widthOf(cell.start, cell.end))}',
          for (final (String edge, WoBorder? border) in <(String, WoBorder?)>[
            ('top', f.borders.top), ('left', f.borders.left), ('bottom', f.borders.bottom), ('right', f.borders.right), //
          ])
            'border-$edge:${_border(border)}',
          'padding:${_pt(f.marginTop)} ${_pt(f.marginRight)} ${_pt(f.marginBottom)} ${_pt(f.marginLeft)}',
          if (f.shading != null) 'background:#${f.shading}',
          'vertical-align:${f.verticalAlignment == 'center' ? 'middle' : f.verticalAlignment}',
        ];
        out.write('<td${cell.span > 1 ? ' colspan="${cell.span}"' : ''}${rows > 1 ? ' rowspan="$rows"' : ''} '
            'style="${css.join(';')}">');
        _blocks(cell.element.childElements.toList());
        out.write('</td>');
      }
      out.write('</tr>');
    }
    out.write('</table>');
  }

  static String _border(WoBorder? border) {
    if (!woBorderVisible(border)) return 'none';
    final String style = switch (border!.style) {
      'double' => 'double',
      'dotted' => 'dotted',
      'dashed' || 'dashSmallGap' || 'dotDash' || 'dotDotDash' => 'dashed',
      _ => 'solid',
    };
    return '$style #${border.color ?? '000000'} ${_number(border.size / 8)}pt';
  }

  // ---- Values ----

  // [twips] in points.
  static String _pt(int twips) => twips == 0 ? '0' : '${_number(twips / 20)}pt';

  static String _number(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

  static String _escape(String text) =>
      text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll('\u00A0', '&nbsp;');
}

// The highlight colours of Word.
const Map<String, String> _highlightColours = <String, String>{
  'yellow': 'FFFF00', 'green': '00FF00', 'cyan': '00FFFF', 'magenta': 'FF00FF', 'blue': '0000FF', 'red': 'FF0000', //
  'darkBlue': '000080', 'darkCyan': '008080', 'darkGreen': '008000', 'darkMagenta': '800080', 'darkRed': '800000',
  'darkYellow': '808000', 'darkGray': '808080', 'lightGray': 'C0C0C0', 'black': '000000', 'white': 'FFFFFF',
};
