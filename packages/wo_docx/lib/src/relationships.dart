// Relationships between parts (.rels parts).

part of '../wo_docx.dart';

/// A relationship of a part (or of the package) to another part or to an
/// external resource, from a `.rels` part.
class WoRelationship {
  /// Creates a relationship.
  const WoRelationship({
    required this.id,
    required this.type,
    required this.target,
    required this.targetPart,
    this.isExternal = false,
  });

  /// The id (`rId1`), referenced from the XML of the source part.
  final String id;

  /// The type, a URI such as [woRelOfficeDocument].
  final String type;

  /// The target as written in the `.rels` part.
  final String target;

  /// The part the relationship points to (`word/styles.xml`); for an
  /// external target the target itself.
  final String targetPart;

  /// Whether the target is outside the package (`TargetMode="External"`,
  /// e.g. a hyperlink).
  final bool isExternal;

  static List<WoRelationship> _parseAll(Uint8List bytes, String source) {
    final XmlDocument doc = _parseXml(bytes, woRelationshipsPartOf(source));
    final List<WoRelationship> result = <WoRelationship>[];
    for (final XmlElement element in doc.rootElement.childElements) {
      if (element.localName != 'Relationship') {
        continue;
      }
      final String? id = element.getAttribute('Id');
      final String? type = element.getAttribute('Type');
      final String? target = element.getAttribute('Target');
      if (id == null || type == null || target == null) {
        continue;
      }
      final bool external = element.getAttribute('TargetMode') == 'External';
      result.add(WoRelationship(
        id: id,
        type: type,
        target: target,
        targetPart: external ? target : woResolvePartName(source, target),
        isExternal: external,
      ));
    }
    return result;
  }
}
