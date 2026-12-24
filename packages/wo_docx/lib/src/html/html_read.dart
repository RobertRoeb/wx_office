// Fragments from the HTML of other programs (the clipboard): browsers,
// Word, LibreOffice, Google Docs, the text system of macOS.

part of '../../wo_docx.dart';

/// Reads [html], a page or a part of one as other programs put it on the
/// clipboard, as a fragment. Returns null if it holds no text.
///
/// | HTML | Fragment |
/// | --- | --- |
/// | `h1` … `h6`, titles and quotes of Word | paragraph styles, with the formatting of the style |
/// | `p`, `div`, `blockquote`, `pre`, … | paragraphs with alignment, indents, spacing, line spacing, background |
/// | `ul`, `ol`, the lists of Word | lists, up to nine levels |
/// | `table` | tables with merged cells, widths, borders, backgrounds |
/// | `b`, `i`, `u`, `s`, `sub`, `sup`, `font`, CSS | character formatting |
///
/// Formatting comes from tags, `style` attributes and simple rules of style
/// sheets. Links to safe addresses
/// ([woIsSafeUrl]) are kept, others give their text; scripts, form fields and
/// everything hidden are left out. (In
/// browsers, the parser is loaded at the first call; the future completes
/// with an error if that fails.)
///
/// Pictures are taken if the HTML holds them (`data:` URLs). For others,
/// [loadImage] is asked with their URL; without it, or where it gives null,
/// they are left out. Nothing the HTML refers to is loaded here.
///
/// A text that is one plain paragraph is inserted into the line. If the last
/// paragraph is a list item, a heading or has other formatting of its own,
/// its paragraph mark is part of the fragment (unless the HTML says that
/// only a part of the paragraph was copied).
Future<WoFragment?> woFragmentFromHtml(String html, {Future<Uint8List?> Function(String url)? loadImage}) async {
  final html_dom.Document page = await parseHtml(html);
  final _HtmlReader reader = _HtmlReader();
  for (final html_dom.Element img in page.getElementsByTagName('img')) {
    final String? url = img.attributes['src'];
    if (url == null || reader._images.containsKey(url)) continue;
    final Uint8List? bytes = url.startsWith('data:') ? _dataOf(url) : await loadImage?.call(url);
    final WoImageData? image = bytes == null ? null : WoImageData.read(bytes);
    if (image != null) reader._images[url] = (key: 'image${reader._images.length + 1}', image: image);
  }
  final String? xml = reader.read(page);
  return xml == null
      ? null
      : (WoFragment._read(xml, <String, WoImageData>{
          for (final ({String key, WoImageData image}) i in reader._images.values) i.key: i.image,
        })
          .._fit = true);
}

// The bytes of a `data:` URL.
Uint8List? _dataOf(String url) {
  try {
    return UriData.parse(url.replaceAll(RegExp(r'\s'), '')).contentAsBytes();
  } on FormatException {
    return null;
  }
}

// The character formatting at a place in the HTML; what is null or false is
// not said there.
class _HtmlStyle {
  bool bold = false;
  bool italic = false;
  bool underline = false;
  bool strike = false;
  bool caps = false;
  bool smallCaps = false;
  bool pre = false;
  bool spaces = false; // non-breaking spaces mean several spaces
  String? verticalAlign;
  String? font;
  int? size; // half points
  String? color;
  String? highlight;
  String? background;
  String? align;
  int? line; // 240ths of a line
  String? link;

  _HtmlStyle copy() => _HtmlStyle()
    ..bold = bold
    ..italic = italic
    ..underline = underline
    ..strike = strike
    ..caps = caps
    ..smallCaps = smallCaps
    ..pre = pre
    ..spaces = spaces
    ..verticalAlign = verticalAlign
    ..font = font
    ..size = size
    ..color = color
    ..highlight = highlight
    ..background = background
    ..align = align
    ..line = line
    ..link = link;
}

// A list item: its first paragraph gets the number, the others are indented.
class _HtmlItem {
  _HtmlItem(this.numId, this.level);

  final int numId;
  final int level;
  bool used = false;
}

// What the paragraphs in a block element have in common.
class _HtmlBlock {
  String? styleName;
  _HtmlStyle? base; // of a heading: its formatting is that of the style
  _HtmlItem? item;
  int left = 0;
  int right = 0;
  int first = 0;
  int? before;
  int? after;
  String? background;
  bool breakBefore = false;

  _HtmlBlock inner() => _HtmlBlock()
    ..styleName = styleName
    ..base = base
    ..item = item
    ..left = left
    ..right = right
    ..first = first
    ..background = background;
}

// The paragraph being read.
class _HtmlParagraph {
  _HtmlParagraph(this.block, this.align, this.line);

  final _HtmlBlock block;
  final String? align;
  final int? line;
  final List<(String, StringBuffer, String?)> runs = <(String, StringBuffer, String?)>[]; // rPr, text, link
  final List<String> pictures = <String>[]; // for each [woObjectCharacter]
  int breaks = 0; // `<br>`, dropped at the end of the paragraph
  bool afterSpace = true; // a space here is dropped

  void add(String rPr, String text, String? link) {
    if (runs.isEmpty || runs.last.$1 != rPr || runs.last.$3 != link) runs.add((rPr, StringBuffer(), link));
    runs.last.$2.write(text);
  }

  // Removes a space at the end, which HTML does not show.
  void trim() {
    if (runs.isEmpty || !afterSpace) return;
    final String text = runs.last.$2.toString();
    if (!text.endsWith(' ')) return;
    runs.last.$2
      ..clear()
      ..write(text.substring(0, text.length - 1));
  }
}

// The paragraphs and tables of the page or of a cell, as XML.
class _HtmlFlow {
  final List<String> blocks = <String>[];
  _HtmlBlock block = _HtmlBlock();
  _HtmlParagraph? open;
  bool hasText = false;
  int longest = 0; // characters of the longest paragraph
  bool endsPlain = true; // the last block is a paragraph without properties
  bool startsPartly = false; // what comes next continues a paragraph
  bool endsPartly = false; // only a part of the last paragraph was copied
  _HtmlParagraph? partly; // that one, once known
}

