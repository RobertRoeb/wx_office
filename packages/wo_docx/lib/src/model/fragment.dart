// Fragments: formatted text copied out of a document (paragraphs with
// their runs and properties, tables between them) and inserted into one, for the clipboard and
// drag and drop.

part of '../../wo_docx.dart';

/// Formatted text copied from a document with [WoDocument.copyFragment],
/// to be inserted with [WoInsertFragment] (copy and paste, drag and drop).
///
/// A fragment is a list of paragraphs (`w:p` with their properties and
/// runs) and tables between them. Inserted, the first one continues the paragraph at the point and
/// the last one is continued by the text after it, as with text copied in
/// Word: a fragment of one paragraph is inserted into the line; one of
/// several splits the paragraph, and the paragraph marks copied come with
/// it (the first paragraph takes the properties of the first copied one).
///
/// Text and pictures are kept: runs with text, tabs, breaks,
/// hyphens, symbols and pictures, with character formatting and the properties of
/// their paragraphs (styles, lists, alignment, …), in tables too, and links (those
/// to a place in the document only within it). Footnotes and endnotes come with
/// their references, where they are inserted into the body text. Fields,
/// content controls and revisions give their text; shapes, objects,
/// bookmarks and comments are left out. Pictures keep their size,
/// rotation, cropping and description, not their effects; floating ones go
/// into the line. Styles and lists refer to the document copied from: inserted into
/// another one, styles are found by name (built-in ones are added, others
/// dropped), and lists become new lists of the same kind, bullets or
/// numbers, in the format of [WoSetList].
///
/// [toHtml] and [woFragmentFromHtml] exchange text with other programs.
///
/// ```dart
/// final WoFragment fragment = document.copyFragment(start, end);
/// final String xml = fragment.toXml();          // e.g. for the clipboard
/// other.apply(WoInsertFragment(caret.paragraph, caret.offset, WoFragment.fromXml(xml)));
/// ```
final class WoFragment {
  WoFragment._(this._blocks, this._styleNames, this._source,
      {Map<int, WoListKind> lists = const <int, WoListKind>{},
      Map<XmlElement, int> numbers = const <XmlElement, int>{},
      Map<String, WoImageData> images = const <String, WoImageData>{},
      Map<(WoNoteKind, String), XmlElement> notes = const <(WoNoteKind, String), XmlElement>{}})
      : _lists = lists,
        _notes = notes,
        _numbers = numbers,
        _images = images;

  /// A picture from an image file, to be inserted into the line. It is as
  /// large as its resolution says, but not wider than the text or higher
  /// than the page where it is inserted; a photo is turned upright.
  ///
  /// [width] and [height], in twips, give it another size (with the same
  /// limits); if only one is given, the other follows from it.
  factory WoFragment.picture(WoImageData image, {String? description, int? width, int? height}) {
    final bool sideways = image.orientation >= 5;
    final double ratio = sideways ? image.height / image.width : image.width / image.height;
    final int? w = width ?? (height == null ? null : (height * ratio).round());
    final int? h = height ?? (width == null ? null : (width / ratio).round());
    final XmlElement p = XmlDocument.parse('<w:p xmlns:w="$woNsW"><w:r>'
            '${_pictureXml('image1', image, width: w == null ? null : max(1, w) * _emuPerTwip, height: h == null ? null : max(1, h) * _emuPerTwip, description: description)}</w:r></w:p>')
        .rootElement;
    return WoFragment._(<XmlElement>[_detached(p)], const <String, String>{}, null,
        images: <String, WoImageData>{'image1': image}).._fit = true;
  }

  // The `w:drawing` of a fragment for [image]; its size in EMU, if given, is
  // that of the picture as it is seen.
  static String _pictureXml(String key, WoImageData image, {int? width, int? height, String? description}) {
    final int o = image.orientation;
    final bool sideways = o >= 5;
    final int w = (sideways ? height : width) ?? (image.width * _emuPerInch / image.dpi).round();
    final int h = (sideways ? width : height) ?? (image.height * _emuPerInch / image.dpi).round();
    final XmlElement drawing = _newW(XmlDocument.parse('<w:x xmlns:w="$woNsW"/>').rootElement, 'drawing');
    final double scale = min(1.0, _maxPictureEmu / max(w, h));
    _setPicture(drawing, key,
        width: max(1, (w * scale).round()),
        height: max(1, (h * scale).round()),
        // mirrored first, then turned
        rotation: switch (o) { 3 => 180, 6 || 7 => 90, 5 || 8 => 270, _ => 0 } * 60000,
        flipHorizontal: o == 2 || o == 5 || o == 7,
        flipVertical: o == 4,
        description: description);
    return drawing.toXmlString();
  }

