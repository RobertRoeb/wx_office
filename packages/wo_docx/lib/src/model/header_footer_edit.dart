// Headers and footers: giving a section its own ones, removing them, and
// inserting page numbers.
//
// The text in headers and footers is edited like that of the body: all
// edits take paragraphs of any part.

part of '../../wo_docx.dart';

/// Gives the section at [section] (an index into [WoDocument.sections]) a
/// header or footer ([footer]) of its own for the pages of [type]
/// (`default`, `first` or `even`, see [WoSectionProperties.headerParts]).
///
/// If the section shows that of a section before, the new one is a copy of
/// it, as when "Link to Previous" is switched off in Word; else it has one
/// empty paragraph with the style "header" or "footer" (added with Word's
/// definition if the document lacks it). Refused ([WoDocxException]) if the
/// section has one of its own already.
///
/// The caret goes to its start; undone, back to [caret]. The part stays in
/// the file after undo, unused, as does an added style.
///
/// ```dart
/// final WoChange change = document.apply(WoInsertHeaderFooter(0, caret: caret));
/// document.apply(WoInsertText(change.caret.paragraph, 0, 'Report'));
/// ```
final class WoInsertHeaderFooter extends WoEdit {
  /// Creates the edit.
  const WoInsertHeaderFooter(this.section, {this.type = 'default', this.footer = false, required this.caret});

  /// The index of the section.
  final int section;

  /// The pages it is for.
  final String type;

  /// Whether it is a footer.
  final bool footer;

  /// Where the caret is before the edit.
  final WoTextPoint caret;
}

/// Takes the header or footer of [type] from the section at [section], so
/// that it shows that of the section before ("Link to Previous" in Word),
/// or none in the first section. The caret goes from [caret] to
/// [caretAfter], which must not be in the header taken away.
final class WoLinkHeaderFooter extends WoEdit {
  /// Creates the edit.
  const WoLinkHeaderFooter(this.section,
      {this.type = 'default', this.footer = false, required this.caret, required this.caretAfter});

  /// The index of the section.
  final int section;

  /// The pages it is for.
  final String type;

  /// Whether it is a footer.
  final bool footer;

  /// Where the caret is before the edit.
  final WoTextPoint caret;

  /// Where the caret goes.
  final WoTextPoint caretAfter;
}

/// Removes the content of the header or footer in [part] up to an empty
/// paragraph, as Word's Remove Header does; sections without one of their
/// own then show no other one instead. The caret stays at [caret], or goes
/// to the empty paragraph if it is in the header.
final class WoClearHeaderFooter extends WoEdit {
  /// Creates the edit.
  const WoClearHeaderFooter(this.part, {required this.caret});

  /// The name of the part ([WoHeaderFooter.part]).
  final String part;

  /// Where the caret is.
  final WoTextPoint caret;
}

/// Sets whether even pages have headers and footers of their own, those of
/// the type `even` ([WoFormats.evenAndOddHeaders]), in the whole document.
/// The caret stays at [caret].
final class WoSetEvenAndOddHeaders extends WoEdit {
  /// Creates the edit.
  const WoSetEvenAndOddHeaders(this.value, {required this.caret});

  /// Whether they have.
  final bool value;

  /// Where the caret is before and after the edit.
  final WoTextPoint caret;
}

/// Inserts a field with [instruction] (`PAGE`, `NUMPAGES`) at [offset] of
/// [paragraph]. [result] is its text until it is computed (as in the body);
/// in headers and footers the layout shows the number of the page. It has
/// the formatting that text typed there gets. The caret goes behind it.
final class WoInsertField extends WoEdit {
  /// Creates the edit.
  const WoInsertField(this.paragraph, this.offset, this.instruction, {this.result = '1'});

  /// The paragraph.
  final WoParagraph paragraph;

  /// Where the field goes.
  final int offset;

  /// The instruction.
  final String instruction;

  /// The text of the result, not empty.
  final String result;
}

const String _headerRelationship = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/header';
const String _footerRelationship = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer';

