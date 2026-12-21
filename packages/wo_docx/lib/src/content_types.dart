// The content types of the parts ([Content_Types].xml).

part of '../wo_docx.dart';

/// Content type of the main document of a .docx file.
const String woContentTypeDocument =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml';

/// The content types of a package, from `[Content_Types].xml`: defaults by
/// file extension and overrides by part name.
class WoContentTypes {
  WoContentTypes._parse(Uint8List bytes) {
    final XmlDocument doc = _parseXml(bytes, WoDocxPackage.contentTypesPart);
    for (final XmlElement element in doc.rootElement.childElements) {
      switch (element.localName) {
        case 'Default':
          final String? extension = element.getAttribute('Extension');
          final String? type = element.getAttribute('ContentType');
          if (extension != null && type != null) {
            _defaults[extension.toLowerCase()] = type;
          }
        case 'Override':
          final String? partName = element.getAttribute('PartName');
          final String? type = element.getAttribute('ContentType');
          if (partName != null && type != null) {
            _overrides[_withoutSlash(partName).toLowerCase()] = type;
          }
      }
    }
  }

  final Map<String, String> _defaults = <String, String>{};
  final Map<String, String> _overrides = <String, String>{};

  /// The content type of the part [name]: its override, or the default for
  /// its extension, or null. Part names compare without case, as in OPC.
  String? of(String name) {
    final String key = _withoutSlash(name).toLowerCase();
    final String? override = _overrides[key];
    if (override != null) {
      return override;
    }
    final int dot = key.lastIndexOf('.');
    return dot < 0 ? null : _defaults[key.substring(dot + 1)];
  }

  static String _withoutSlash(String name) => name.startsWith('/') ? name.substring(1) : name;
}

/// Parses the XML part [name]; a [WoDocxException] if it is not XML.
XmlDocument _parseXml(Uint8List bytes, String name) {
  try {
    return XmlDocument.parse(utf8.decode(bytes));
  } on Object catch (e) {
    throw WoDocxException('$name is not valid XML: $e');
  }
}