class _HtmlCell {
  _HtmlCell(this.start, this.span, this.merge, this.tcPr, this.content);

  final int start;
  int span;
  final String? merge;
  final String tcPr;
  final String content;
}

class _HtmlReader {
  // the images there are, by URL
  final Map<String, ({String key, WoImageData image})> _images = <String, ({String key, WoImageData image})>{};
  final _StyleSheet _sheet = _StyleSheet();
  final StringBuffer _head = StringBuffer();
  final Set<String> _styles = <String>{};
  final Map<String, int> _wordLists = <String, int>{};
  int _listCount = 0;
  double _px = 0.75; // points
  bool _isWord = false;
  // the numbered lists that ended last, by depth, with their next number
  final Map<int, ({int numId, int next})> _ended = <int, ({int numId, int next})>{};

  // Deeper elements are left out.
  static const int _maxDepth = 300;

  static const Set<String> _skipped = <String>{
    'head', 'script', 'style', 'template', 'noscript', 'title', 'meta', 'link', 'xml', 'svg', 'math', 'canvas', //
    'picture', 'video', 'audio', 'object', 'iframe', 'embed', 'select', 'textarea', 'input', 'button', 'datalist', 'rp', 'rt',
    'colgroup', 'col',
  };
  static const Set<String> _blockTags = <String>{
    'address', 'article', 'aside', 'blockquote', 'body', 'center', 'dd', 'details', 'dialog', 'div', 'dl', 'dt', //
    'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hr', 'legend',
    'li', 'main', 'nav', 'ol', 'p', 'pre', 'section', 'summary', 'ul', 'caption',
  };

  // The fragment as XML, null if there is no text.
  String? read(html_dom.Document page) {
    for (final html_dom.Element meta in page.getElementsByTagName('meta')) {
      // the text system of macOS writes points as px
      final String content = meta.attributes['content'] ?? '';
      if (content.startsWith('Cocoa HTML Writer')) _px = 1;
      if (content.startsWith('Microsoft Word')) _isWord = true;
    }
    for (final html_dom.Element style in page.getElementsByTagName('style')) {
      _sheet.add(style.text);
    }
    final html_dom.Element? body = page.body;
    if (body == null) return null;
    final _HtmlFlow flow = _HtmlFlow()
      // (a comment before the text is not in the body)
      ..startsPartly = page.nodes.any((html_dom.Node n) => n is html_dom.Comment && n.data == 'StartFragment');
    _nodes(body, _HtmlStyle(), flow, <String>[], 0);
    _close(flow);
    if (!flow.hasText) return null;
    final List<String> blocks = flow.blocks;
    if (blocks.first.startsWith('<w:tbl>')) blocks.insert(0, '<w:p/>');
    if (blocks.last.startsWith('<w:tbl>') || !flow.endsPlain && !flow.endsPartly) blocks.add('<w:p/>');
    for (final String name in _styles) {
      final String type = switch (name) { 'Table Grid' => 'table', 'Hyperlink' => 'character', _ => 'paragraph' };
      _head.write('<wo:style key="$type:$name" name="$name"/>');
    }
    return '<wo:fragment xmlns:wo="$_nsFragment" xmlns:w="$woNsW">$_head${blocks.join()}</wo:fragment>';
  }

  // ---- Elements ----

  void _nodes(html_dom.Node parent, _HtmlStyle style, _HtmlFlow flow, List<String> lists, int depth) {
    if (depth > _maxDepth) return;
    for (final html_dom.Node node in parent.nodes) {
      if (node is html_dom.Text) {
        _text(node.data, style, flow);
      } else if (node is html_dom.Element) {
        _element(node, style, flow, lists, depth);
      } else if (node is html_dom.Comment) {
        if (node.data == 'StartFragment') flow.startsPartly = true;
        if (node.data == 'EndFragment') flow.partly = flow.open;
      }
    }
  }

