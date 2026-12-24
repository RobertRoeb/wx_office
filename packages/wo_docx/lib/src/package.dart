// The package of a .docx file: the ZIP entries (parts), their content
// types and relationships (Open Packaging Conventions, ECMA-376 part 2).

part of '../wo_docx.dart';

/// An error in the structure of a .docx file.
class WoDocxException implements Exception {
  /// Creates the exception with [message].
  const WoDocxException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => 'WoDocxException: $message';
}

/// Relationship type of the main document part (`word/document.xml`).
const String woRelOfficeDocument =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument';

// The namespace of relationship parts.
const String _nsRelationships = 'http://schemas.openxmlformats.org/package/2006/relationships';

/// The ZIP package of a .docx file.
///
/// Every entry is kept as it was read: its bytes, its position in the
/// archive, its compression and time. Writing ([save]) gives the entries
/// back in the same order; an entry that was not replaced with [setBytes]
/// has the same bytes as before. Content types and relationships are read
/// from `[Content_Types].xml` and the `.rels` parts.
///
/// Part names are the names of the ZIP entries, without a leading `/`
/// (`word/document.xml`).
///
/// ```dart
/// final WoDocxPackage package = WoDocxPackage.read(bytes);
/// final String main = package.mainDocumentPart;            // word/document.xml
/// final Uint8List xml = package.bytesOf(main)!;
/// final Uint8List saved = package.save();
/// ```
class WoDocxPackage {
  WoDocxPackage._(this._entries) {
    for (final _WoZipEntry entry in _entries) {
      _byName[entry.name] = entry;
    }
    final Uint8List? types = bytesOf(contentTypesPart);
    if (types == null) {
      throw const WoDocxException('[Content_Types].xml is missing');
    }
    _contentTypes = WoContentTypes._parse(types);
  }

  /// Reads the package from the bytes of a .docx file. Throws a
  /// [WoDocxException] if they are not a ZIP archive with content types.
  factory WoDocxPackage.read(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object catch (e) {
      throw WoDocxException('not a ZIP archive: $e');
    }
    final List<_WoZipEntry> entries = <_WoZipEntry>[
      for (final ArchiveFile file in archive.files) _WoZipEntry._fromArchive(file),
    ];
    return WoDocxPackage._(entries);
  }

  /// The name of the part with the content types.
  static const String contentTypesPart = '[Content_Types].xml';

  final List<_WoZipEntry> _entries;
  final Map<String, _WoZipEntry> _byName = <String, _WoZipEntry>{};
  late final WoContentTypes _contentTypes;
  final Map<String, List<WoRelationship>> _relationships = <String, List<WoRelationship>>{};
  final Map<String, _WoXmlPart> _xmlParts = <String, _WoXmlPart>{};

  // ---- Parts ----

  /// The names of all parts (files) in the order of the archive.
  List<String> get partNames => <String>[
        for (final _WoZipEntry entry in _entries)
          if (!entry.isDirectory) entry.name,
      ];

  /// Whether the package has the part [name].
  bool hasPart(String name) => _byName[name]?.isDirectory == false;

  /// The bytes of the part [name], or null if there is no such part. For
  /// an XML part changed with [markXmlChanged], the bytes as they will be
  /// saved.
  Uint8List? bytesOf(String name) {
    final _WoZipEntry? entry = _byName[name];
    if (entry == null || entry.isDirectory) {
      return null;
    }
    final _WoXmlPart? xml = _xmlParts[name];
    return (xml != null && xml.changed) ? xml.encode() : entry.bytes;
  }

  /// Replaces the bytes of the existing part [name]. Everything else about
  /// the entry (position, compression, time) stays. A tree returned by
  /// [xmlOf] for this part is no longer used.
  void setBytes(String name, List<int> bytes) {
    final _WoZipEntry entry = _entry(name);
    entry.bytes = Uint8List.fromList(bytes);
    entry._changed = true;
    _xmlParts.remove(name);
    if (name.endsWith('.rels')) {
      _relationships.clear();
    }
  }

  /// Adds the new part [name] (without a leading `/`) with [bytes] at the
  /// end of the archive, with an override for [contentType] in
  /// `[Content_Types].xml` unless the default for its extension is that
  /// type already. Throws a [WoDocxException] if the part exists.
  void addPart(String name, List<int> bytes, {required String contentType}) {
    if (_byName.containsKey(name)) {
      throw WoDocxException('the part $name exists already');
    }
    final _WoZipEntry entry = _WoZipEntry._added(name, Uint8List.fromList(bytes), _entry(contentTypesPart));
    _entries.add(entry);
    _byName[name] = entry;
    if (_contentTypes.of(name) != contentType) {
      final XmlElement types = xmlOf(contentTypesPart).rootElement;
      types.children.add(XmlElement(XmlName('Override'), <XmlAttribute>[
        XmlAttribute(XmlName('PartName'), '/$name'),
        XmlAttribute(XmlName('ContentType'), contentType),
      ]));
      markXmlChanged(contentTypesPart);
      _contentTypes._overrides[name.toLowerCase()] = contentType;
    }
  }