  /// Reads a fragment written by [toXml]. Throws a [WoDocxException] if
  /// [xml] is not one. The text may come from another program (the
  /// clipboard): what a fragment does not hold is left out.
  factory WoFragment.fromXml(String xml) => WoFragment._read(xml, <String, WoImageData>{});

  // [images]: those the XML does not hold itself.
  factory WoFragment._read(String xml, Map<String, WoImageData> images) {
    final XmlElement root;
    try {
      root = XmlDocument.parse(xml).rootElement;
    } on XmlException catch (e) {
      throw WoDocxException('not a fragment: ${e.message}');
    }
    if (root.name.local != 'fragment' || root.name.namespaceUri != _nsFragment) {
      throw const WoDocxException('not a fragment');
    }
    final Map<String, String> names = <String, String>{};
    final Map<int, WoListKind> lists = <int, WoListKind>{};
    final List<XmlElement> blocks = <XmlElement>[];
    final Map<(WoNoteKind, String), XmlElement> notes = <(WoNoteKind, String), XmlElement>{};
    for (final XmlElement child in root.childElements) {
      if (child.name.local == 'style' && child.name.namespaceUri == _nsFragment) {
        final String? key = child.getAttribute('key');
        final String? name = child.getAttribute('name');
        if (key != null && name != null) names[key] = name;
      } else if (child.name.local == 'list' && child.name.namespaceUri == _nsFragment) {
        final int? num = _int(child.getAttribute('num'));
        if (num != null) lists[num] = child.getAttribute('kind') == 'number' ? WoListKind.number : WoListKind.bullet;
      } else if (child.name.local == 'image' && child.name.namespaceUri == _nsFragment) {
        final String? key = child.getAttribute('key');
        WoImageData? image;
        try {
          final String? svg = child.getAttribute('svg');
          image = WoImageData._ofDocument(base64.decode(child.innerText), svg == null ? null : base64.decode(svg));
        } on FormatException {
          // the picture is left out
        }
        if (key != null && image != null) images[key] = image;
      } else if (_isW(child, 'footnote') || _isW(child, 'endnote')) {
        final XmlElement note = _detached(child);
        note.children.removeWhere((XmlNode n) => !_isW(n, 'p') && !(_isW(n, 'tbl') && _isWholeBlock(n as XmlElement)));
        if (note.childElements.lastOrNull case final XmlElement last? when _isW(last, 'p')) {
          final WoNoteKind kind = _isW(note, 'footnote') ? WoNoteKind.footnote : WoNoteKind.endnote;
          notes[(kind, _attrW(note, 'id') ?? '')] = note;
        }
      } else if (_isW(child, 'p') || _isW(child, 'tbl')) {
        final XmlElement block = _detached(child);
        if (!_isWholeBlock(block)) throw const WoDocxException('a fragment with an incomplete table');
        blocks.add(block);
      }
    }
    for (final XmlElement block in <XmlElement>[...blocks, ...notes.values]) {
      final bool inNote = !_isW(block, 'p') && !_isW(block, 'tbl');
      for (final XmlElement e in <XmlElement>[block, ...block.descendantElements]) {
        if (_isW(e, 'p')) _cleanFragmentParagraph(e, notes: notes, inNote: inNote);
      }
    }
    for (final XmlElement block in <XmlElement>[...blocks, ...notes.values]) {
      for (final XmlElement e in block.descendantElements.toList()) {
        if (_isW(e, 'drawing') && !_isPicture(e, images)) e.parent!.children.remove(e);
      }
    }
    if (blocks.isEmpty || !_isW(blocks.first, 'p') || !_isW(blocks.last, 'p')) {
      throw const WoDocxException('a fragment that does not start and end with a paragraph');
    }
    return WoFragment._(blocks, names, null, lists: lists, images: images, notes: notes);
  }

  // the paragraphs and tables, detached (each the root of its own copy);
  // the first and the last one are paragraphs
  final List<XmlElement> _blocks;
  // names of the styles referred to: "type:id" -> w:name
  final Map<String, String> _styleNames;
  // the document copied from (null when read from XML)
  final WoDocument? _source;
  // the lists the paragraphs refer to by their own `w:numPr`
  final Map<int, WoListKind> _lists;
  // the numbers of the numbered paragraphs where they were copied
  final Map<XmlElement, int> _numbers;
  // the images of the pictures (`w:drawing`, see [_setPicture]) by key
  final Map<String, WoImageData> _images;
  // the notes (`w:footnote`, `w:endnote`) that the paragraphs refer to
  final Map<(WoNoteKind, String), XmlElement> _notes;
  // tables and pictures wider than the text where they are inserted are made
  // smaller (their sizes come from another program)
  bool _fit = false;

