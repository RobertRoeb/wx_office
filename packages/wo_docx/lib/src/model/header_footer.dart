// Headers and footers, page numbers and the fields they are shown with.

part of '../../wo_docx.dart';

/// A header (`w:hdr`) or footer (`w:ftr`), see [WoDocument.headerFooter].
class WoHeaderFooter extends WoBlockContainer {
  WoHeaderFooter._(super.document, this.part, super.container) : super._();

  /// The name of the part (`word/header1.xml`).
  final String part;
}

/// The values the page number fields of a page show, see
/// [WoField.pageText]: the number of the page and its format
/// ([WoSectionProperties.pageNumberFormat]), the number of pages of the
/// document and of the section, and the number of the section.
typedef WoPageNumbers = ({int page, String? format, int pages, int sectionPages, int section});

/// A field of a paragraph ([WoParagraph.fields]): an instruction like
/// `PAGE \* MERGEFORMAT` and the result last computed for it, which is part
/// of the paragraph's text.
class WoField {
  WoField._(this.instruction, this.begin, this.start, this.end, this._codeRun, this._resultRun,
      {required this.inInstruction});

  /// The instruction, without the spaces around it.
  final String instruction;

  /// Where the field begins in the text of the paragraph. The text up to
  /// [start], if any, belongs to fields inside the instruction; it is not
  /// shown.
  final int begin;

  /// Where the result starts in the text of the paragraph.
  final int start;

  /// Where the result ends.
  final int end;

  /// Whether the field is part of the instruction of another one, as in
  /// `= { PAGE } + 1`: it is then not shown itself.
  final bool inInstruction;

  final WoRun? _codeRun;
  final WoRun? _resultRun;

  /// The name of the field in capitals (`PAGE`).
  late final String name = (RegExp(r'^[^\s\\]+').stringMatch(instruction) ?? '').toUpperCase();

  // The values of the format switches (`\* ROMAN`).
  late final List<String> _formats =
      <String>[for (final Match m in RegExp(r'\\\*\s*"?([A-Za-z]+)').allMatches(instruction)) m.group(1)!];

  /// The run whose formatting a new result gets: that of the instruction,
  /// or with `\* MERGEFORMAT` that of the old result. Null if the field has
  /// neither.
  WoRun? get formatRun => _formats.any((String f) => f.toUpperCase() == 'MERGEFORMAT')
      ? _resultRun ?? _codeRun
      : _codeRun ?? _resultRun;

  /// Whether the field shows a number that depends on the page: PAGE,
  /// NUMPAGES, SECTIONPAGES or SECTION.
  bool get isPageNumber => const <String>{'PAGE', 'NUMPAGES', 'SECTIONPAGES', 'SECTION'}.contains(name);

  /// The result of a page number field ([isPageNumber]) on a page with
  /// [numbers], null for other fields. PAGE has the number format of the
  /// section, the others are decimal, unless a switch (`\* roman`,
  /// `\# 000`) gives the format. Words and ordinals (`\* CardText`) are
  /// shown as decimal numbers.
  String? pageText(WoPageNumbers numbers) {
    String format = 'decimal';
    final int value;
    switch (name) {
      case 'PAGE':
        value = numbers.page;
        format = numbers.format ?? format;
      case 'NUMPAGES':
        value = numbers.pages;
      case 'SECTIONPAGES':
        value = numbers.sectionPages;
      case 'SECTION':
        value = numbers.section;
      default:
        return null;
    }
    for (final String f in _formats) {
      final bool upper = f[0] == f[0].toUpperCase();
      switch (f.toLowerCase()) {
        case 'arabic' || 'ordinal' || 'cardtext' || 'ordtext' || 'hex' || 'dollartext':
          format = 'decimal';
        case 'arabicdash':
          format = 'numberInDash';
        case 'roman':
          format = upper ? 'upperRoman' : 'lowerRoman';
        case 'alphabetic':
          format = upper ? 'upperLetter' : 'lowerLetter';
      }
    }
    final Match? digits = RegExp(r'\\#\s*"?([0#]+)"?(?:\s|$)').firstMatch(instruction);
    if (digits != null) return '$value'.padLeft('0'.allMatches(digits.group(1)!).length, '0');
    return _formatNumber(value, format);
  }
}

// A field while its paragraph is read.
class _OpenField {
  _OpenField(this.begin, {required this.inInstruction});

  final int begin;
  final bool inInstruction;
  int? start;
  int? end;
  final StringBuffer instruction = StringBuffer();
  WoRun? codeRun;
  WoRun? resultRun;
}

// The fields of a paragraph, in the order in which they begin.
class _FieldReader {
  _FieldReader(this.document);

  final WoDocument document;
  final List<_OpenField> all = <_OpenField>[];
  final List<_OpenField> open = <_OpenField>[];
  int offset = 0;

  // Whether a field that begins now is in an instruction.
  bool get _inInstruction => open.any((_OpenField f) => f.start == null);

  List<WoField> read(XmlElement paragraph) {
    _read(paragraph);
    return <WoField>[
      for (final _OpenField f in all)
        if (f.end != null)
          WoField._(f.instruction.toString().trim(), f.begin, f.start ?? f.end!, f.end!, f.codeRun, f.resultRun,
              inInstruction: f.inInstruction),
    ];
  }

  void _read(XmlElement parent) {
    for (final XmlElement element in WoParagraph._inlineElements(parent)) {
      if (_isW(element, 'r')) {
        _readRun(element);
      } else if (_isW(element, 'fldSimple')) {
        final _OpenField field = _OpenField(offset, inInstruction: _inInstruction)
          ..start = offset
          ..instruction.write(_attrW(element, 'instr') ?? '');
        all.add(field);
        open.add(field);
        _read(element);
        field.end = offset;
        // also drops fields that begin in this one and do not end there
        open.length = open.indexOf(field);
      } else {
        _read(element);
      }
    }
  }

  void _readRun(XmlElement run) {
    for (final XmlElement element in run.childElements) {
      if (_isW(element, 'fldChar')) {
        switch (_attrW(element, 'fldCharType')) {
          case 'begin':
            final _OpenField field = _OpenField(offset, inInstruction: _inInstruction);
            all.add(field);
            open.add(field);
          case 'separate':
            if (open.isNotEmpty) open.last.start ??= offset;
          case 'end':
            if (open.isNotEmpty) open.removeLast().end = offset;
        }
      } else if (_isW(element, 'instrText')) {
        if (open.isEmpty || open.last.start != null) continue;
        open.last.instruction.write(element.innerText);
        if (element.innerText.trim().isNotEmpty) open.last.codeRun ??= WoRun._(document, run);
      } else {
        final int length = WoRun._textOfElement(element).length;
        if (length == 0) continue;
        offset += length;
        for (final _OpenField f in open) {
          if (f.start != null) f.resultRun ??= WoRun._(document, run);
        }
      }
    }
  }
}