// The children of w:settings in the order of the schema, up to the last one
// that is written here and some after it.
const List<String> _settingsOrder = <String>[
  'writeProtection', 'view', 'zoom', 'removePersonalInformation', 'removeDateAndTime', //
  'doNotDisplayPageBoundaries', 'displayBackgroundShape', 'printPostScriptOverText',
  'printFractionalCharacterWidth', 'printFormsData', 'embedTrueTypeFonts', 'embedSystemFonts',
  'saveSubsetFonts', 'saveFormsData', 'mirrorMargins', 'alignBordersAndEdges',
  'bordersDoNotSurroundHeader', 'bordersDoNotSurroundFooter', 'gutterAtTop', 'hideSpellingErrors',
  'hideGrammaticalErrors', 'activeWritingStyle', 'proofState', 'formsDesign', 'attachedTemplate',
  'linkStyles', 'stylePaneFormatFilter', 'stylePaneSortMethod', 'documentType', 'mailMerge',
  'revisionView', 'trackRevisions', 'doNotTrackMoves', 'doNotTrackFormatting', 'documentProtection',
  'autoFormatOverride', 'styleLockTheme', 'styleLockQFSet', 'defaultTabStop', 'autoHyphenation',
  'consecutiveHyphenLimit', 'hyphenationZone', 'doNotHyphenateCaps', 'showEnvelope', 'summaryLength',
  'clickAndTypeStyle', 'defaultTableStyle', 'evenAndOddHeaders', 'bookFoldRevPrinting',
  'bookFoldPrinting', 'bookFoldPrintingSheets', 'drawingGridHorizontalSpacing',
  'drawingGridVerticalSpacing', 'displayHorizontalDrawingGridEvery', 'displayVerticalDrawingGridEvery',
  'doNotUseMarginsForDrawingGridOrigin', 'drawingGridHorizontalOrigin', 'drawingGridVerticalOrigin',
  'doNotShadeFormData', 'noPunctuationKerning', 'characterSpacingControl', 'printTwoOnOne',
  'strictFirstAndLastChars', 'noLineBreaksAfter', 'noLineBreaksBefore', 'savePreviewPicture',
  'doNotValidateAgainstSchema', 'saveInvalidXml', 'ignoreMixedContent', 'alwaysShowPlaceholderText',
  'doNotDemarcateInvalidXml', 'saveXmlDataOnly', 'useXSLTWhenSaving', 'saveThroughXslt',
  'showXMLTags', 'alwaysMergeEmptyNamespace', 'updateFields', 'hdrShapeDefaults', 'footnotePr',
  'endnotePr', 'compat', 'docVars', 'rsids', 'attachedSchema', 'themeFontLang', 'clrSchemeMapping',
  'doNotIncludeSubdocsInStats', 'doNotAutoCompressPictures', 'forceUpgrade', 'captions',
  'readModeInkLockDown', 'smartTagType', 'schemaLibrary', 'shapeDefaults', 'doNotEmbedSmartTags',
  'decimalSymbol', 'listSeparator',
];