  /// The number of paragraphs and tables (at least one paragraph).
  int get length => _blocks.length;

  /// The text of the fragment: the paragraphs joined with `\n`, as
  /// [WoParagraph.text] gives them; the cells of a table with tabs between
  /// them, its rows with `\n`.
  String get text => _blocks.map<String>(_textOf).join('\n');

  // Whether every table in [block] has rows, every row cells, and every
  // cell a paragraph at its end.
  static bool _isWholeBlock(XmlElement block) {
    if (_isW(block, 'p')) return true;
    final List<XmlElement> rows = _childrenW(block, 'tr').toList();
    return rows.isNotEmpty &&
        rows.every((XmlElement tr) {
          final List<XmlElement> cells = _childrenW(tr, 'tc').toList();
          return cells.isNotEmpty &&
              cells.every((XmlElement tc) =>
                  tc.childElements.isNotEmpty &&
                  _isW(tc.childElements.last, 'p') &&
                  _childrenW(tc, 'tbl').every(_isWholeBlock));
        });
  }

  static String _textOf(XmlElement block) {
    if (_isW(block, 'p')) return WoParagraph._runElements(block).map<String>(WoRun._textOf).join();
    return <String>[
      for (final XmlElement tr in _childrenW(block, 'tr'))
        <String>[
          for (final XmlElement tc in _childrenW(tr, 'tc'))
            <String>[
              for (final XmlElement e in tc.childElements)
                if (_isW(e, 'p') || _isW(e, 'tbl')) _textOf(e),
            ].join('\n'),
        ].join('\t'),
    ].join('\n');
  }

  /// The fragment as XML (a `fragment` element of its own namespace with
  /// the paragraphs and the names of the styles they use), for
  /// [WoFragment.fromXml].
  String toXml() {
    final StringBuffer buffer = StringBuffer('<wo:fragment xmlns:wo="$_nsFragment" xmlns:w="$woNsW">');
    for (final MapEntry<String, String> entry in _styleNames.entries) {
      final XmlElement style = XmlElement(XmlName('wo:style'), <XmlAttribute>[
        XmlAttribute(XmlName('key'), entry.key),
        XmlAttribute(XmlName('name'), entry.value),
      ]);
      buffer.write(style.toXmlString());
    }
    for (final MapEntry<int, WoListKind> entry in _lists.entries) {
      buffer.write('<wo:list num="${entry.key}" kind="${entry.value.name}"/>');
    }
    for (final MapEntry<String, WoImageData> entry in _images.entries) {
      final Uint8List? svg = entry.value.svg;
      buffer.write('<wo:image key="${_HtmlReader._escape(entry.key)}"${svg == null ? '' : ' svg="${base64.encode(svg)}"'}>${base64.encode(entry.value.bytes)}</wo:image>');
    }
    final XmlElement holder = XmlDocument.parse('<w:x xmlns:w="$woNsW"/>').rootElement;
    for (final XmlElement p in <XmlElement>[..._notes.values, ..._blocks]) {
      final XmlElement imported = _importW(holder, p);
      holder.children.add(imported);
      buffer.write(imported.toXmlString());
      holder.children.remove(imported);
    }
    buffer.write('</wo:fragment>');
    return buffer.toString();
  }
}

const String _nsFragment = 'urn:wxoffice:fragment:1';

/// Inserts [fragment] at [offset] of [paragraph] (see [WoFragment]). The
/// caret goes after the inserted text; paragraphs inserted get new
/// paragraph ids.
final class WoInsertFragment extends WoEdit {
  /// Creates the edit.
  const WoInsertFragment(this.paragraph, this.offset, this.fragment);

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the fragment goes.
  final int offset;

  /// The fragment.
  final WoFragment fragment;
}

// Children of runs and paragraphs a fragment keeps; wrappers give their
// content.
const Set<String> _fragmentRunContent = <String>{
  'rPr', 't', 'tab', 'ptab', 'br', 'cr', 'noBreakHyphen', 'softHyphen', 'sym', 'drawing', //
};
const Set<String> _fragmentUnwrapped = <String>{
  'smartTag', 'ins', 'customXml', 'moveTo', 'dir', 'bdo', 'fldSimple', 'sdt', 'sdtContent', //
};

