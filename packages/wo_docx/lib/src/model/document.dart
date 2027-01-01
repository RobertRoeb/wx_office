// The document: a view over the XML tree of the main document part.

part of '../../wo_docx.dart';

/// A .docx document.
///
/// The model is a thin view over the XML tree of `word/document.xml`: every
/// object ([WoParagraph], [WoRun], [WoTable], ...) wraps its XML element and
/// reads from and writes to it directly. Content the model does not know
/// (fields, drawings, bookmarks, revisions, extensions) simply stays where it
/// is in the tree and is saved unchanged. View objects are created on each
/// access and are equal when they wrap the same element.
///
/// Changes go through the setters of the model (and, later, through its
/// operations); they mark the main part as changed so that [save] writes it.
///
/// ```dart
/// final WoDocument document = WoDocument.read(bytes);
/// for (final WoParagraph paragraph in document.paragraphs) {
///   print('${paragraph.properties.styleId}: ${paragraph.text}');
/// }
/// document.paragraphs.first.runs.first.properties.bold = true;
/// final Uint8List saved = document.save();
/// ```
class WoDocument {
  WoDocument._(this.package, this.mainPart, XmlDocument xml, Random? random)
      : _root = xml.rootElement,
        _random = random ?? Random.secure() {
    if (!_isW(_root, 'document')) {
      throw WoDocxException('$mainPart has no w:document');
    }
    final XmlElement? body = _childW(_root, 'body');
    if (body == null) {
      throw WoDocxException('$mainPart has no w:body');
    }
    _body = body;
  }

  /// The document in [package] (its main document part). [random] is the
  /// source of new paragraph ids (for tests; by default a secure random
  /// generator, so that ids of documents edited at the same time by
  /// several people do not collide).
  factory WoDocument.fromPackage(WoDocxPackage package, {Random? random}) {
    final String main = package.mainDocumentPart;
    return WoDocument._(package, main, package.xmlOf(main), random);
  }

  /// Reads the document from the bytes of a .docx file. Throws a
  /// [WoDocxException] if they are no .docx file.
  factory WoDocument.read(List<int> bytes, {Random? random}) =>
      WoDocument.fromPackage(WoDocxPackage.read(bytes), random: random);

