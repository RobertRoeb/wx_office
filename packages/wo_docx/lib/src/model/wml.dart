// Helpers for WordprocessingML elements: matching by namespace URI (Word
// uses the prefixes w14 and wp14 for the same namespace), creating elements
// with the prefix of the document, and keeping the order of children that
// the schema requires.

part of '../../wo_docx.dart';

/// Namespace of WordprocessingML (`w:`).
const String woNsW = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

/// Namespace of the Word 2010 extensions (`w14:`, also written `wp14:`),
/// with `paraId` and `textId`.
const String woNsW14 = 'http://schemas.microsoft.com/office/word/2010/wordml';

/// Whether [node] is the element `w:[local]`.
bool _isW(XmlNode node, String local) =>
    node is XmlElement && node.name.local == local && node.name.namespaceUri == woNsW;

/// The first child element `w:[local]` of [parent].
XmlElement? _childW(XmlElement parent, String local) {
  for (final XmlNode node in parent.children) {
    if (_isW(node, local)) {
      return node as XmlElement;
    }
  }
  return null;
}

/// The child elements `w:[local]` of [parent].
Iterable<XmlElement> _childrenW(XmlElement parent, String local) =>
    parent.childElements.where((XmlElement e) => _isW(e, local));

/// The attribute [local] in the namespace [uri] of [element].
XmlAttribute? _attribute(XmlElement element, String local, [String uri = woNsW]) {
  for (final XmlAttribute attribute in element.attributes) {
    if (attribute.name.local == local && attribute.name.namespaceUri == uri) {
      return attribute;
    }
  }
  return null;
}

/// The value of the attribute `w:[local]` of [element].
String? _attrW(XmlElement? element, String local) =>
    element == null ? null : _attribute(element, local)?.value;

/// `w:val` of the child `w:[local]` of [parent].
String? _childValW(XmlElement? parent, String local) {
  if (parent == null) {
    return null;
  }
  return _attrW(_childW(parent, local), 'val');
}

/// An integer attribute value, or null.
int? _int(String? value) => value == null ? null : int.tryParse(value);

/// The root element of the tree [node] is in, null if it is not in a part
/// (a node just made or taken out).
XmlElement? _rootOf(XmlNode node) {
  XmlNode top = node;
  while (top.parent is XmlElement) {
    top = top.parent!;
  }
  return top is XmlElement && top.parent is XmlDocument ? top : null;
}

/// The prefix used for [uri] in the scope of [element] ('w'), or null if
/// it is the default namespace.
String? _prefixOf(XmlElement element, String uri) {
  XmlNode? node = element;
  while (node is XmlElement) {
    for (final XmlAttribute attribute in node.attributes) {
      if (attribute.value != uri) {
        continue;
      }
      if (attribute.name.prefix == 'xmlns') {
        return attribute.name.local;
      }
      if (attribute.name.qualified == 'xmlns') {
        return null;
      }
    }
    node = node.parent;
  }
  return 'w';
}

/// The qualified name of `w:[local]` in the scope of [context].
String _qualifiedW(XmlElement context, String local) {
  final String? prefix = _prefixOf(context, woNsW);
  return prefix == null ? local : '$prefix:$local';
}

/// A new element `w:[local]` for the scope of [context], with `w:val` if
/// [val] is given. The namespace URI is set on the new element and its
/// attribute: the xml package fixes it when a name is created and does not
/// look it up when the element is inserted later.
XmlElement _newW(XmlElement context, String local, {String? val}) {
  final XmlElement element = XmlElement.tag(_qualifiedW(context, local), namespaceUri: woNsW);
  if (val != null) {
    element.attributes.add(_newAttrW(context, 'val', val));
  }
  return element;
}

/// A new attribute `w:[local]` for the scope of [context].
XmlAttribute _newAttrW(XmlElement context, String local, String value) =>
    XmlAttribute(XmlName.parse(_qualifiedW(context, local), namespaceUri: woNsW), value);

/// Sets the attribute `w:[local]` of [element] to [value], or removes it
/// for null.
void _setAttrW(XmlElement element, String local, String? value) {
  final XmlAttribute? attribute = _attribute(element, local);
  if (value == null) {
    if (attribute != null) {
      element.attributes.remove(attribute);
    }
  } else if (attribute != null) {
    attribute.value = value;
  } else {
    element.attributes.add(_newAttrW(element, local, value));
  }
}

/// The child `w:[local]` of [parent], inserted at the place that [order]
/// (the local names of the schema sequence) gives it if missing.
XmlElement _ensureChildW(XmlElement parent, String local, List<String> order) {
  final XmlElement? existing = _childW(parent, local);
  if (existing != null) {
    return existing;
  }
  final XmlElement child = _newW(parent, local);
  _insertOrdered(parent, child, local, order);
  return child;
}

/// Inserts [child] (`w:[local]`) into [parent] before the first child that
/// comes after it in [order]. Children not in [order] (extensions of other
/// namespaces) are passed over; the new child goes before the first known
/// later child, or at the end.
void _insertOrdered(XmlElement parent, XmlElement child, String local, List<String> order) {
  final int rank = order.indexOf(local);
  assert(rank >= 0, 'w:$local is not in the order list');
  for (int i = 0; i < parent.children.length; i++) {
    final XmlNode node = parent.children[i];
    if (node is XmlElement && node.name.namespaceUri == woNsW) {
      final int other = order.indexOf(node.name.local);
      if (other > rank) {
        parent.children.insert(i, child);
        return;
      }
    }
  }
  parent.children.add(child);
}

/// Removes every child `w:[local]` of [parent].
void _removeChildrenW(XmlElement parent, String local) {
  parent.children.removeWhere((XmlNode node) => _isW(node, local));
}

/// Order of the children of `w:rPr` (CT_RPr, ECMA-376 part 1, 17.3.2.28).
const List<String> _rPrOrder = <String>[
  'rStyle', 'rFonts', 'b', 'bCs', 'i', 'iCs', 'caps', 'smallCaps', 'strike', 'dstrike', //
  'outline', 'shadow', 'emboss', 'imprint', 'noProof', 'snapToGrid', 'vanish', 'webHidden',
  'color', 'spacing', 'w', 'kern', 'position', 'sz', 'szCs', 'highlight', 'u', 'effect', 'bdr',
  'shd', 'fitText', 'vertAlign', 'rtl', 'cs', 'em', 'lang', 'eastAsianLayout', 'specVanish',
  'oMath', 'rPrChange',
];

/// Order of the children of `w:pPr` (CT_PPr, ECMA-376 part 1, 17.3.1.26).
const List<String> _pPrOrder = <String>[
  'pStyle', 'keepNext', 'keepLines', 'pageBreakBefore', 'framePr', 'widowControl', 'numPr', //
  'suppressLineNumbers', 'pBdr', 'shd', 'tabs', 'suppressAutoHyphens', 'kinsoku', 'wordWrap',
  'overflowPunct', 'topLinePunct', 'autoSpaceDE', 'autoSpaceDN', 'bidi', 'adjustRightInd',
  'snapToGrid', 'spacing', 'ind', 'contextualSpacing', 'mirrorIndents', 'suppressOverlap', 'jc',
  'textDirection', 'textAlignment', 'textboxTightWrap', 'outlineLvl', 'divId', 'cnfStyle', 'rPr',
  'sectPr', 'pPrChange',
];

/// Value of an on/off property (ST_OnOff): an element without `w:val` is on.
bool _onOff(XmlElement element) {
  final String? value = _attrW(element, 'val');
  return value == null || value == '1' || value == 'true' || value == 'on';
}