// The elements that refer to a style, and its type.
const Map<String, String> _fragmentStyles = <String, String>{
  'pStyle': 'paragraph', 'rStyle': 'character', 'tblStyle': 'table', //
};

/// Copying fragments.
extension WoDocumentFragments on WoDocument {
  /// The formatted text from [start] to [end] (in either order, in the same
  /// container), see [WoFragment]. Ending at the start of a paragraph, the
  /// fragment ends with an empty paragraph: the paragraph mark before it is
  /// copied.
  WoFragment copyFragment(WoTextPoint start, WoTextPoint end) {
    final (WoTextPoint a, WoTextPoint b) = _orderedEnds(start, end);
    final XmlElement first = a.paragraph._element;
    final XmlElement last = b.paragraph._element;
    final XmlElement container = first.parent! as XmlElement;
    final List<XmlElement> originals = <XmlElement>[
      for (final XmlNode node in container.children.sublist(
          container.children.indexOf(first), container.children.indexOf(last) + 1))
        if (_isW(node, 'p') || _isW(node, 'tbl')) node as XmlElement,
    ];
    final Map<String, String> names = <String, String>{};
    final Map<int, WoListKind> lists = <int, WoListKind>{};
    final Map<XmlElement, int> numbers = Map<XmlElement, int>.identity();
    final Map<XmlElement, WoListLabel> labels = _listLabels();
    final Map<String, WoImageData> images = <String, WoImageData>{};
    final List<XmlElement> blocks = <XmlElement>[];
    final Map<(WoNoteKind, String), XmlElement> notes = <(WoNoteKind, String), XmlElement>{};
    XmlElement picture(XmlElement context, XmlElement object) => _pictureForFragment(context, object, images);
    // the notes that [block] refers to
    void takeNotes(XmlElement block) {
      for (final (WoNoteKind, String) key in _referencesIn(<XmlNode>[block])) {
        final XmlElement? original = notes.containsKey(key) ? null : _readNotes().byId[key];
        if (original == null) continue;
        final XmlElement note = notes[key] = _detached(original, picture);
        _resolveLinks(note, _partOf(original));
        for (final XmlElement e in note.descendantElements.toList()) {
          if (_isW(e, 'p')) _cleanFragmentParagraph(e, inNote: true);
        }
        _nameStyles(note, names);
        _nameLists(note, lists);
      }
    }

    for (final XmlElement original in originals) {
      final XmlElement p = _detached(original, picture);
      _resolveLinks(p, _partOf(original));
      blocks.add(p);
      final int? number = labels[original]?.number;
      if (number != null) numbers[p] = number;
      if (_isW(p, 'tbl')) {
        takeNotes(p);
        for (final XmlElement e in p.descendantElements.toList()) {
          if (_isW(e, 'p')) _cleanFragmentParagraph(e, notes: notes);
        }
        _nameStyles(p, names);
        _nameLists(p, lists);
        continue;
      }
      final int length = _lengthOf(p);
      final int to = identical(original, last) ? b.offset : length;
      final int from = identical(original, first) ? a.offset : 0;
      _deleteIn(p, to, length);
      _deleteIn(p, 0, from);
      takeNotes(p);
      _cleanFragmentParagraph(p, notes: notes);
      _nameStyles(p, names);
      _nameLists(p, lists);
    }
    return WoFragment._(blocks, names, this, lists: lists, numbers: numbers, images: images, notes: notes);
  }

  // Gives the links in [block], copied from [part], their address (`w:url`)
  // in place of the id of a relationship (`w:rid`, see [_importW]).
  void _resolveLinks(XmlElement block, String part) {
    for (final XmlElement e in block.descendantElements) {
      if (!_isW(e, 'hyperlink')) continue;
      final String? id = _attrW(e, 'rid');
      if (id == null) continue;
      _setAttrW(e, 'url', package.relationshipsOf(part).where((WoRelationship r) => r.id == id).firstOrNull?.target);
    }
  }

  // Notes the kinds of the lists that [block] refers to.
  void _nameLists(XmlElement block, Map<int, WoListKind> lists) {
    for (final XmlElement e in block.descendantElements) {
      if (!_isW(e, 'numId')) continue;
      final int? numId = _int(_attrW(e, 'val'));
      final WoListLevel? level = numId == null ? null : _numbering.level(numId, 0);
      if (level != null) lists[numId!] = level.isBullet ? WoListKind.bullet : WoListKind.number;
    }
  }