  void _element(html_dom.Element e, _HtmlStyle outer, _HtmlFlow flow, List<String> lists, int depth) {
    final String tag = e.localName ?? '';
    if (_skipped.contains(tag)) return;
    final Map<String, String> css = _sheet.of(tag, e.classes, e.attributes['style']);
    if (css['display'] == 'none' || css['mso-hide'] == 'all') return;
    final String? wordList = css['mso-list']?.toLowerCase();
    if (wordList == 'ignore') return; // the number of a list of Word, as text
    if (tag == 'br') {
      _break(e, css, outer, flow);
      return;
    }
    if (tag == 'img') {
      _image(e, css, outer, flow);
      return;
    }
    if (tag == 'table') {
      _table(e, css, outer, flow, depth);
      return;
    }
    final _HtmlStyle style = outer.copy();
    final int? tabs = int.tryParse(css['mso-tab-count'] ?? '');
    if (tabs != null) {
      _put('\t' * tabs.clamp(1, 50), style, flow);
      return;
    }
    if (e.classes.contains('Apple-converted-space') || css['mso-spacerun'] == 'yes') style.spaces = true;
    _tagStyle(tag, e, style);
    _cssStyle(tag, css, outer, style);
    if (_blockTags.contains(tag)) _alignAttribute(e, style);
    if (!_blockTags.contains(tag)) {
      _nodes(e, style, flow, lists, depth + 1);
      return;
    }

    _close(flow);
    flow.startsPartly = false;
    final _HtmlBlock around = flow.block;
    final _HtmlBlock block = flow.block = around.inner();
    List<String> inner = lists;
    // the background of a block is not that of its text
    style.background = outer.background;
    final String? background = _cssColour(css['background-color'] ?? _firstColour(css['background']) ?? e.attributes['bgcolor']);
    if (background != null && background.isNotEmpty && tag != 'body' && (background != 'FFFFFF' || block.background != null)) {
      block.background = background;
    }
    final String? name = _styleName(tag, e);
    if (name != null) {
      block
        ..styleName = name
        ..base = style;
      _styles.add(name);
    }
    if (tag == 'ul' || tag == 'ol') {
      inner = <String>[...lists, _openList(tag, css, lists, start: int.tryParse(e.attributes['start'] ?? ''))];
    } else if (tag == 'li') {
      if (css['list-style-type'] != 'none' && css['list-style'] != 'none') {
        final String list = lists.isEmpty ? _openList('ul', css, lists) : lists.last;
        final int numId = int.parse(list.substring(2));
        block.item = numId == 0 ? null : _HtmlItem(numId, max(0, lists.length - 1).clamp(0, 8));
      }
    } else {
      final Match? word = wordList == null ? null : RegExp(r'^(l\d+) level(\d) (lfo\d+)').firstMatch(wordList);
      if (word != null) {
        block.item = _HtmlItem(_wordList(e, word.group(1)! + word.group(3)!), (int.parse(word.group(2)!) - 1).clamp(0, 8));
      }
      _indents(tag, css, style, block);
    }
    block
      ..before = _twips(_edge(css, 'margin', 0), style)
      ..after = _twips(_edge(css, 'margin', 2), style)
      ..breakBefore = around.breakBefore || css['page-break-before'] == 'always' || css['break-before'] == 'page';
    around.breakBefore = false;
    _nodes(e, style, flow, inner, depth + 1);
    _close(flow);
    if (tag == 'ol') {
      final int items = e.children.where((html_dom.Element c) => c.localName == 'li').length;
      _ended[lists.length] = (
        numId: int.parse(inner.last.substring(2)),
        next: (int.tryParse(e.attributes['start'] ?? '') ?? 1) + items,
      );
    }
    flow.block = around;
  }

  // The paragraph style an element stands for.
  static String? _styleName(String tag, html_dom.Element e) {
    if (tag.length == 2 && tag[0] == 'h' && tag != 'hr') return 'heading ${tag[1]}';
    for (final String c in e.classes) {
      if (c.startsWith('MsoTitle')) return 'Title';
      if (c.startsWith('MsoSubtitle')) return 'Subtitle';
      if (c.startsWith('MsoQuote')) return 'Quote';
    }
    return null;
  }

  void _indents(String tag, Map<String, String> css, _HtmlStyle style, _HtmlBlock block) {
    if (block.item != null) return;
    final int? left = _twips(_edge(css, 'margin', 3), style);
    final int? right = _twips(_edge(css, 'margin', 1), style);
    if (tag == 'blockquote') {
      block
        ..left += left ?? 720
        ..right += right ?? 720;
    } else {
      block
        ..left += left ?? (tag == 'dd' ? 720 : 0)
        ..right += right ?? 0;
    }
    block
      ..left = block.left.clamp(0, 7200)
      ..right = block.right.clamp(0, 7200)
      ..first = (_twips(css['text-indent'], style) ?? block.first).clamp(-7200, 7200);
  }

  // ---- Lists ----

  // The list a `ul` or `ol` opens, as its tag and number: a list in one of
  // the same kind is a level of that, one that starts with the next number
  // of the list before it goes on with that (LibreOffice).
  String _openList(String tag, Map<String, String> css, List<String> lists, {int? start}) {
    if (css['list-style-type'] == 'none' || css['list-style'] == 'none') return '${tag}0';
    if (lists.isNotEmpty && lists.last.startsWith(tag) && lists.last != '${tag}0') return lists.last;
    final ({int numId, int next})? before = _ended[lists.length];
    if (tag == 'ol' && start != null && start > 1 && before != null && before.numId > 0 && before.next == start) {
      return 'ol${before.numId}';
    }
    return '$tag${_newList(bullet: tag == 'ul')}';
  }

  int _newList({required bool bullet}) {
    _listCount++;
    _head.write('<wo:list num="$_listCount" kind="${bullet ? 'bullet' : 'number'}"/>');
    return _listCount;
  }

  // The list of a paragraph of Word; whether it is numbered shows in the
  // label written before its text.
  int _wordList(html_dom.Element e, String key) => _wordLists.putIfAbsent(key, () {
        String label = '';
        for (final html_dom.Element span in e.getElementsByTagName('span')) {
          if (RegExp(r'mso-list:\s*ignore', caseSensitive: false).hasMatch(span.attributes['style'] ?? '')) {
            label = span.text.replaceAll('\u00A0', ' ').trim();
            break;
          }
        }
        return _newList(bullet: !RegExp(r'^\(?([0-9]+|[a-zA-Z]{1,5}[.)])').hasMatch(label));
      });

  // ---- Character formatting ----

  static const List<double> _fontSizes = <double>[7.5, 10, 12, 13.5, 18, 24, 36];
  static const Map<String, double> _sizeNames = <String, double>{
    'xx-small': 7, 'x-small': 7.5, 'small': 10, 'medium': 12, 'large': 13.5, 'x-large': 18, 'xx-large': 24, //
  };

  void _tagStyle(String tag, html_dom.Element e, _HtmlStyle style) {
    switch (tag) {
      case 'b' || 'strong' || 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        style.bold = true;
      case 'i' || 'em' || 'cite' || 'dfn' || 'var':
        style.italic = true;
      case 'u' || 'ins':
        style.underline = true;
      case 's' || 'strike' || 'del':
        style.strike = true;
      case 'sup':
        style.verticalAlign = 'superscript';
      case 'sub':
        style.verticalAlign = 'subscript';
      case 'code' || 'kbd' || 'samp' || 'tt':
        style.font = 'Courier New';
      case 'pre':
        style
          ..font = 'Courier New'
          ..pre = true;
      case 'mark':
        style.highlight = 'yellow';
      case 'a':
        final String url = e.attributes['href']?.trim() ?? '';
        if (woIsSafeUrl(url)) {
          style.link = url;
          _styles.add('Hyperlink');
        }
      case 'center':
        style.align = 'center';
      case 'font':
        style.color = _cssColour(e.attributes['color']) ?? style.color;
        style.font = _fontOf(e.attributes['face']) ?? style.font;
        final int? size = int.tryParse(e.attributes['size'] ?? '');
        if (size != null && size >= 1 && size <= 7) style.size = (_fontSizes[size - 1] * 2).round();
    }
  }

