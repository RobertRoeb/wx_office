// Paragraph styles: applying them, and Word's built-in styles where a
// document does not define them yet.

part of '../../wo_docx.dart';

/// The paragraph styles that [WoSetParagraphStyle] can add to a document
/// that does not define them yet, by name, with Word's definitions (Word
/// 2016 and later, the Office theme).
const List<String> woBuiltInParagraphStyles = <String>[
  'Normal', 'No Spacing', 'Heading 1', 'Heading 2', 'Heading 3', 'Heading 4', 'Heading 5', 'Heading 6', 'Title', 'Subtitle', 'Quote', //
  'Header', 'Footer', 'Footnote Text', 'Endnote Text', 'Annotation Text', 'Caption', 'TOC Heading', //
  'TOC 1', 'TOC 2', 'TOC 3', 'TOC 4', 'TOC 5', 'TOC 6', 'TOC 7', 'TOC 8', 'TOC 9',
];

/// Gives the paragraphs from [start] to [end] the paragraph style named
/// [name] (`w:name`, case ignored: "Heading 1" finds "heading 1"), as
/// Word's style gallery does.
///
/// A style the document does not define yet is added to the styles part
/// (made if there is none) with Word's built-in definition, if [name] is
/// one of [woBuiltInParagraphStyles]; otherwise the edit throws a
/// [WoDocxException]. The default paragraph style is applied by removing
/// `w:pStyle`. Direct formatting stays.
///
/// As [WoFormatParagraphs], the last paragraph is left out when [end] is
/// at its start. Undo restores the paragraphs; a style added stays in the
/// styles part, unused (harmless).
///
/// ```dart
/// document.apply(WoSetParagraphStyle(caret, caret, 'Heading 1'));
/// ```
final class WoSetParagraphStyle extends WoEdit {
  /// Creates the edit.
  const WoSetParagraphStyle(this.start, this.end, this.name);

  /// One end of the range.
  final WoTextPoint start;

  /// The other end.
  final WoTextPoint end;

  /// The name of the style.
  final String name;
}

extension on WoDocument {
  WoChange _setParagraphStyle(WoSetParagraphStyle edit) {
    final (WoTextPoint a, WoTextPoint b) = _orderedEnds(edit.start, edit.end);
    final bool skipLast =
        b.offset == 0 && !identical(a.paragraph._element, b.paragraph._element) && _lengthOf(b.paragraph._element) > 0;
    final String id = formats.paragraphStyleId(edit.name) ?? _addBuiltInStyle(edit.name);
    final bool isDefault = formats._defaultStyles['paragraph'] == id;
    return _record(edit, a.paragraph._element, b.paragraph._element, (List<XmlElement> working) {
      final List<XmlElement> paragraphs = _paragraphsFromTo(working.first, working.last);
      if (skipLast) paragraphs.removeLast();
      _formatRecorded(paragraphs, () {
        for (final XmlElement p in paragraphs) {
          XmlElement? pPr = _childW(p, 'pPr');
          if (isDefault) {
            if (pPr != null) {
              _removeChildrenW(pPr, 'pStyle');
              if (pPr.children.isEmpty && pPr.attributes.isEmpty) pPr.remove();
            }
            continue;
          }
          if (pPr == null) {
            pPr = _newW(p, 'pPr');
            p.children.insert(0, pPr);
          }
          _removeChildrenW(pPr, 'pStyle');
          _setAttrW(_ensureChildW(pPr, 'pStyle', _pPrOrder), 'val', id);
        }
      });
      return (working, (0, a.offset), (working.length - 1, b.offset));
    });
  }