  // Notes the names of the styles that [block] refers to.
  void _nameStyles(XmlElement block, Map<String, String> names) {
    for (final XmlElement e in block.descendantElements) {
      final String? type = _fragmentStyles[e.name.local];
      if (type == null || !_isW(e, e.name.local)) continue;
      final String? id = _attrW(e, 'val');
      if (id == null) continue;
      final XmlElement? style = formats._styles['$type:$id'];
      final String? name = style == null ? null : _childValW(style, 'name');
      if (name != null) names['$type:$id'] = name;
    }
  }
}

// A copy of [element] as the root of a document of its own, so that its
// prefixes stay resolvable.
XmlElement _detached(XmlElement element, [XmlElement Function(XmlElement context, XmlElement object)? picture]) {
  final XmlDocument document = XmlDocument.parse('<w:x xmlns:w="$woNsW"/>');
  final XmlElement imported = _importW(document.rootElement, element, picture);
  document.rootElement.children.add(imported);
  return imported;
}

// Rebuilds [element] for a place under [context]: WordprocessingML
// elements and attributes with the prefix used there, `xml:space` kept,
// everything of other namespaces left out. [picture] gives what takes the
// place of drawings and other objects.
XmlElement _importW(XmlElement context, XmlElement element,
    [XmlElement Function(XmlElement context, XmlElement object)? picture]) {
  final XmlElement copy = _newW(context, element.name.local);
  for (final XmlAttribute attribute in element.attributes) {
    if (attribute.name.namespaceUri == woNsW) {
      copy.attributes.add(_newAttrW(context, attribute.name.local, attribute.value));
    } else if (attribute.name.qualified == 'xml:space') {
      copy.attributes.add(XmlAttribute(XmlName('xml:space'), attribute.value));
    } else if (attribute.name.local == 'id' && attribute.name.namespaceUri == woNsR && _isW(element, 'hyperlink')) {
      copy.attributes.add(_newAttrW(context, 'rid', attribute.value));
    }
  }
  for (final XmlNode child in element.children) {
    if (child is XmlElement) {
      if (picture != null &&
          (_isW(child, 'drawing') || _isW(child, 'pict') || _isW(child, 'object') || child.name.local == 'AlternateContent')) {
        copy.children.add(picture(context, child));
      } else if (child.name.namespaceUri == woNsW) {
        copy.children.add(_importW(context, child, picture));
      }
    } else if (child is XmlText || child is XmlCDATA) {
      copy.children.add(XmlText(child.value ?? ''));
    }
  }
  return copy;
}

// Keeps of a copied paragraph what a fragment holds (see [WoFragment]): of
// references those to [notes], and in a note ([inNote]) its number.
void _cleanFragmentParagraph(XmlElement p,
    {Map<(WoNoteKind, String), XmlElement> notes = const <(WoNoteKind, String), XmlElement>{}, bool inNote = false}) {
  bool isNote(XmlElement c) => inNote
      ? _isW(c, 'footnoteRef') || _isW(c, 'endnoteRef')
      : _referenceKind(c) != null && notes.containsKey((_referenceKind(c), _attrW(c, 'id') ?? ''));
  p.attributes.clear();
  final List<XmlNode> kept = <XmlNode>[];
  // page number fields stay fields
  final Set<XmlElement> fieldRuns = Set<XmlElement>.identity();
  final Set<XmlElement> simple = Set<XmlElement>.identity();
  for (final _OpenField f in _wholeFields(p)) {
    if (!_pageNumberFields.contains(f.name)) continue;
    if (identical(f.beginElement, f.endElement)) {
      simple.add(f.beginElement!);
    } else {
      fieldRuns.addAll(f.runs(p));
    }
  }
  void take(XmlElement parent, List<XmlNode> kept) {
    for (final XmlNode node in parent.children.toList()) {
      if (node is! XmlElement) continue;
      final String local = node.name.local;
      if (_isW(node, 'r')) {
        node.attributes.clear();
        node.children.removeWhere((XmlNode c) => c is! XmlElement || !_isW(c, c.name.local) ||
            (!_fragmentRunContent.contains(c.name.local) || _isW(c, 'drawing') && _attrW(c, 'image') == null) &&
                !isNote(c) &&
                !(fieldRuns.contains(node) && (_isW(c, 'fldChar') || _isW(c, 'instrText'))));
        final XmlElement? rPr = _childW(node, 'rPr');
        if (rPr != null) _removeChildrenW(rPr, 'rPrChange');
        if (node.childElements.any((XmlElement c) => !_isW(c, 'rPr'))) kept.add(node);
      } else if (simple.contains(node)) {
        kept.add(node);
      } else if (_isW(node, 'hyperlink')) {
        final String? url = _attrW(node, 'url');
        final String? anchor = _attrW(node, 'anchor');
        final List<XmlNode> content = <XmlNode>[];
        take(node, content);
        if (url == null && (anchor == null || _attrW(node, 'rid') != null) || url != null && !woIsSafeUrl(url)) {
          kept.addAll(content);
        } else if (content.isNotEmpty) {
          node.attributes.removeWhere((XmlAttribute a) => !const <String>{'url', 'anchor', 'tooltip'}.contains(a.name.local));
          node.children.clear();
          for (final XmlNode child in content) {
            child.parent?.children.remove(child);
            node.children.add(child);
          }
          kept.add(node);
        }
      } else if (_isW(node, local) && _fragmentUnwrapped.contains(local)) {
        take(node, kept);
      }
    }
  }

  final XmlElement? pPr = _childW(p, 'pPr');
  take(p, kept);
  p.children.clear();
  if (pPr != null) {
    _removeChildrenW(pPr, 'sectPr');
    _removeChildrenW(pPr, 'pPrChange');
    final XmlElement? markRPr = _childW(pPr, 'rPr');
    if (markRPr != null) {
      _removeChildrenW(markRPr, 'rPrChange');
      markRPr.children.removeWhere((XmlNode n) => _isW(n, 'ins') || _isW(n, 'del'));
    }
    p.children.add(pPr);
  }
  for (final XmlNode node in kept) {
    node.parent?.children.remove(node);
    p.children.add(node);
  }
}