  // The attribute `align`. In browsers a style sheet goes before it, but
  // LibreOffice writes `p { text-align: left }` and means the attribute.
  static void _alignAttribute(html_dom.Element e, _HtmlStyle style) {
    final String? align = e.attributes['align']?.toLowerCase();
    if (align == null || _cssDeclarations(e.attributes['style'] ?? '').containsKey('text-align')) return;
    style.align = align;
  }

  void _cssStyle(String tag, Map<String, String> css, _HtmlStyle outer, _HtmlStyle style) {
    void size(String value) {
      final String v = value.toLowerCase();
      final double current = (outer.size ?? 24) / 2;
      final double? points = _sizeNames[v] ??
          (v.endsWith('%') ? _cssPart(v, current) : _points(v, current));
      // superscript is drawn smaller anyway
      if (points != null && points > 0 && tag != 'sup' && tag != 'sub') style.size = (points * 2).round().clamp(2, 3276);
    }

    void weight(String v) {
      if (v == 'bold' || v == 'bolder') style.bold = true;
      if (v == 'normal' || v == 'lighter') style.bold = false;
      final int? number = int.tryParse(v);
      if (number != null) style.bold = number >= 600;
    }

    for (final MapEntry<String, String>(:String key, :String value) in css.entries) {
      final String v = value.toLowerCase();
      switch (key) {
        case 'font':
          final Match? m = RegExp(r'^(.*?)([\d.]+(?:px|pt|em|rem|%))(?:\s*/\s*\S+)?\s+(.+)$', dotAll: true).firstMatch(value);
          if (m == null) continue;
          style.italic = false;
          style.bold = false;
          for (final String word in m.group(1)!.toLowerCase().split(RegExp(r'\s+'))) {
            if (word == 'italic' || word == 'oblique') style.italic = true;
            weight(word);
          }
          size(m.group(2)!);
          style.font = _fontOf(m.group(3)) ?? style.font;
        case 'font-weight':
          weight(v);
        case 'font-style':
          style.italic = v == 'italic' || v == 'oblique' || v == 'inherit' && style.italic;
        case 'font-family':
          style.font = _fontOf(value) ?? style.font;
        case 'font-size':
          size(value);
        case 'color':
          final String? colour = _cssColour(v);
          if (colour != null && colour.isNotEmpty) style.color = colour;
        case 'background' || 'background-color':
          final String? colour = _cssColour(key == 'background' ? _firstColour(v) : v);
          if (colour != null && colour.isNotEmpty) {
            style
              ..background = colour
              ..highlight = null;
          }
        case 'mso-highlight':
          for (final String name in _highlightColours.keys) {
            if (name.toLowerCase() == v) style.highlight = name;
          }
        case 'text-decoration' || 'text-decoration-line':
          // a line drawn by an element around this one stays
          style
            ..underline = v.contains('underline') || outer.underline
            ..strike = v.contains('line-through') || outer.strike;
        case 'vertical-align' when !_blockTags.contains(tag):
          if (v == 'super') style.verticalAlign = 'superscript';
          if (v == 'sub') style.verticalAlign = 'subscript';
          if (v == 'baseline' && tag != 'sup' && tag != 'sub') style.verticalAlign = null;
        case 'text-transform':
          style.caps = v == 'uppercase';
        case 'font-variant' || 'font-variant-caps':
          style.smallCaps = v.contains('small-caps');
        case 'white-space':
          style.pre = v.startsWith('pre') && v != 'pre-line' || v == 'break-spaces';
        case 'text-align':
          style.align = v;
        case 'line-height':
          final double? factor = v.endsWith('%') ? _cssPart(v, 1) : double.tryParse(v);
          // a number counts from the font size, which a line of the
          // document exceeds by about a fifth
          if (factor != null && factor >= 0.5 && factor <= 10) {
            style.line = (factor * (v.endsWith('%') ? 240 : 200)).round();
          } else if (v == 'normal') {
            // single in Word, elsewhere as in the document
            style.line = _isWord ? 240 : null;
          }
      }
    }
  }

  // The first font of a list; null for one that only names a kind.
  static String? _fontOf(String? families) {
    if (families == null) return null;
    final String name = families.split(',').first.replaceAll(RegExp('["\']'), '').trim();
    if (name.isEmpty || name.length > 64 || name.startsWith('-') || name.startsWith('var(')) return null;
    return switch (name.toLowerCase()) {
      // the default fonts of browsers
      'monospace' || 'ui-monospace' || 'courier' => 'Courier New',
      'times' => 'Times New Roman',
      'serif' || 'sans-serif' || 'system-ui' || 'cursive' || 'fantasy' || 'inherit' || 'initial' || 'ui-sans-serif' || //
      'blinkmacsystemfont' || '.applesystemuifont' =>
        null,
      _ => name,
    };
  }

  static String? _firstColour(String? background) {
    if (background == null) return null;
    for (final Match m in RegExp(r'rgba?\([^)]*\)|[^\s(]+(?:\([^)]*\))?').allMatches(background)) {
      if (_cssColour(m.group(0)) != null) return m.group(0);
    }
    return null;
  }

