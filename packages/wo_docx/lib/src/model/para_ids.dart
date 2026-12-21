// Paragraph ids (w14:paraId) of all paragraphs and table rows in the story
// parts of a document.

part of '../../wo_docx.dart';

/// Namespace of markup compatibility (`mc:`), with `mc:Ignorable`.
const String woNsMc = 'http://schemas.openxmlformats.org/markup-compatibility/2006';

/// Relationship types of the parts besides the main part that hold
/// paragraphs (stories): headers, footers, footnotes, endnotes, comments.
const List<String> woStoryRelationshipTypes = <String>[
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/header',
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer',
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes',
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/endnotes',
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments',
];

/// The ids in use and the source of new ones.
class _WoParaIds {
  _WoParaIds(this.random);

  final Random random;
  final Set<String> used = <String>{};

  /// A new id that is not in use, and marks it as used.
  String next() {
    while (true) {
      // 1 .. 0x7FFFFFFF: below 0x80000000 as [MS-DOCX] requires, not 0
      final int value = random.nextInt(0x7fffffff) + 1;
      final String id = value.toRadixString(16).toUpperCase().padLeft(8, '0');
      if (used.add(id)) {
        return id;
      }
    }
  }
}

/// Whether [element] is a paragraph or a table row, the elements that carry
/// `w14:paraId`.
bool _carriesParaId(XmlElement element) => _isW(element, 'p') || _isW(element, 'tr');

/// The paragraphs and table rows of [root] in document order, without
/// those in `mc:Fallback` (the alternative of an `mc:AlternateContent` for
/// older readers, which repeats the content of its choice).
Iterable<XmlElement> _paraIdElements(XmlElement root) sync* {
  for (final XmlElement child in root.childElements) {
    if (child.name.local == 'Fallback' && child.name.namespaceUri == woNsMc) {
      continue;
    }
    if (_carriesParaId(child)) {
      yield child;
    }
    yield* _paraIdElements(child);
  }
}

/// The prefix that [root] declares for [uri], or null.
String? _declaredPrefix(XmlElement root, String uri) {
  for (final XmlAttribute attribute in root.attributes) {
    if (attribute.name.prefix == 'xmlns' && attribute.value == uri) {
      return attribute.name.local;
    }
  }
  return null;
}

/// Declares [uri] on [root] (with [preferred] or, if that prefix is taken,
/// a numbered variant) unless it is declared there; returns the prefix.
String _declare(XmlElement root, String uri, String preferred) {
  final String? existing = _declaredPrefix(root, uri);
  if (existing != null) {
    return existing;
  }
  final Set<String> taken = <String>{
    for (final XmlAttribute a in root.attributes)
      if (a.name.prefix == 'xmlns') a.name.local,
  };
  String prefix = preferred;
  for (int i = 2; taken.contains(prefix); i++) {
    prefix = '$preferred$i';
  }
  root.attributes.add(XmlAttribute(XmlName.parse('xmlns:$prefix'), uri));
  return prefix;
}

/// Makes sure that the root of a part declares the w14 namespace, and that
/// readers that do not know it may ignore it (`mc:Ignorable`), as Word
/// requires for `w14:paraId`. Returns the w14 prefix.
String _ensureW14(XmlElement root) {
  final String w14 = _declare(root, woNsW14, 'w14');
  final String mc = _declare(root, woNsMc, 'mc');
  final XmlAttribute? ignorable = _attribute(root, 'Ignorable', woNsMc);
  if (ignorable == null) {
    root.attributes.add(XmlAttribute(XmlName.parse('$mc:Ignorable', namespaceUri: woNsMc), w14));
  } else if (!ignorable.value.split(RegExp(r'\s+')).contains(w14)) {
    ignorable.value = ignorable.value.trim().isEmpty ? w14 : '${ignorable.value.trim()} $w14';
  }
  return w14;
}