extension on WoDocument {
  WoChange _insertFragment(WoInsertFragment edit) {
    final XmlElement target = edit.paragraph._element;
    _checkOffset(target, edit.offset);
    final WoFragment fragment = edit.fragment;
    final int n = fragment._blocks.length;
    final String? w14 = n > 1 ? _ensureW14(_rootOf(target) ?? _root) : null;
    final bool foreign = !identical(fragment._source, this);
    if (fragment._blocks.any((XmlElement b) => b.descendantElements.any((XmlElement e) => _isW(e, 'hyperlink')))) {
      _declare(_rootOf(target) ?? _root, woNsR, 'r');
    }
    final String part = _partOf(target);
    final Map<int, int> lists = <int, int>{};
    final Set<int> pictureIds = <int>{};
    // the notes that come with the text
    final Map<(WoNoteKind, String), String> noteIds = <(WoNoteKind, String), String>{};
    final List<WoChange> also = <WoChange>[];
    if (part == mainPart && !target.ancestors.any((XmlNode a) => _isW(a, 'txbxContent'))) {
      for (final MapEntry<(WoNoteKind, String), XmlElement> e in fragment._notes.entries) {
        final WoNoteKind kind = e.key.$1;
        final XmlElement root = _notesRoot(kind);
        final String notePart = _partOf(root);
        final XmlElement note = _importW(root, e.value);
        if (foreign) _adoptReferences(note, fragment, lists);
        if (note.descendantElements.any((XmlElement e) => _isW(e, 'hyperlink'))) _declare(root, woNsR, 'r');
        _placeLinks(note, notePart, foreign: foreign);
        _placePictures(note, fragment, notePart, (width: _widthFor(edit.paragraph), height: _sectionHeight(edit.paragraph)), pictureIds);
        final String noteW14 = _ensureW14(root);
        for (final XmlElement p in note.descendantElements) {
          if (!_isW(p, 'p')) continue;
          p.attributes.add(XmlAttribute(XmlName.parse('$noteW14:paraId', namespaceUri: woNsW14), newParaId()));
        }
        final (String id, WoChange added) = _addNote(edit, kind, note);
        noteIds[e.key] = id;
        also.add(added);
      }
    }
    return _record(edit, target, target, also: also, (List<XmlElement> working) {
      final XmlElement q = working.first;
      final List<XmlElement> pasted = <XmlElement>[
        for (final XmlElement p in fragment._blocks) _importW(q, p),
      ];
      if (fragment._notes.isNotEmpty) {
        for (final XmlElement p in pasted) {
          for (final XmlElement e in p.descendantElements.toList()) {
            final WoNoteKind? kind = _referenceKind(e);
            if (kind == null) continue;
            final String? id = noteIds[(kind, _attrW(e, 'id') ?? '')];
            if (id == null) {
              e.remove();
            } else {
              _setAttrW(e, 'id', id);
            }
          }
        }
      }
      if (foreign) {
        for (final XmlElement p in pasted) {
          _adoptReferences(p, fragment, lists);
        }
      }
      for (final XmlElement p in pasted) {
        _placeLinks(p, part, foreign: foreign);
      }
      if (fragment._images.isNotEmpty) {
        final ({int width, int height}) space = (width: _widthFor(edit.paragraph), height: _sectionHeight(edit.paragraph));
        for (final XmlElement p in pasted) {
          _placePictures(p, fragment, part, space, pictureIds);
        }
      }
      if (fragment._fit && pasted.any((XmlElement p) => _isW(p, 'tbl'))) {
        final int width = _widthFor(edit.paragraph);
        for (final XmlElement p in pasted) {
          if (_isW(p, 'tbl')) _fitTable(p, width);
        }
      }
      List<XmlNode> contentOf(XmlElement p) => <XmlNode>[
            for (final XmlNode node in p.children)
              if (!_isProperties(node)) node,
          ];
      if (n == 1) {
        final XmlElement tail = _newW(q, 'p');
        _splitContent(q, edit.offset, tail);
        final List<XmlNode> content = contentOf(pasted.first);
        for (final XmlNode node in content) {
          node.parent!.children.remove(node);
          q.children.add(node);
        }
        for (final XmlNode node in tail.children.toList()) {
          tail.children.remove(node);
          q.children.add(node);
        }
        _dropEmptyRuns(q);
        final int length = _textLength(content);
        _recorder?.insertRuns(_runsOf(content));
        return (working, (0, edit.offset), (0, edit.offset + length));
      }
      // split as Enter does: the rest of the paragraph, with its
      // properties (and section break), goes into the last paragraph
      final XmlElement second = _newW(q, 'p');
      final XmlElement? pPr = _childW(q, 'pPr');
      if (pPr != null) second.children.add(pPr.copy());
      _splitContent(q, edit.offset, second);
      // the first paragraph takes the copied paragraph mark (not if changes are
      // recorded: it would keep it when they are rejected)
      final bool keeps = _recorder != null && edit.offset > 0;
      if (!keeps) q.children.removeWhere((XmlNode node) => _isW(node, 'pPr'));
      final XmlElement? firstPPr = _childW(pasted.first, 'pPr');
      if (firstPPr != null && !keeps) {
        firstPPr.parent!.children.remove(firstPPr);
        q.children.insert(0, firstPPr);
      }
      final List<XmlNode> firstContent = contentOf(pasted.first);
      for (final XmlNode node in firstContent) {
        node.parent!.children.remove(node);
        q.children.add(node);
      }
      final List<XmlNode> lastContent = contentOf(pasted.last);
      int at = second.children.where(_isProperties).length;
      for (final XmlNode node in lastContent) {
        node.parent!.children.remove(node);
        second.children.insert(at++, node);
      }
      final List<XmlElement> result = <XmlElement>[q];
      for (int i = 1; i < n - 1; i++) {
        result.add(pasted[i]);
      }
      result.add(second);
      for (final XmlElement block in result.skip(1)) {
        for (final XmlElement p in <XmlElement>[block, ...block.descendantElements]) {
          if (!_isW(p, 'p')) continue;
          p.attributes.add(XmlAttribute(XmlName.parse('$w14:paraId', namespaceUri: woNsW14), newParaId()));
        }
      }
      final XmlElement container = q.parent! as XmlElement;
      container.children.insertAll(container.children.indexOf(q) + 1, result.skip(1));
      int paragraphs = 0;
      for (final XmlElement p in result) {
        if (!_isW(p, 'p')) continue;
        paragraphs++;
        _dropEmptyRuns(p);
      }
      final int length = _textLength(lastContent);
      if (_recorder case final _ChangeRecorder recorder) {
        recorder.insertMark(q);
        recorder.insertRuns(_runsOf(firstContent));
        for (final XmlElement block in result.sublist(1, result.length - 1)) {
          for (final XmlElement e in <XmlElement>[block, ...block.descendantElements].toList()) {
            if (_isW(e, 'tr')) recorder.insertRow(e);
            if (!_isW(e, 'p')) continue;
            if (identical(e, block)) recorder.insertMark(e);
            recorder.insertRuns(WoParagraph._runElements(e));
          }
        }
        recorder.insertRuns(_runsOf(lastContent));
      }
      return (result, (0, edit.offset), (paragraphs - 1, length));
    });
  }

