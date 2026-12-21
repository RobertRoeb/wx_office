// XML parts of the package: parsed when first needed, written again only
// when changed.

part of '../wo_docx.dart';

/// Relationship type of the styles part (`word/styles.xml`).
const String woRelStyles = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles';

/// Relationship type of the numbering part (`word/numbering.xml`).
const String woRelNumbering = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering';

/// Relationship type of the settings part (`word/settings.xml`).
const String woRelSettings = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings';

/// A parsed XML part and how its bytes started.
class _WoXmlPart {
  _WoXmlPart(this.document, {required this.bom});

  final XmlDocument document;

  /// Whether the bytes started with a UTF-8 byte order mark; written again
  /// so.
  final bool bom;

  bool changed = false;

  static const List<int> _utf8Bom = <int>[0xef, 0xbb, 0xbf];

  static _WoXmlPart parse(Uint8List bytes, String name) {
    if (bytes.length >= 2 &&
        ((bytes[0] == 0xff && bytes[1] == 0xfe) || (bytes[0] == 0xfe && bytes[1] == 0xff))) {
      throw WoDocxException('$name is UTF-16, only UTF-8 is supported');
    }
    final bool bom = bytes.length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf;
    final Uint8List text = bom ? Uint8List.sublistView(bytes, 3) : bytes;
    return _WoXmlPart(_parseXml(text, name), bom: bom);
  }

  Uint8List encode() {
    final List<int> text = utf8.encode(document.toXmlString());
    return Uint8List.fromList(bom ? <int>[..._utf8Bom, ...text] : text);
  }
}