  /// A new, empty document: one empty paragraph on an A4 page with margins
  /// of one inch, with the styles, settings and theme of Word 2013 to 2021
  /// (Calibri 11 pt, 8 pt after a paragraph, compatibility mode 15). The
  /// paragraph has an id; the document is not [isModified].
  ///
  /// [bare]: the smallest package Word opens, with nothing but the text
  /// part; every program then uses its own defaults.
  factory WoDocument.blank({Random? random, bool bare = false}) {
    final Archive archive = Archive();
    void add(String name, String text) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(text)));
    const String declaration = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n';
    add(WoDocxPackage.contentTypesPart, '$declaration'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/>'
        '</Types>');
    add('_rels/.rels', '$declaration'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/>'
        '</Relationships>');
    add('word/document.xml', '$declaration'
        '<w:document xmlns:w="$woNsW" xmlns:r="$woNsR" xmlns:w14="$woNsW14" xmlns:mc="$woNsMc" mc:Ignorable="w14">'
        '<w:body><w:p/>'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/>'
        '<w:cols w:space="708"/></w:sectPr>'
        '</w:body></w:document>');
    final WoDocument document = WoDocument.read(ZipEncoder().encodeBytes(archive), random: random);
    if (!bare) {
      const String office = 'application/vnd.openxmlformats-officedocument';
      for (final (String part, String xml, String type, String relationship) in <(String, String, String, String)>[
        ('word/styles.xml', _blankStyles, '$office.wordprocessingml.styles+xml', woRelStyles),
        ('word/settings.xml', _blankSettings, '$office.wordprocessingml.settings+xml', woRelSettings),
        ('word/theme/theme1.xml', _blankTheme, '$office.theme+xml', woRelTheme),
      ]) {
        document.package.addPart(part, utf8.encode('$declaration$xml'), contentType: type);
        document.package.addRelationship(document.mainPart, relationship, part);
      }
    }
    document.ensureParaIds();
    document._modified = false;
    return document;
  }

  /// The package with all parts of the file.
  final WoDocxPackage package;

  /// The name of the main document part (`word/document.xml`).
  final String mainPart;

  final XmlElement _root;
  late final XmlElement _body;
  bool _modified = false;
  final Random _random;
  _WoParaIds? _paraIds;

  // Changes so far (for the labels of lists, which are kept until the
  // next change), the definitions of the numbering part and the labels.
  int _changes = 0;
  // image parts added by edits
  final Set<String> _addedImages = <String>{};
  // the root of the part that is being edited
  XmlElement? _editRoot;
  _WoNumbering? _numberingDefinitions;
  _WoNumbering get _numbering => _numberingDefinitions ??= _WoNumbering(this);
  Map<XmlElement, WoListLabel>? _labels;
  int _labelsAt = -1;

  /// The name of the person who edits the document, for the changes that are
  /// recorded (see [WoTracking]).
  String editorName = '';

  /// Gives the time of recorded changes (for tests).
  DateTime Function() clock = DateTime.now;

  // marks what the edit that is being applied does; null if changes are not
  // recorded
  _ChangeRecorder? _recorder;
  int? _nextRevisionId;

  // see [WoRevisionAuthors.revisionAuthorIndex]
  List<String>? _revisionAuthors;

  // The references to notes, kept in the same way.
  _WoNotes? _notes;
  int _notesAt = -1;

  // ---- Content ----

  /// The body: the blocks of the main text.
  WoBody get body => WoBody._(this, _body);

  /// The sections of the body, in order; at least one.
  ///
  /// A section ends with a paragraph whose properties hold section
  /// properties; the last section takes the section properties at the end of
  /// the body.
  List<WoSection> get sections {
    final List<WoSection> result = <WoSection>[];
    List<WoBlock> blocks = <WoBlock>[];
    for (final WoBlock block in body.blocks) {
      blocks.add(block);
      if (block is WoParagraph) {
        final XmlElement? pPr = _childW(block._element, 'pPr');
        final XmlElement? sectPr = pPr == null ? null : _childW(pPr, 'sectPr');
        if (sectPr != null) {
          result.add(WoSection._(WoSectionProperties._(this, sectPr), blocks));
          blocks = <WoBlock>[];
        }
      }
    }
    final XmlElement? last = _childW(_body, 'sectPr');
    result.add(WoSection._(WoSectionProperties._(this, last), blocks));
    return result;
  }

  /// The header or footer in [part] (a value of
  /// [WoSectionProperties.headerParts] or [WoSectionProperties.footerParts]),
  /// or null if the file does not have the part.
  WoHeaderFooter? headerFooter(String part) =>
      package.hasPart(part) ? WoHeaderFooter._(this, part, package.xmlOf(part).rootElement) : null;

  /// All paragraphs of the body in reading order, also those in tables and
  /// content controls.
  Iterable<WoParagraph> get paragraphs => body.paragraphs;

  /// The index in [sections] of the section [paragraph] is in (also a
  /// paragraph in a table; for one in a note that of its reference), or -1 if
  /// it is not in the body.
  int sectionIndexOf(WoParagraph paragraph) {
    if (!identical(_rootOf(paragraph._element), _root)) {
      final WoNote? note = noteOf(paragraph);
      return note == null ? -1 : referenceTo(note)?.section ?? -1;
    }
    int index = 0;
    for (final WoParagraph p in paragraphs) {
      if (p == paragraph) return index;
      if (identical(p._element.parent, _body)) {
        final XmlElement? pPr = _childW(p._element, 'pPr');
        if (pPr != null && _childW(pPr, 'sectPr') != null) index++;
      }
    }
    return -1;
  }

  /// The part [paragraph] is in: [mainPart], or that of a header, a footer
  /// or notes (see [storyParts]).
  String partOf(WoParagraph paragraph) => _partOf(paragraph._element);

  /// The effective formatting of paragraphs and runs (styles, theme fonts,
  /// document defaults and direct formatting). Read once and again after
  /// an edit has added styles ([WoSetParagraphStyle]); it does not follow
  /// other changes of the styles part.
  WoFormats get formats => _formats ??= WoFormats._(this);
  WoFormats? _formats;

  /// The label of [paragraph] if it is in a list (a numbered paragraph of
  /// the body, a header or a footer), else null. Every header and footer is
  /// counted for itself, and every text box. The numbers are counted over the whole body in
  /// reading order, as Word does: lists that share an abstract numbering
  /// continue each other's numbers, a list with a start override starts
  /// again where it is first used, and a level starts again after a higher
  /// level (see [WoListLevel.restart]).
  WoListLabel? listLabel(WoParagraph paragraph) {
    final XmlElement? box = _textBoxAround(paragraph._element.parent);
    return (box == null ? _listLabels() : _boxLabels(box))[paragraph._element];
  }

  // The labels in text boxes, and for which state of the document.
  final Map<XmlElement, Map<XmlElement, WoListLabel>> _boxLabelsOf = Map<XmlElement, Map<XmlElement, WoListLabel>>.identity();
  int _boxLabelsAt = -1;

  /// The text of the body: paragraphs separated by `\n` (see
  /// [WoParagraph.text]).
  String get text => paragraphs.map((WoParagraph p) => p.text).join('\n');

  // ---- Paragraph ids ----

  /// The parts that hold paragraphs: the main part, then headers, footers,
  /// footnotes, endnotes and comments, as far as the document has them.
  List<String> get storyParts {
    final List<String> result = <String>[mainPart];
    for (final WoRelationship rel in package.relationshipsOf(mainPart)) {
      if (!rel.isExternal &&
          woStoryRelationshipTypes.contains(rel.type) &&
          package.hasPart(rel.targetPart) &&
          !result.contains(rel.targetPart)) {
        result.add(rel.targetPart);
      }
    }
    return result;
  }

  /// Gives every paragraph and table row in all [storyParts] a `w14:paraId`
  /// that is valid ([woIsValidParaId]) and unique in the document, as Word
  /// does. Existing ids stay; of several equal ids the first (in the order
  /// of [storyParts] and of the document) stays and the others get new ones.
  /// Where ids are added, the w14 namespace is declared on the part and
  /// listed in `mc:Ignorable`. Returns the number of ids given.
  ///
  /// [save] calls it for a changed document. `w14:textId` is not touched.
  int ensureParaIds() {
    final _WoParaIds ids = _WoParaIds(_random);
    final Map<String, List<XmlElement>> elements = <String, List<XmlElement>>{};
    for (final String part in storyParts) {
      elements[part] = _paraIdElements(package.xmlOf(part).rootElement).toList();
    }
    // first all ids that stay, so that new ones cannot collide with later ones
    final Set<XmlElement> keep = <XmlElement>{};
    for (final List<XmlElement> list in elements.values) {
      for (final XmlElement element in list) {
        final String? id = _attribute(element, 'paraId', woNsW14)?.value;
        if (id != null && woIsValidParaId(id) && ids.used.add(id)) {
          keep.add(element);
        }
      }
    }
    int given = 0;
    for (final MapEntry<String, List<XmlElement>> entry in elements.entries) {
      String? prefix;
      for (final XmlElement element in entry.value) {
        if (keep.contains(element)) {
          continue;
        }
        final XmlElement root = package.xmlOf(entry.key).rootElement;
        prefix ??= _ensureW14(root);
        final String id = ids.next();
        final XmlAttribute? existing = _attribute(element, 'paraId', woNsW14);
        if (existing != null) {
          existing.value = id;
        } else {
          element.attributes.add(XmlAttribute(XmlName.parse('$prefix:paraId', namespaceUri: woNsW14), id));
        }
        given++;
      }
      if (prefix != null) {
        package.markXmlChanged(entry.key);
      }
    }
    _paraIds = ids;
    if (given > 0) {
      _modified = true;
    }
    return given;
  }

  /// A new paragraph id that is used nowhere in the document, for a new
  /// paragraph or table row; it counts as used from now on.
  String newParaId() {
    _WoParaIds? ids = _paraIds;
    if (ids == null) {
      // the ids in use, without giving the paragraphs without one an id:
      // that is left to [save], so that only edited paragraphs change
      ids = _WoParaIds(_random);
      for (final String part in storyParts) {
        for (final XmlElement element in _paraIdElements(package.xmlOf(part).rootElement)) {
          final String? id = _attribute(element, 'paraId', woNsW14)?.value;
          if (id != null) ids.used.add(id);
        }
      }
      _paraIds = ids;
    }
    return ids.next();
  }

  // ---- Editing ----

  /// Applies [edit] (see [WoEdit]) and returns the change, which can be
  /// undone and done again. Throws a [WoDocxException] for an offset
  /// outside its paragraph, text that cannot be run text, or a deletion
  /// across containers; nothing is changed then.
  WoChange apply(WoEdit edit) {
    _recorder = isTracking ? _ChangeRecorder(this) : null;
    final WoChange change;
    try {
      change = _apply(edit);
    } finally {
      _recorder = null;
    }
    _dropNotes(change);
    _dropComments(change);
    _updateFallback(change);
    return change;
  }

  // ---- Saving ----

  /// Whether the document was changed since reading.
  bool get isModified => _modified;

  /// The document as the bytes of a .docx file. Parts and XML that were not
  /// changed are written as they were read. A changed document first gets
  /// its missing paragraph ids ([ensureParaIds]).
  Uint8List save() {
    if (_modified) {
      ensureParaIds();
    }
    return package.save(omit: _unusedImages());
  }

  // Notes a change of the XML around [node] (in the main part, a header or
  // footer, the notes, the comments, the settings).
  void _changed(XmlNode node) {
    _changes++;
    _modified = true;
    // (a paragraph stays the same one when text in its shapes is edited)
    for (XmlNode? n = node; n is XmlElement; n = n.parent) {
      if (_isW(n, 'p')) _contentVersions[n] = (_contentVersions[n] ?? 0) + 1;
    }
    final String part = _partOf(node);
    package.markXmlChanged(part);
    if (part == package.settingsPart) _formats = null;
  }

  final Expando<int> _contentVersions = Expando<int>();

  // The part whose tree [node] is in; the main part if it is in none.
  String _partOf(XmlNode node) {
    final XmlElement? root = _rootOf(node);
    if (root == null || identical(root, _root)) return mainPart;
    final String? extended = package.partOfType(mainPart, _relCommentsExtended);
    for (final String part in <String>[...storyParts, ?package.settingsPart, ?extended]) {
      if (package.isXmlParsed(part) && identical(package.xmlOf(part).rootElement, root)) return part;
    }
    return mainPart;
  }
}