  // The run properties of [style] in [block].
  String _rPr(_HtmlStyle style, _HtmlBlock block) {
    final _HtmlStyle? base = block.base;
    final StringBuffer out = StringBuffer();
    // the colour and the line of a link are those of its style
    final bool link = style.link != null;
    if (link) out.write('<w:rStyle w:val="Hyperlink"/>');
    if (style.font != null && style.font != base?.font) {
      final String font = _escape(style.font!);
      out.write('<w:rFonts w:ascii="$font" w:hAnsi="$font" w:cs="$font"/>');
    }
    if (style.bold && !(base?.bold ?? false)) out.write('<w:b/><w:bCs/>');
    if (style.italic && !(base?.italic ?? false)) out.write('<w:i/><w:iCs/>');
    if (style.caps) {
      out.write('<w:caps/>');
    } else if (style.smallCaps) {
      out.write('<w:smallCaps/>');
    }
    if (style.strike) out.write('<w:strike/>');
    final String? background = style.background == 'FFFFFF' && block.background == null ? null : style.background;
    final String? color = style.color;
    if (!link && color != null && color != base?.color) {
      final bool automatic = color == '000000' && base == null && background == null && block.background == null;
      final bool invisible = color == 'FFFFFF' && background == null && block.background == null && style.highlight == null;
      if (!automatic && !invisible) out.write('<w:color w:val="$color"/>');
    }
    if (style.size != null && style.size != base?.size) out.write('<w:sz w:val="${style.size}"/><w:szCs w:val="${style.size}"/>');
    if (style.highlight != null) out.write('<w:highlight w:val="${style.highlight}"/>');
    if (style.underline && !link) out.write('<w:u w:val="single"/>');
    if (style.highlight == null && background != null && background != block.background) {
      out.write('<w:shd w:val="clear" w:color="auto" w:fill="$background"/>');
    }
    if (style.verticalAlign != null) out.write('<w:vertAlign w:val="${style.verticalAlign}"/>');
    return out.isEmpty ? '' : '<w:rPr>$out</w:rPr>';
  }

  // ---- Text ----

  static final RegExp _white = RegExp(r'[ \t\r\n\f]+');

  void _image(html_dom.Element e, Map<String, String> css, _HtmlStyle style, _HtmlFlow flow) {
    final ({String key, WoImageData image})? there = _images[e.attributes['src']];
    if (there == null) return;
    int? size(String name) {
      final int? twips = _twips(css[name], style);
      if (twips != null) return twips > 0 ? twips * _emuPerTwip : null;
      final int? pixels = _int(e.attributes[name]);
      return pixels != null && pixels > 0 ? (pixels * _px * _emuPerInch / 72).round() : null;
    }

    int? width = size('width');
    int? height = size('height');
    // tracking pixels
    if ((width ?? there.image.width * 9525) < 3 * 9525 && (height ?? there.image.height * 9525) < 3 * 9525) return;
    final bool sideways = there.image.orientation >= 5;
    final double ratio = sideways ? there.image.height / there.image.width : there.image.width / there.image.height;
    width ??= height == null ? null : (height * ratio).round();
    height ??= width == null ? null : (width / ratio).round();
    final _HtmlParagraph p = _paragraph(style, flow);
    p.pictures.add(WoFragment._pictureXml(there.key, there.image, width: width, height: height, description: e.attributes['alt']));
    _put(woObjectCharacter, style, flow);
  }

  void _text(String data, _HtmlStyle style, _HtmlFlow flow) {
    String text = data.replaceAll(woObjectCharacter, '');
    if (style.pre) {
      text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll('\f', '');
      if (text.isEmpty || flow.open == null && text.trim().isEmpty && !text.contains('\u00A0')) return;
      final List<String> lines = text.split('\n');
      for (int i = 0; i < lines.length; i++) {
        if (i > 0) _paragraph(style, flow).breaks++;
        if (lines[i].isNotEmpty) _put(lines[i], style, flow);
      }
      return;
    }
    if (style.spaces) {
      _put(text.replaceAll('\u00A0', ' ').replaceAll(RegExp('[\r\n\t\f]'), ' '), style, flow);
      return;
    }
    text = text.replaceAll(_white, ' ');
    // a space at the edge of a part of a paragraph belongs to it
    final bool kept = flow.open == null && flow.startsPartly && data.startsWith(' ') && text != ' ';
    if (!kept && (flow.open?.afterSpace ?? true)) text = text.replaceFirst(RegExp('^ '), '');
    if (text.isEmpty) return;
    // browsers write several spaces with non-breaking ones between them
    text = text.replaceAllMapped(RegExp('\u00A0+ | \u00A0+'), (Match m) => ' ' * m.group(0)!.length);
    _put(text, style, flow);
    flow.open!.afterSpace = text.endsWith(' ');
  }

  // Adds [text] to the open paragraph, opening one if there is none.
  void _put(String text, _HtmlStyle style, _HtmlFlow flow) {
    final _HtmlParagraph p = _paragraph(style, flow);
    final String rPr = _rPr(style, p.block);
    if (p.breaks > 0) p.add(rPr, '\n' * p.breaks, style.link);
    p
      ..breaks = 0
      ..add(rPr, text, style.link)
      ..afterSpace = false;
  }

  void _break(html_dom.Element e, Map<String, String> css, _HtmlStyle style, _HtmlFlow flow) {
    // Chrome and Safari: the end of the paragraph
    if (e.classes.contains('Apple-interchange-newline')) return;
    if (css['page-break-before'] == 'always') {
      _put('\f', style, flow);
      return;
    }
    _paragraph(style, flow)
      ..trim()
      ..breaks += 1
      ..afterSpace = true;
  }

  _HtmlParagraph _paragraph(_HtmlStyle style, _HtmlFlow flow) =>
      flow.open ??= _HtmlParagraph(flow.block, style.align, style.line);