  /// Adds a relationship of [type] from the part [source] to the part
  /// [target] and returns its id (`rId…`, one not taken). The relationships
  /// part is made if there is none. With [external] the target is an address
  /// outside of the package; one that is there already is used again.
  String addRelationship(String source, String type, String target, {bool external = false}) {
    if (external) {
      for (final WoRelationship r in relationshipsOf(source)) {
        if (r.isExternal && r.type == type && r.target == target) return r.id;
      }
    }
    final String relsName = woRelationshipsPartOf(source);
    if (!hasPart(relsName)) {
      addPart(
          relsName,
          utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
              '<Relationships xmlns="$_nsRelationships"/>'),
          contentType: 'application/vnd.openxmlformats-package.relationships+xml');
    }
    final XmlElement root = xmlOf(relsName).rootElement;
    final Set<String> ids = <String>{
      for (final XmlElement r in root.childElements) ?r.getAttribute('Id'),
    };
    int n = ids.length + 1;
    while (ids.contains('rId$n')) {
      n++;
    }
    // relative to the folder of the source where it is inside it
    final int slash = source.lastIndexOf('/');
    final String folder = slash < 0 ? '' : source.substring(0, slash + 1);
    final String relative = external
        ? target
        : target.startsWith(folder) ? target.substring(folder.length) : '/$target';
    root.children.add(XmlElement(XmlName('Relationship'), <XmlAttribute>[
      XmlAttribute(XmlName('Id'), 'rId$n'),
      XmlAttribute(XmlName('Type'), type),
      XmlAttribute(XmlName('Target'), relative),
      if (external) XmlAttribute(XmlName('TargetMode'), 'External'),
    ]));
    markXmlChanged(relsName);
    _relationships.remove(source);
    return 'rId$n';
  }

  /// Whether the part [name] was changed since reading, with [setBytes] or
  /// [markXmlChanged].
  bool isChanged(String name) => (_byName[name]?.changed ?? false) || (_xmlParts[name]?.changed ?? false);

  // ---- XML parts ----

  /// The XML tree of the part [name], parsed when first asked for and then
  /// kept: every call returns the same [XmlDocument]. Changes to the tree
  /// are saved only after [markXmlChanged]; a part that is only read is
  /// saved with its original bytes. Throws a [WoDocxException] if there is
  /// no such part or it is not UTF-8 XML.
  XmlDocument xmlOf(String name) {
    final _WoXmlPart? cached = _xmlParts[name];
    if (cached != null) {
      return cached.document;
    }
    final _WoXmlPart part = _WoXmlPart.parse(_entry(name).bytes, name);
    _xmlParts[name] = part;
    return part.document;
  }

  /// Whether the tree of the part [name] was already parsed by [xmlOf].
  bool isXmlParsed(String name) => _xmlParts.containsKey(name);

  /// Marks the tree of the XML part [name] (from [xmlOf]) as changed: [save]
  /// writes it again. A UTF-8 byte order mark at the start of the part is
  /// kept. The written XML is equal to the tree, not to the original bytes
  /// (`<a />` becomes `<a/>`).
  void markXmlChanged(String name) {
    final _WoXmlPart? part = _xmlParts[name];
    if (part == null) {
      throw WoDocxException('$name was not read with xmlOf');
    }
    part.changed = true;
    if (name.endsWith('.rels')) {
      _relationships.clear();
    }
  }

  _WoZipEntry _entry(String name) {
    final _WoZipEntry? entry = _byName[name];
    if (entry == null || entry.isDirectory) {
      throw WoDocxException('no part $name');
    }
    return entry;
  }

  // ---- Content types and relationships ----

  /// The content types of the parts.
  WoContentTypes get contentTypes => _contentTypes;

  /// The content type of the part [name], or null if none is declared.
  String? contentTypeOf(String name) => _contentTypes.of(name);

  /// The relationships of the part [source]; with an empty [source] the
  /// relationships of the package itself (`_rels/.rels`). Empty if the part
  /// has none.
  List<WoRelationship> relationshipsOf(String source) {
    return _relationships.putIfAbsent(source, () {
      final Uint8List? bytes = bytesOf(woRelationshipsPartOf(source));
      return bytes == null ? <WoRelationship>[] : WoRelationship._parseAll(bytes, source);
    });
  }

  /// The part that the first internal relationship of [type] of the part
  /// [source] points to, if it exists in the package; otherwise null.
  String? partOfType(String source, String type) {
    for (final WoRelationship rel in relationshipsOf(source)) {
      if (rel.type == type && !rel.isExternal && hasPart(rel.targetPart)) {
        return rel.targetPart;
      }
    }
    return null;
  }

  /// The name of the main document part (usually `word/document.xml`), from
  /// the relationship of type [woRelOfficeDocument] of the package.
  String get mainDocumentPart {
    final String? part = partOfType('', woRelOfficeDocument);
    if (part == null) {
      throw const WoDocxException('no main document part (officeDocument relationship)');
    }
    return part;
  }

  /// The styles part of the main document (`word/styles.xml`), or null.
  String? get stylesPart => partOfType(mainDocumentPart, woRelStyles);

  /// The numbering part of the main document (`word/numbering.xml`), or
  /// null if the document has no lists.
  String? get numberingPart => partOfType(mainDocumentPart, woRelNumbering);

  /// The settings part of the main document (`word/settings.xml`), or null.
  String? get settingsPart => partOfType(mainDocumentPart, woRelSettings);

  // ---- Writing ----

  /// The package as the bytes of a .docx file: all entries in their order,
  /// unchanged entries with the same bytes as when read, XML parts marked
  /// with [markXmlChanged] written from their trees. The parts [omit] are
  /// left out, with their content types and the relationships to them; they
  /// stay in this package.
  Uint8List save({Set<String> omit = const <String>{}}) {
    final Archive archive = Archive();
    for (final _WoZipEntry entry in _entries) {
      if (omit.contains(entry.name)) continue;
      if (omit.isNotEmpty && (entry.name == contentTypesPart || entry.name.endsWith('.rels'))) {
        final Uint8List? without = _without(entry.name, omit);
        if (without != null) {
          archive.addFile(entry._toArchive(without));
          continue;
        }
      }
      final _WoXmlPart? xml = _xmlParts[entry.name];
      archive.addFile(entry._toArchive(xml != null && xml.changed ? xml.encode() : entry.bytes));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  // The content types or relationships [name] without the parts [omit]; null
  // if they do not mention them.
  Uint8List? _without(String name, Set<String> omit) {
    final XmlDocument document = _parseXml(bytesOf(name)!, name);
    // word/_rels/document.xml.rels -> word/document.xml
    final String source = name.replaceFirst('_rels/', '').replaceFirst(RegExp(r'\.rels$'), '');
    final int before = document.rootElement.children.length;
    document.rootElement.children.removeWhere((XmlNode node) {
      if (node is! XmlElement || node.getAttribute('TargetMode') == 'External') return false;
      final String? target = node.getAttribute('Target');
      final String? part = node.getAttribute('PartName');
      return part != null && omit.contains(woResolvePartName('', part)) ||
          target != null && omit.contains(woResolvePartName(source, target));
    });
    return document.rootElement.children.length == before ? null : utf8.encode(document.toXmlString());
  }
}

/// The name of the part with the relationships of the part [source]
/// (`word/document.xml` → `word/_rels/document.xml.rels`); for an empty
/// [source] the relationships of the package (`_rels/.rels`).
String woRelationshipsPartOf(String source) {
  final int slash = source.lastIndexOf('/');
  final String dir = slash < 0 ? '' : source.substring(0, slash + 1);
  final String file = source.substring(slash + 1);
  return '${dir}_rels/$file.rels';
}

/// Resolves [target], a URI of a relationship of the part [source], to a
/// part name: relative to the folder of [source], or from the root if it
/// starts with `/`. `..` and `.` are resolved, `%20` & co. decoded.
String woResolvePartName(String source, String target) {
  final List<String> parts = <String>[];
  if (!target.startsWith('/')) {
    final int slash = source.lastIndexOf('/');
    if (slash > 0) {
      parts.addAll(source.substring(0, slash).split('/'));
    }
  }
  for (final String segment in target.split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(Uri.decodeComponent(segment));
  }
  return parts.join('/');
}

/// An entry of the ZIP archive as read.
class _WoZipEntry {
  _WoZipEntry._fromArchive(ArchiveFile file)
      : name = file.name,
        isDirectory = !file.isFile,
        bytes = file.isFile ? Uint8List.fromList(file.content) : Uint8List(0),
        _mode = file.mode,
        _lastModTime = file.lastModTime,
        _compression = file.compression;

  // A new part: mode, time and compression as those of [like].
  _WoZipEntry._added(this.name, this.bytes, _WoZipEntry like)
      : isDirectory = false,
        _changed = true,
        _mode = like._mode,
        _lastModTime = like._lastModTime,
        _compression = like._compression;

  final String name;
  final bool isDirectory;
  Uint8List bytes;
  bool get changed => _changed;
  bool _changed = false;
  final int _mode;
  final int _lastModTime;
  final CompressionType? _compression;

  ArchiveFile _toArchive(Uint8List content) {
    final ArchiveFile file = isDirectory ? ArchiveFile.directory(name) : ArchiveFile.bytes(name, content);
    file.mode = _mode;
    file.lastModTime = _lastModTime;
    file.compression = _compression;
    return file;
  }
}