  // The styles part (made if there is none) and its root.
  (String, XmlElement) _stylesRoot() {
    String? part = package.stylesPart;
    if (part == null) {
      part = 'word/styles.xml';
      int n = 1;
      while (package.hasPart(part!)) {
        part = 'word/styles${n++}.xml';
      }
      // widow control as without a styles part (see WoParagraphFormat)
      package.addPart(
          part,
          utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
              '<w:styles xmlns:w="$woNsW"><w:docDefaults><w:pPrDefault><w:pPr><w:widowControl/></w:pPr>'
              '</w:pPrDefault></w:docDefaults></w:styles>'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml');
      package.addRelationship(mainPart, woRelStyles, part);
    }
    return (part, package.xmlOf(part).rootElement);
  }

  // Adds the styles [xml] (`w:style` elements) at the end of the styles.
  void _addStyles(XmlElement root, String xml) {
    final XmlElement parsed = XmlDocument.parse('<w:styles xmlns:w="$woNsW">$xml</w:styles>').rootElement;
    for (final XmlElement style in parsed.childElements.toList()) {
      root.children.add(style.copy());
    }
  }

  // Adds the built-in style [name] (and Normal, which it is based on, if
  // that is missing too) to the styles part; returns its id.
  String _addBuiltInStyle(String name) {
    final String? key = woBuiltInParagraphStyles.where((String n) => n.toLowerCase() == name.toLowerCase()).firstOrNull;
    if (key == null) throw WoDocxException('the document has no paragraph style "$name"');
    final (String part, XmlElement root) = _stylesRoot();
    final Set<String> ids = <String>{
      for (final XmlElement style in _childrenW(root, 'style')) ?_attrW(style, 'styleId'),
    };
    String newId(String wanted) {
      String id = wanted;
      int n = 1;
      while (ids.contains(id)) {
        id = '$wanted${n++}';
      }
      ids.add(id);
      return id;
    }

    void add(String xml) => _addStyles(root, xml);

    String normal = formats.paragraphStyleId('Normal') ?? '';
    final bool hasDefault = formats._defaultStyles['paragraph'] != null;
    if (normal.isEmpty) {
      normal = newId('Normal');
      add('<w:style w:type="paragraph"${hasDefault ? '' : ' w:default="1"'} w:styleId="$normal">'
          '<w:name w:val="Normal"/><w:qFormat/></w:style>');
    }
    String id = normal;
    final Match? toc = RegExp(r'^TOC ([1-9])$').firstMatch(key);
    if (toc != null) {
      // each level is indented by the size of the text
      final int indent = (int.parse(toc.group(1)!) - 1) * 10 * (_int(_childValW(formats._defaultRPr, 'sz')) ?? 20);
      id = newId(key.replaceAll(' ', ''));
      add('<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="toc ${toc.group(1)}"/><w:basedOn w:val="$normal"/>'
          '<w:next w:val="$normal"/><w:autoRedefine/><w:uiPriority w:val="39"/><w:unhideWhenUsed/>'
          '<w:pPr><w:spacing w:after="100"/>${indent == 0 ? '' : '<w:ind w:left="$indent"/>'}</w:pPr></w:style>');
    } else if (key == 'TOC Heading') {
      id = newId('TOCHeading');
      add('<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="TOC Heading"/>'
          '<w:basedOn w:val="${formats.paragraphStyleId('Heading 1') ?? normal}"/><w:next w:val="$normal"/>'
          '<w:uiPriority w:val="39"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:outlineLvl w:val="9"/></w:pPr></w:style>');
    } else if (key != 'Normal') {
      id = newId(key == 'Annotation Text' ? 'CommentText' : key.replaceAll(' ', ''));
      add('<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="${_wordName(key)}"/>'
          '<w:basedOn w:val="$normal"/>${const <String>{_headerStyle, _noteStyle}.contains(_builtInStyles[key]) ? '' : '<w:next w:val="$normal"/>'}${_builtInStyles[key]}</w:style>');
    }
    package.markXmlChanged(part);
    _formats = null;
    return id;
  }
}

// The name Word writes for a built-in style ("heading 1" in lower case).
String _wordName(String name) => name.startsWith('Head') || name.startsWith('Foot') || name.startsWith('Endnote') || name.startsWith('Annotation') || name == 'Caption' ? name.toLowerCase() : name;

// Fonts of the theme, with the font names of the Office theme for a
// document without a theme.
const String _majorFonts = '<w:rFonts w:ascii="Calibri Light" w:hAnsi="Calibri Light" w:asciiTheme="majorHAnsi" '
    'w:eastAsiaTheme="majorEastAsia" w:hAnsiTheme="majorHAnsi" w:cstheme="majorBidi"/>';

// The style of the paragraphs of headers and footers: a centred tab stop in
// the middle and a right one at the right edge.
const String _headerStyle = '<w:uiPriority w:val="99"/><w:unhideWhenUsed/><w:pPr><w:tabs>'
    '<w:tab w:val="center" w:pos="4536"/><w:tab w:val="right" w:pos="9072"/></w:tabs>'
    '<w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>';

// The style of the text of footnotes and endnotes.
const String _noteStyle = '<w:uiPriority w:val="99"/><w:unhideWhenUsed/><w:pPr><w:spacing w:after="0" w:line="240" '
    'w:lineRule="auto"/></w:pPr><w:rPr><w:sz w:val="20"/><w:szCs w:val="20"/></w:rPr>';

// Word's definitions of the built-in styles (after w:next).
const Map<String, String> _builtInStyles = <String, String>{
  'Header': _headerStyle,
  'Footer': _headerStyle,
  'Footnote Text': _noteStyle,
  'Endnote Text': _noteStyle,
  'Annotation Text': _noteStyle,
  'Caption': '<w:uiPriority w:val="35"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:spacing w:after="200" w:line="240" w:lineRule="auto"/></w:pPr>'
      '<w:rPr><w:i/><w:iCs/><w:color w:val="44546A" w:themeColor="text2"/><w:sz w:val="18"/><w:szCs w:val="18"/></w:rPr>',
  'No Spacing': '<w:uiPriority w:val="1"/><w:qFormat/><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr>',
  'Heading 1': '<w:uiPriority w:val="9"/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="240" w:after="0"/><w:outlineLvl w:val="0"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:color w:val="2F5496" w:themeColor="accent1" w:themeShade="BF"/>'
      '<w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr>',
  'Heading 2': '<w:uiPriority w:val="9"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="40" w:after="0"/><w:outlineLvl w:val="1"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:color w:val="2F5496" w:themeColor="accent1" w:themeShade="BF"/>'
      '<w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr>',
  'Heading 3': '<w:uiPriority w:val="9"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="40" w:after="0"/><w:outlineLvl w:val="2"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:color w:val="1F3763" w:themeColor="accent1" w:themeShade="7F"/>'
      '<w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr>',
  'Heading 4': '<w:uiPriority w:val="9"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="40" w:after="0"/><w:outlineLvl w:val="3"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:i/><w:iCs/><w:color w:val="2F5496" w:themeColor="accent1" w:themeShade="BF"/></w:rPr>',
  'Heading 5': '<w:uiPriority w:val="9"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="40" w:after="0"/><w:outlineLvl w:val="4"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:color w:val="2F5496" w:themeColor="accent1" w:themeShade="BF"/></w:rPr>',
  'Heading 6': '<w:uiPriority w:val="9"/><w:unhideWhenUsed/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/>'
      '<w:spacing w:before="40" w:after="0"/><w:outlineLvl w:val="5"/></w:pPr>'
      '<w:rPr>$_majorFonts<w:color w:val="1F3763" w:themeColor="accent1" w:themeShade="7F"/></w:rPr>',
  'Title': '<w:uiPriority w:val="10"/><w:qFormat/><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/>'
      '<w:contextualSpacing/></w:pPr><w:rPr>$_majorFonts<w:spacing w:val="-10"/><w:kern w:val="28"/>'
      '<w:sz w:val="56"/><w:szCs w:val="56"/></w:rPr>',
  'Subtitle': '<w:uiPriority w:val="11"/><w:qFormat/><w:pPr><w:spacing w:after="160"/></w:pPr>'
      '<w:rPr><w:rFonts w:eastAsiaTheme="minorEastAsia"/><w:color w:val="5A5A5A" w:themeColor="text1" '
      'w:themeTint="A5"/><w:spacing w:val="15"/><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr>',
  'Quote': '<w:uiPriority w:val="29"/><w:qFormat/><w:pPr><w:spacing w:before="200" w:after="160"/>'
      '<w:ind w:left="864" w:right="864"/><w:jc w:val="center"/></w:pPr>'
      '<w:rPr><w:i/><w:iCs/><w:color w:val="404040" w:themeColor="text1" w:themeTint="BF"/></w:rPr>',
};