  // Ends the open paragraph.
  void _close(_HtmlFlow flow) {
    final _HtmlParagraph? p = flow.open;
    if (p == null) return;
    flow.open = null;
    if (!identical(p, flow.partly)) p.trim();
    final _HtmlBlock block = p.block;
    final String text = p.runs.map(((String, StringBuffer, String?) r) => r.$2.toString()).join();
    // Word and others write empty paragraphs with a non-breaking space
    final bool empty = text.replaceAll('\u00A0', '').isEmpty;
    final StringBuffer pPr = StringBuffer();
    if (block.styleName != null) pPr.write('<w:pStyle w:val="${_escape(block.styleName!)}"/>');
    if (block.breakBefore) {
      pPr.write('<w:pageBreakBefore/>');
      block.breakBefore = false;
    }
    final _HtmlItem? item = block.item;
    int left = block.left;
    int first = block.first;
    if (item != null) {
      if (!item.used) {
        pPr.write('<w:numPr><w:ilvl w:val="${item.level}"/><w:numId w:val="${item.numId}"/></w:numPr>');
        left = 0;
      } else {
        left = 720 * (item.level + 1);
      }
      first = 0;
      item.used = true;
    }
    if (block.background != null) pPr.write('<w:shd w:val="clear" w:color="auto" w:fill="${block.background}"/>');
    // the spacing of a heading is that of its style
    final bool own = block.styleName == null;
    final String spacing = <String>[
      if (own && block.before != null) ' w:before="${block.before!.clamp(0, 31680)}"',
      if (own && block.after != null) ' w:after="${block.after!.clamp(0, 31680)}"',
      if (own && p.line != null) ' w:line="${p.line}" w:lineRule="auto"',
    ].join();
    final String indents = <String>[
      if (left != 0) ' w:left="$left"',
      if (block.right != 0) ' w:right="${block.right}"',
      if (first > 0) ' w:firstLine="$first"',
      if (first < 0) ' w:hanging="${-first}"',
    ].join();
    final String? jc = switch (p.align) {
      'center' || '-webkit-center' => 'center',
      'right' || 'end' => 'right',
      'justify' => 'both',
      _ => null,
    };
    // the spacing alone is no reason to take the paragraph mark
    flow.endsPlain = pPr.isEmpty && indents.isEmpty && jc == null;
    flow.endsPartly = identical(p, flow.partly);
    if (spacing.isNotEmpty) pPr.write('<w:spacing$spacing/>');
    if (indents.isNotEmpty) pPr.write('<w:ind$indents/>');
    if (jc != null) pPr.write('<w:jc w:val="$jc"/>');
    final StringBuffer out = StringBuffer('<w:p>');
    if (pPr.isNotEmpty) out.write('<w:pPr>$pPr</w:pPr>');
    if (!empty) {
      String? open;
      for (final (String rPr, StringBuffer content, String? link) in p.runs) {
        if (link != open) {
          if (open != null) out.write('</w:hyperlink>');
          if (link != null) out.write('<w:hyperlink w:url="${_escape(link)}">');
          open = link;
        }
        _run(out, rPr, content.toString(), p.pictures);
      }
      if (open != null) out.write('</w:hyperlink>');
      flow.hasText = true;
    }
    out.write('</w:p>');
    flow
      ..blocks.add(out.toString())
      ..longest = max(flow.longest, text.length);
  }

  static void _run(StringBuffer out, String rPr, String content, List<String> pictures) {
    if (content.isEmpty) return;
    out.write('<w:r>$rPr');
    for (final Match m in RegExp('[\t\n\f\u00AD\u2011\uFFFC]|[^\t\n\f\u00AD\u2011\uFFFC]+').allMatches(content)) {
      final String part = m.group(0)!;
      switch (part) {
        case '\t':
          out.write('<w:tab/>');
        case '\n':
          out.write('<w:br/>');
        case '\f':
          out.write('<w:br w:type="page"/>');
        case woObjectCharacter:
          out.write(pictures.removeAt(0));
        case '\u00AD':
          out.write('<w:softHyphen/>');
        case '\u2011':
          out.write('<w:noBreakHyphen/>');
        default:
          out.write('<w:t xml:space="preserve">${_escape(part)}</w:t>');
      }
    }
    out.write('</w:r>');
  }

  // [text] for XML, without the characters that XML does not allow.
  static String _escape(String text) {
    final StringBuffer out = StringBuffer();
    for (final int c in text.runes) {
      switch (c) {
        case 0x26:
          out.write('&amp;');
        case 0x3C:
          out.write('&lt;');
        case 0x3E:
          out.write('&gt;');
        case 0x22:
          out.write('&quot;');
        case < 0x20 || 0xFFFC || 0xFFFE || 0xFFFF || >= 0xD800 && <= 0xDFFF:
          break;
        default:
          out.writeCharCode(c);
      }
    }
    return out.toString();
  }

  // ---- Tables ----

  static const int _maxColumns = WoInsertTable.maxColumns;