  // The runs in the inline [nodes] that are still in a paragraph.
  static List<XmlElement> _runsOf(List<XmlNode> nodes) => <XmlElement>[
        for (final XmlNode node in nodes)
          if (node is XmlElement && node.parent != null)
            if (_isW(node, 'r')) node else ...WoParagraph._runElements(node),
      ];

  // Gives the links of a fragment in [block] a relationship of [part]; those
  // to a bookmark of another document become text.
  void _placeLinks(XmlElement block, String part, {required bool foreign}) {
    for (final XmlElement e in block.descendantElements.toList()) {
      if (!_isW(e, 'hyperlink')) continue;
      final String? url = _attrW(e, 'url');
      if (url == null && foreign) {
        final XmlElement parent = e.parent! as XmlElement;
        final int index = parent.children.indexOf(e);
        final List<XmlNode> content = e.children.toList();
        e.children.clear();
        parent.children.removeAt(index);
        parent.children.insertAll(index, content);
        for (final XmlNode run in content) {
          if (_isW(run, 'r')) _dropLinkStyle(run as XmlElement);
        }
        continue;
      }
      if (url != null) {
        _setAttrW(e, 'url', null);
        final String id = package.addRelationship(part, _relHyperlink, _encodedUrl(url), external: true);
        final String r = _declaredPrefix(package.xmlOf(part).rootElement, woNsR)!;
        e.attributes.add(XmlAttribute(XmlName.parse('$r:id', namespaceUri: woNsR), id));
      }
      _setAttrW(e, 'history', '1');
    }
  }