extension on WoDocument {
  WoChange _insertHeaderFooter(WoInsertHeaderFooter edit) {
    final List<WoSection> all = sections;
    if (edit.section < 0 || edit.section >= all.length) throw WoDocxException('there is no section ${edit.section}');
    if (!const <String>{'default', 'first', 'even'}.contains(edit.type)) {
      throw WoDocxException('there are no pages of the type ${edit.type}');
    }
    // the one shown now: its own or that of a section before
    String? shown;
    for (int i = edit.section; i >= 0 && shown == null; i--) {
      final WoSectionProperties p = all[i].properties;
      shown = (edit.footer ? p.footerParts : p.headerParts)[edit.type];
      if (shown != null && i == edit.section) throw const WoDocxException('the section has its own header or footer');
    }
    if (shown != null && !package.hasPart(shown)) shown = null;

    final String kind = edit.footer ? 'footer' : 'header';
    final String near = shown ?? mainPart;
    final String folder = near.substring(0, near.lastIndexOf('/') + 1);
    int n = 1;
    while (package.hasPart('$folder$kind$n.xml')) {
      n++;
    }
    final String part = '$folder$kind$n.xml';
    final String contentType = 'application/vnd.openxmlformats-officedocument.wordprocessingml.$kind+xml';
    if (shown != null) {
      package.addPart(part, utf8.encode(package.xmlOf(shown).toXmlString()), contentType: contentType);
      final String relationships = woRelationshipsPartOf(shown);
      if (package.hasPart(relationships)) {
        // by name and target as before: both parts are in the same folder
        package.addPart(woRelationshipsPartOf(part),
            utf8.encode(package.xmlOf(relationships).toXmlString()),
            contentType: 'application/vnd.openxmlformats-package.relationships+xml');
      }
      // paragraph ids are unique in the document
      for (final XmlElement e in _paraIdElements(package.xmlOf(part).rootElement)) {
        final XmlAttribute? id = _attribute(e, 'paraId', woNsW14);
        if (id != null) id.value = newParaId();
      }
      package.markXmlChanged(part);
    } else {
      final String tag = edit.footer ? 'ftr' : 'hdr';
      final String style = _headerFooterStyle(footer: edit.footer);
      package.addPart(
          part,
          utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
              '<w:$tag xmlns:w="$woNsW" xmlns:r="$woNsR"><w:p><w:pPr><w:pStyle w:val="$style"/></w:pPr></w:p></w:$tag>'),
          contentType: contentType);
    }
    final String id =
        package.addRelationship(mainPart, edit.footer ? _footerRelationship : _headerRelationship, part);
    final WoParagraph first = headerFooter(part)!.paragraphs.first;
    return _changeSection(edit, edit.section, (paragraph: first, offset: 0), (XmlElement sectPr) {
      final XmlElement reference = _newW(sectPr, '${kind}Reference')
        ..attributes.add(_newAttrW(sectPr, 'type', edit.type))
        ..attributes.add(XmlAttribute(XmlName.parse('${_declare(_root, woNsR, 'r')}:id', namespaceUri: woNsR), id));
      _insertOrdered(sectPr, reference, '${kind}Reference', _sectPrOrder);
    }, undoneCaret: edit.caret);
  }

  String _headerFooterStyle({required bool footer}) {
    final String name = footer ? 'Footer' : 'Header';
    return formats.paragraphStyleId(name) ?? _addBuiltInStyle(name);
  }

  WoChange _linkHeaderFooter(WoLinkHeaderFooter edit) {
    final List<WoSection> all = sections;
    if (edit.section < 0 || edit.section >= all.length) throw WoDocxException('there is no section ${edit.section}');
    final WoSectionProperties properties = all[edit.section].properties;
    final String? part = (edit.footer ? properties.footerParts : properties.headerParts)[edit.type];
    if (part == null) throw const WoDocxException('the section has no header or footer of its own');
    return _changeSection(edit, edit.section, edit.caretAfter, (XmlElement sectPr) {
      sectPr.children.removeWhere((XmlNode node) =>
          _isW(node, edit.footer ? 'footerReference' : 'headerReference') &&
          (_attrW(node as XmlElement, 'type') ?? 'default') == edit.type);
    }, undoneCaret: edit.caret);
  }

  WoChange _clearHeaderFooter(WoClearHeaderFooter edit) {
    final WoHeaderFooter? story = headerFooter(edit.part);
    if (story == null) throw WoDocxException('there is no header or footer ${edit.part}');
    final XmlElement root = package.xmlOf(edit.part).rootElement;
    final bool inside = partOf(edit.caret.paragraph) == edit.part;
    final XmlElement empty = _newParagraph(root);
    final XmlElement pPr = _newW(root, 'pPr');
    empty.children.add(pPr);
    pPr.children.add(_newW(root, 'pStyle', val: _headerFooterStyle(footer: _isW(root, 'ftr'))));
    final List<XmlNode> before = root.children.toList();
    root.children.clear();
    root.children.add(empty);
    _changed(root);
    return WoChange._(this, edit, root, 0, before, <XmlNode>[empty], (0, 0), (0, 0),
        fixedCaret: inside ? (paragraph: WoParagraph._(this, empty), offset: 0) : edit.caret, undoneCaret: edit.caret);
  }

  // The root of the settings part, made if there is none.
  XmlElement _settingsRoot() {
    String? part = package.settingsPart;
    if (part == null) {
      part = 'word/settings.xml';
      for (int n = 1; package.hasPart(part!); n++) {
        part = 'word/settings$n.xml';
      }
      package.addPart(part, utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n'
          '<w:settings xmlns:w="$woNsW"/>'),
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml');
      package.addRelationship(mainPart, woRelSettings, part);
    }
    return package.xmlOf(part).rootElement;
  }

  WoChange _setEvenAndOddHeaders(WoSetEvenAndOddHeaders edit) =>
      _setSetting(edit, 'evenAndOddHeaders', edit.value, edit.caret);

  // Switches the setting [local] of the document on or off.
  WoChange _setSetting(WoEdit edit, String local, bool value, WoTextPoint caret) {
    final XmlElement root = _settingsRoot();
    final XmlElement? old = _childW(root, local);
    final XmlElement? now = value ? _newW(root, local) : null;
    final int start;
    if (old != null) {
      start = root.children.indexOf(old);
      root.children.removeAt(start);
      if (now != null) root.children.insert(start, now);
    } else if (now != null) {
      _insertOrdered(root, now, local, _settingsOrder);
      start = root.children.indexOf(now);
    } else {
      start = 0;
    }
    _changed(root);
    return WoChange._(this, edit, root, start, <XmlNode>[?old], <XmlNode>[?now], (0, 0), (0, 0),
        fixedCaret: caret);
  }

  WoChange _insertField(WoInsertField edit) {
    final XmlElement p = edit.paragraph._element;
    _checkOffset(p, edit.offset);
    _checkText(edit.result);
    _checkText(edit.instruction);
    if (edit.result.isEmpty) throw const WoDocxException('a field needs a result');
    final int end = edit.offset + edit.result.length;
    return _record(edit, p, p, (List<XmlElement> working) {
      final XmlElement q = working.first;
      _insertInto(q, edit.offset, edit.result);
      _splitRunAt(q, end);
      _splitRunAt(q, edit.offset);
      final XmlElement result = <XmlElement>[
        for (final (XmlElement run, int at) in _runsWithStarts(q))
          if (at == edit.offset && _lengthOf(run) > 0) run,
      ].first;
      final XmlElement parent = result.parent! as XmlElement;
      XmlElement run(XmlElement content) => _shell(result)..children.add(content);
      XmlElement mark(String type) =>
          run(_newW(result, 'fldChar')..attributes.add(_newAttrW(result, 'fldCharType', type)));
      final XmlElement code = _newW(result, 'instrText')..innerText = ' ${edit.instruction} ';
      code.setAttribute('xml:space', 'preserve');
      final int at = parent.children.indexOf(result);
      parent.children.insert(at + 1, mark('end'));
      parent.children.insertAll(at, <XmlNode>[mark('begin'), run(code), mark('separate')]);
      _recorder?.insertRuns(parent.children.sublist(at, at + 5).cast<XmlElement>());
      return (working, (0, edit.offset), (0, end));
    });
  }
}