  void _table(html_dom.Element table, Map<String, String> css, _HtmlStyle outer, _HtmlFlow flow, int depth) {
    _close(flow);
    final _HtmlStyle style = outer.copy()
      ..align = null
      ..background = null;
    _cssStyle('table', css, outer, style);
    style
      ..align = null
      ..background = null;
    final List<(html_dom.Element, bool)> trs = <(html_dom.Element, bool)>[];
    final List<int> widths = <int>[];
    void widthOf(int column, String? value, [int padding = 0]) {
      final int? points = _twips(value, style);
      final int? width = points == null || points <= 0 ? null : points + padding;
      if (width == null || width <= 0 || column >= _maxColumns) return;
      while (widths.length <= column) {
        widths.add(0);
      }
      widths[column] = max(widths[column], min(width, 31680));
    }

    int column = 0;
    void columns(html_dom.Element e) {
      final int span = _count(e.attributes['span'], _maxColumns);
      for (int i = 0; i < span; i++) {
        widthOf(column++, _sheet.of('col', e.classes, e.attributes['style'])['width'] ?? _pixels(e.attributes['width']));
      }
    }

    for (final html_dom.Element part in table.children) {
      switch (part.localName) {
        case 'caption':
          _element(part, outer, flow, const <String>[], depth + 1);
        case 'col':
          columns(part);
        case 'colgroup':
          part.children.where((html_dom.Element e) => e.localName == 'col').forEach(columns);
        case 'thead' || 'tbody' || 'tfoot':
          for (final html_dom.Element tr in part.children) {
            if (tr.localName == 'tr') trs.add((tr, part.localName == 'thead'));
          }
        case 'tr':
          trs.add((part, false));
      }
    }

    final bool ruled = (int.tryParse(table.attributes['border'] ?? '') ?? 0) > 0;
    final List<(List<_HtmlCell>, bool)> rows = <(List<_HtmlCell>, bool)>[];
    // cells of rows above that go on: by first column, their span, the rows
    // left and the cell properties
    final Map<int, ({int span, int left, String tcPr})> merged = <int, ({int span, int left, String tcPr})>{};
    int count = 0;
    bool hasText = false;
    final List<int> natural = <int>[];
    for (int r = 0; r < trs.length; r++) {
      final (html_dom.Element tr, bool header) = trs[r];
      final Map<String, String> rowCss = _sheet.of('tr', tr.classes, tr.attributes['style']);
      if (rowCss['display'] == 'none') continue;
      final _HtmlStyle rowStyle = style.copy();
      _cssStyle('tr', rowCss, style, rowStyle);
      rowStyle.background = null;
      final List<_HtmlCell> cells = <_HtmlCell>[];
      int c = 0;
      void goOn() {
        while (true) {
          final ({int span, int left, String tcPr})? above = merged[c];
          if (above == null) return;
          cells.add(_HtmlCell(c, above.span, 'continue', above.tcPr, '<w:p/>'));
          if (above.left > 1) {
            merged[c] = (span: above.span, left: above.left - 1, tcPr: above.tcPr);
          } else {
            merged.remove(c);
          }
          c += above.span;
        }
      }

      for (final html_dom.Element td in tr.children) {
        final String tag = td.localName ?? '';
        if (tag != 'td' && tag != 'th') continue;
        goOn();
        if (c >= _maxColumns) break;
        int span = _count(td.attributes['colspan'], _maxColumns - c);
        // up to the next cell that goes on from above
        for (int i = 1; i < span; i++) {
          if (merged.containsKey(c + i)) span = i;
        }
        final int down = td.attributes['rowspan'] == '0' ? trs.length - r : _count(td.attributes['rowspan'], trs.length - r);
        final Map<String, String> tdCss = _sheet.of(tag, td.classes, td.attributes['style']);
        final _HtmlStyle cellStyle = rowStyle.copy();
        if (tag == 'th') {
          cellStyle
            ..bold = true
            ..align = 'center';
        }
        _cssStyle(tag, tdCss, rowStyle, cellStyle);
        _alignAttribute(td.attributes.containsKey('align') ? td : tr, cellStyle);
        cellStyle.background = null;
        final String? background = _cssColour(tdCss['background-color'] ??
            _firstColour(tdCss['background']) ??
            td.attributes['bgcolor'] ??
            rowCss['background-color'] ??
            _firstColour(rowCss['background']) ??
            tr.attributes['bgcolor'] ??
            css['background-color'] ??
            _firstColour(css['background']) ??
            table.attributes['bgcolor']);
        final String? fill = background == null || background.isEmpty || background == 'FFFFFF' ? null : background;
        final String tcPr = <String>[
          _borders(tdCss, ruled, cellStyle),
          if (fill != null) '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>',
          switch (tdCss['vertical-align'] ?? td.attributes['valign'] ?? tr.attributes['valign']) {
            'middle' || 'center' => '<w:vAlign w:val="center"/>',
            'bottom' => '<w:vAlign w:val="bottom"/>',
            _ => '',
          },
        ].join();
        final _HtmlFlow content = _HtmlFlow()..block.background = null;
        _nodes(td, cellStyle, content, const <String>[], depth + 2);
        _close(content);
        hasText = hasText || content.hasText;
        if (content.blocks.isEmpty || content.blocks.last.startsWith('<w:tbl>')) content.blocks.add('<w:p/>');
        cells.add(_HtmlCell(c, span, down > 1 ? 'restart' : null, tcPr, content.blocks.join()));
        if (down > 1) merged[c] = (span: span, left: down - 1, tcPr: tcPr);
        if (span == 1) {
          // the width of a cell is without its padding, but not in Word
          final int padding = _isWord
              ? 0
              : (_twips(_edge(tdCss, 'padding', 1), cellStyle) ?? 0) + (_twips(_edge(tdCss, 'padding', 3), cellStyle) ?? 0);
          widthOf(c, tdCss['width'] ?? _pixels(td.attributes['width']), padding);
          while (natural.length <= c) {
            natural.add(0);
          }
          natural[c] = max(natural[c], content.longest.clamp(4, 45) * 120 + 300);
        }
        c += span;
      }
      goOn();
      if (cells.isEmpty) continue;
      count = max(count, c);
      rows.add((cells, header));
    }
    if (rows.isEmpty) return;

    while (widths.length < count) {
      widths.add(0);
    }
    for (int i = 0; i < count; i++) {
      if (widths[i] == 0) widths[i] = i < natural.length && natural[i] > 0 ? natural[i] : 1440;
    }
    final String? jc = switch (table.attributes['align']?.toLowerCase()) {
      'center' => 'center',
      'right' => 'right',
      _ => _edge(css, 'margin', 3) == 'auto' ? (_edge(css, 'margin', 1) == 'auto' ? 'center' : 'right') : null,
    };
    if (ruled) _styles.add('Table Grid');
    final StringBuffer out = StringBuffer('<w:tbl><w:tblPr>${ruled ? '<w:tblStyle w:val="Table Grid"/>' : ''}'
        '<w:tblW w:w="0" w:type="auto"/>${jc == null ? '' : '<w:jc w:val="$jc"/>'}</w:tblPr><w:tblGrid>');
    for (final int width in widths.take(count)) {
      out.write('<w:gridCol w:w="$width"/>');
    }
    out.write('</w:tblGrid>');
    for (final (List<_HtmlCell> cells, bool header) in rows) {
      out.write('<w:tr>${header ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}');
      // a short row: cells up to the right edge
      final int end = cells.last.start + cells.last.span;
      if (end < count) cells.add(_HtmlCell(end, count - end, null, '', '<w:p/>'));
      for (final _HtmlCell cell in cells) {
        final int width = widths.sublist(cell.start, cell.start + cell.span).fold<int>(0, (int a, int b) => a + b);
        out.write('<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/>'
            '${cell.span > 1 ? '<w:gridSpan w:val="${cell.span}"/>' : ''}'
            '${cell.merge == null ? '' : '<w:vMerge w:val="${cell.merge}"/>'}${cell.tcPr}</w:tcPr>${cell.content}</w:tc>');
      }
      out.write('</w:tr>');
    }
    out.write('</w:tbl>');
    // two tables in a row would be one
    if (flow.blocks.isNotEmpty && flow.blocks.last.startsWith('<w:tbl>')) flow.blocks.add('<w:p/>');
    flow
      ..blocks.add(out.toString())
      ..longest = max(flow.longest, 45)
      ..endsPartly = false
      ..hasText = flow.hasText || hasText;
  }