/// A section of the document: its properties and its blocks.
class WoSection {
  WoSection._(this.properties, this.blocks);

  /// Page size, margins, columns, headers and footers of the section.
  final WoSectionProperties properties;

  /// The top level blocks of the section.
  final List<WoBlock> blocks;
}

/// The properties of a section (`w:sectPr`), in twips. A value is null if
/// it is not given in the file (Word then uses its defaults).
class WoSectionProperties {
  WoSectionProperties._(this.document, this._element);

  /// The document.
  final WoDocument document;

  final XmlElement? _element;

  XmlElement? _child(String local) => _element == null ? null : _childW(_element, local);

  /// The width of the page (`w:pgSz/@w:w`).
  int? get pageWidth => _int(_attrW(_child('pgSz'), 'w'));

  /// The height of the page (`w:pgSz/@w:h`).
  int? get pageHeight => _int(_attrW(_child('pgSz'), 'h'));

  /// Whether the page is in landscape orientation (`w:pgSz/@w:orient`).
  bool get isLandscape => _attrW(_child('pgSz'), 'orient') == 'landscape';

  /// The top margin (`w:pgMar/@w:top`; negative: text may not push it).
  int? get marginTop => _int(_attrW(_child('pgMar'), 'top'));

  /// The bottom margin.
  int? get marginBottom => _int(_attrW(_child('pgMar'), 'bottom'));

