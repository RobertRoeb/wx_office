// Comparing a written package with the one it was read from: the check of
// the lossless round trip.

part of '../wo_docx.dart';

/// Compares the package [written] with [original], the package it was read
/// from, and returns the differences as readable lines (empty: none).
///
/// Both must have the same parts in the same order. Parts named in
/// [changedXml] must be equal as XML: same elements, attributes, namespace
/// declarations and text, written by the xml package (so `<a />` equals
/// `<a/>`, and line ends between the declaration and the root do not count),
/// and have the same UTF-8 byte order mark. Every other part must have the
/// same bytes. Parts named in [changedXml] that are not XML (`.xml`, `.rels`)
/// are skipped.
///
/// ```dart
/// final WoDocxPackage original = WoDocxPackage.read(bytes);
/// final WoDocxPackage written = WoDocxPackage.read(edited.save());
/// final List<String> differences =
///     woComparePackages(original, written, changedXml: <String>{original.mainDocumentPart});
/// ```
List<String> woComparePackages(WoDocxPackage original, WoDocxPackage written, {Set<String> changedXml = const <String>{}}) {
  final List<String> result = <String>[];
  final List<String> before = original.partNames;
  final List<String> after = written.partNames;
  for (final String part in before) {
    if (!after.contains(part)) {
      result.add('missing part: $part');
    }
  }
  for (final String part in after) {
    if (!before.contains(part)) {
      result.add('new part: $part');
    }
  }
  final List<String> common = <String>[for (final String part in before) if (after.contains(part)) part];
  final List<String> commonAfter = <String>[for (final String part in after) if (before.contains(part)) part];
  for (int i = 0; i < common.length; i++) {
    if (common[i] != commonAfter[i]) {
      result.add('parts in another order from ${common[i]} on');
      break;
    }
  }
  for (final String part in common) {
    if (part.endsWith('/')) {
      continue;
    }
    final Uint8List a = original.bytesOf(part)!;
    final Uint8List b = written.bytesOf(part)!;
    if (changedXml.contains(part) && woIsXmlPartName(part)) {
      if (_hasBom(a) != _hasBom(b)) {
        result.add('$part: byte order mark ${_hasBom(a) ? 'lost' : 'added'}');
      }
      final String? difference = _xmlDifference(part, a, b);
      if (difference != null) {
        result.add(difference);
      }
    } else if (!_sameBytes(a, b)) {
      result.add('$part: other bytes (${a.length} before, ${b.length} after)');
    }
  }
  return result;
}

/// Whether [name] is a part that holds XML (`.xml` or `.rels`).
bool woIsXmlPartName(String name) {
  final String lower = name.toLowerCase();
  return lower.endsWith('.xml') || lower.endsWith('.rels');
}

bool _hasBom(Uint8List bytes) => bytes.length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf;

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

// The first difference of two XML parts as a line, or null if they are equal
// as XML.
String? _xmlDifference(String part, Uint8List a, Uint8List b) {
  final String canonicalA;
  final String canonicalB;
  try {
    canonicalA = _canonicalXml(_WoXmlPart.parse(a, part).document);
  } on Object catch (e) {
    return '$part: original does not parse ($e)';
  }
  try {
    canonicalB = _canonicalXml(_WoXmlPart.parse(b, part).document);
  } on Object catch (e) {
    return '$part: written part does not parse ($e)';
  }
  if (canonicalA == canonicalB) {
    return null;
  }
  int i = 0;
  while (i < canonicalA.length && i < canonicalB.length && canonicalA.codeUnitAt(i) == canonicalB.codeUnitAt(i)) {
    i++;
  }
  String around(String s) => s.substring(i < 40 ? 0 : i - 40, i + 40 > s.length ? s.length : i + 40);
  return '$part: XML differs at character $i:\n    before: ${around(canonicalA)}\n    after:  ${around(canonicalB)}';
}

// The XML as the xml package writes a freshly parsed tree, without the text
// between the nodes of the document level (line ends after the declaration).
String _canonicalXml(XmlDocument document) {
  final XmlDocument copy = XmlDocument.parse(document.toXmlString());
  copy.children.removeWhere((XmlNode node) => node is XmlText);
  return copy.toXmlString();
}