  static int _count(String? value, int limit) => max(1, min(int.tryParse(value?.trim() ?? '') ?? 1, limit));

  // `w:tcBorders` of a cell; '' if nothing is said about them.
  String _borders(Map<String, String> css, bool ruled, _HtmlStyle style) {
    final StringBuffer out = StringBuffer();
    const List<String> edges = <String>['top', 'right', 'bottom', 'left'];
    for (final int i in const <int>[0, 3, 2, 1]) {
      String? line;
      double? width;
      String? colour;
      bool given = false;
      void read(String? value) {
        if (value == null) return;
        given = true;
        for (final Match m in RegExp(r'rgba?\([^)]*\)|\S+').allMatches(value.toLowerCase())) {
          final String word = m.group(0)!;
          if (const <String>{'none', 'hidden', 'solid', 'double', 'dotted', 'dashed', 'groove', 'ridge', 'inset', 'outset'}
              .contains(word)) {
            line = word;
          } else if (const <String, double>{'thin': 0.75, 'medium': 2.25, 'thick': 3.75}[word] case final double w) {
            width = w;
          } else if (_points(word, (style.size ?? 24) / 2) case final double w) {
            width = w;
          } else {
            colour = _cssColour(word) ?? colour;
          }
        }
      }

      final String edge = edges[i];
      read(css['border']);
      for (final String what in const <String>['width', 'style', 'color']) {
        read(_sided(css['border-$what'], i));
      }
      read(css['border-$edge']);
      for (final String what in const <String>['width', 'style', 'color']) {
        read(css['border-$edge-$what']);
      }
      // Word: the borders as they are in the document (`border` has at least
      // a point, and none where the cell beside it has one)
      read(css['mso-border-alt']);
      read(css['mso-border-$edge-alt']);
      if (!given) continue;
      if (line == null || line == 'none' || line == 'hidden' || (width ?? 1) <= 0 || colour == '') {
        // hides the line of the style "Table Grid"
        if (ruled) out.write('<w:$edge w:val="nil"/>');
        continue;
      }
      final String val = switch (line) { 'double' || 'dotted' || 'dashed' => line!, _ => 'single' };
      final int size = ((width ?? 2.25) * 8 / (val == 'double' ? 3 : 1)).round().clamp(2, 96);
      out.write('<w:$edge w:val="$val" w:sz="$size" w:space="0" w:color="${colour == null || colour == '000000' ? 'auto' : colour}"/>');
    }
    return out.isEmpty ? '' : '<w:tcBorders>$out</w:tcBorders>';
  }

  // ---- Lengths ----

  static String? _pixels(String? value) => value != null && double.tryParse(value) != null ? '${value}px' : value;

  // The value for side [i] (top, right, bottom, left) of one to four.
  static String? _sided(String? value, int i) {
    if (value == null) return null;
    final List<String> all =
        <String>[for (final Match m in RegExp(r'[^\s(]+(?:\([^)]*\))?').allMatches(value)) m.group(0)!];
    if (all.isEmpty) return null;
    return switch (all.length) { 1 => all[0], 2 => all[i % 2], 3 => all[i == 3 ? 1 : i], _ => all[i] };
  }

  // The [property] (margin, padding) at side [i]; the later of the shorthand and the
  // single one counts.
  static String? _edge(Map<String, String> css, String property, int i) {
    final String side = '$property-${const <String>['top', 'right', 'bottom', 'left'][i]}';
    String? value;
    for (final MapEntry<String, String> entry in css.entries) {
      if (entry.key == property) value = _sided(entry.value, i);
      if (entry.key == side) value = entry.value;
    }
    return value;
  }

  // A length in points, null if it is none (auto, a percentage, …).
  double? _points(String? value, double em) {
    final Match? m = RegExp(r'^([+-]?(?:\d+\.?\d*|\.\d+))(pt|px|in|cm|mm|pc|em|rem)?$').firstMatch(value?.trim().toLowerCase() ?? '');
    if (m == null) return null;
    final double number = double.parse(m.group(1)!);
    final double? unit = switch (m.group(2)) {
      'pt' => 1,
      'px' => _px,
      'in' => 72,
      'cm' => 72 / 2.54,
      'mm' => 72 / 25.4,
      'pc' => 12,
      'em' => em,
      'rem' => 12,
      _ => number == 0 ? 1 : null,
    };
    final double? points = unit == null ? null : number * unit;
    return points != null && points.isFinite && points.abs() < 1e6 ? points : null;
  }

  int? _twips(String? value, _HtmlStyle style) {
    final double? points = _points(value, (style.size ?? 24) / 2);
    return points == null ? null : (points * 20).round();
  }
}