  // Makes [table] (and those in it) at most [width] twips wide.
  void _fitTable(XmlElement table, int width) {
    final _TableGrid grid = _TableGrid(table);
    final int total = grid.total;
    if (total > width && width > 0) {
      for (int c = 0; c < grid.widths.length; c++) {
        grid.widths[c] = max(1, grid.widths[c] * width ~/ total);
      }
      grid.write();
    }
    for (final _GridRow row in grid.rows) {
      for (final _GridCell cell in row.cells) {
        for (final XmlElement inner in _childrenW(cell.element, 'tbl')) {
          // less the usual cell margins
          _fitTable(inner, max(360, grid.widthOf(cell.start, cell.end) - 216));
        }
      }
    }
  }

  // Styles of another document are found by name or added; its lists
  // become new ones ([lists]: the new number of each).
  void _adoptReferences(XmlElement p, WoFragment fragment, Map<int, int> lists) {
    final Map<String, String> names = fragment._styleNames;
    for (final XmlElement e in p.descendantElements.toList()) {
      if (_isW(e, 'numPr')) {
        final int? numId = _int(_childValW(e, 'numId'));
        final WoListKind? kind = fragment._lists[numId];
        if (numId == null || kind == null) {
          e.parent!.children.remove(e);
        } else {
          _setAttrW(_childW(e, 'numId')!, 'val', '${lists[numId] ??= _defineList(kind)}');
        }
        continue;
      }
      final String? type = _fragmentStyles[e.name.local];
      if (type == null || !_isW(e, e.name.local)) continue;
      final String? name = names['$type:${_attrW(e, 'val')}'];
      final String? id = name == null
          ? null
          : type == 'table' && name.toLowerCase() == 'table grid'
              ? _tableGridStyle()
              : formats._styleIdByName(type, name) ??
                  (type == 'paragraph' && woBuiltInParagraphStyles.any((String s) => s.toLowerCase() == name.toLowerCase())
                      ? _addBuiltInStyle(name)
                      : type == 'character'
                          ? switch (name.toLowerCase()) {
                              'hyperlink' => _tocStyle('Hyperlink', type: 'character'),
                              'footnote reference' => _noteReferenceStyle(WoNoteKind.footnote),
                              'endnote reference' => _noteReferenceStyle(WoNoteKind.endnote),
                              _ => null,
                            }
                          : null);
      if (id == null) {
        e.parent!.children.remove(e);
      } else {
        _setAttrW(e, 'val', id);
      }
    }
  }
}

int _textLength(List<XmlNode> nodes) => nodes.fold<int>(0, (int sum, XmlNode node) => sum + _lengthOf(node));

// Removes runs without content, but keeps one in a paragraph (for the
// formatting of what is typed next).
void _dropEmptyRuns(XmlElement p) {
  final List<XmlElement> runs = <XmlElement>[
    for (final XmlNode node in p.children)
      if (_isW(node, 'r')) node as XmlElement,
  ];
  int left = runs.length;
  for (final XmlElement run in runs) {
    if (left <= 1) break;
    if (run.childElements.every(_isProperties)) {
      p.children.remove(run);
      left--;
    }
  }
}