  /// The left margin.
  int? get marginLeft => _int(_attrW(_child('pgMar'), 'left'));

  /// The right margin.
  int? get marginRight => _int(_attrW(_child('pgMar'), 'right'));

  /// The distance of the header from the top edge.
  int? get headerDistance => _int(_attrW(_child('pgMar'), 'header'));

  /// The distance of the footer from the bottom edge.
  int? get footerDistance => _int(_attrW(_child('pgMar'), 'footer'));

  /// How the section starts (`w:type`): `nextPage` (the default),
  /// `continuous`, `evenPage`, `oddPage` or `nextColumn`.
  String get startType => _attrW(_child('type'), 'val') ?? 'nextPage';

  /// The number of text columns (`w:cols/@w:num`), 1 if not given.
  int get columns {
    final XmlElement? cols = _child('cols');
    if (cols == null) return 1;
    if (!_equalColumns(cols)) return _childrenW(cols, 'col').length;
    return max(1, _int(_attrW(cols, 'num')) ?? 1);
  }

  // Columns of the same width; else every one has a w:col.
  static bool _equalColumns(XmlElement cols) =>
      !const <String>{'0', 'false', 'off'}.contains(_attrW(cols, 'equalWidth')) || _childrenW(cols, 'col').isEmpty;

  /// Whether there is a line between the columns (`w:cols/@w:sep`).
  bool get columnSeparator => const <String>{'1', 'true', 'on'}.contains(_attrW(_child('cols'), 'sep'));

  /// Where the columns are in a text area of [textWidth]: their left edges
  /// (from that of the text area) and widths.
  List<({int x, int width})> columnsIn(int textWidth) {
    final XmlElement? cols = _child('cols');
    final int count = columns;
    if (cols == null || count == 1 && _equalColumns(cols)) return <({int x, int width})>[(x: 0, width: textWidth)];
    if (_equalColumns(cols)) {
      final int space = _int(_attrW(cols, 'space')) ?? 720;
      final int all = max(count, textWidth - space * (count - 1));
      return <({int x, int width})>[
        for (int i = 0; i < count; i++) (x: all * i ~/ count + space * i, width: all ~/ count),
      ];
    }
    final List<({int x, int width})> result = <({int x, int width})>[];
    int x = 0;
    for (final XmlElement col in _childrenW(cols, 'col')) {
      final int width = max(1, _int(_attrW(col, 'w')) ?? 0);
      result.add((x: x, width: width));
      x += width + (_int(_attrW(col, 'space')) ?? 0);
    }
    return result;
  }

  /// Whether the first page of the section has its own header and footer
  /// (`w:titlePg`), those of the type `first`.
  bool get titlePage {
    final XmlElement? element = _child('titlePg');
    return element != null && _onOff(element);
  }

  /// The number of the first page of the section (`w:pgNumType/@w:start`),
  /// or null if the numbers of the section before go on.
  int? get pageNumberStart => _int(_attrW(_child('pgNumType'), 'start'));

  /// The format of the page numbers (`w:pgNumType/@w:fmt`, e.g.
  /// `lowerRoman`), null for decimal. It counts for this section only.
  String? get pageNumberFormat => _attrW(_child('pgNumType'), 'fmt');

  /// The parts with the headers of the section, by type: `default` (all
  /// pages without one of the other types), `first` (the first page, with
  /// [titlePage]) and `even` (even pages, with
  /// [WoFormats.evenAndOddHeaders]). A type not given is that of the section
  /// before; if there is none either, the page has no header.
  Map<String, String> get headerParts => _references('headerReference');

  /// The parts with the footers of the section, by type as in [headerParts].
  Map<String, String> get footerParts => _references('footerReference');

  Map<String, String> _references(String local) {
    final Map<String, String> result = <String, String>{};
    final XmlElement? element = _element;
    if (element == null) {
      return result;
    }
    final List<WoRelationship> rels = document.package.relationshipsOf(document.mainPart);
    for (final XmlElement reference in _childrenW(element, local)) {
      final String? id = _attribute(reference, 'id', woNsR)?.value;
      for (final WoRelationship rel in rels) {
        if (rel.id == id && !rel.isExternal) {
          result[_attrW(reference, 'type') ?? 'default'] = rel.targetPart;
        }
      }
    }
    return result;
  }
}

/// Namespace of relationship ids in the XML of a part (`r:id`).
const String woNsR = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
