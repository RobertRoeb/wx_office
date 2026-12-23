// Page number fields and the settings of headers and footers.

import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const WoPageNumbers _numbers = (page: 28, format: 'upperRoman', pages: 30, sectionPages: 4, section: 2);

String _run(String content, [String rPr = '']) => '<w:r><w:rPr>$rPr</w:rPr>$content</w:r>';

void main() {
  // the first paragraph of a new document, with [content]
  WoParagraph paragraph(String content) {
    final WoDocxPackage package = WoDocument.blank(bare: true).package;
    final String xml = utf8.decode(package.bytesOf('word/document.xml')!).replaceFirst(RegExp('<w:p [^>]*/>|<w:p/>'), '<w:p>$content</w:p>');
    package.setBytes('word/document.xml', utf8.encode(xml));
    return WoDocument.fromPackage(package).paragraphs.first;
  }

  test('fields and their place in the text', () {
    final WoParagraph p = paragraph('${_run('<w:t>ab</w:t>')}'
        '${_run('<w:fldChar w:fldCharType="begin"/>')}${_run('<w:instrText> PA</w:instrText>', '<w:i/>')}'
        '${_run('<w:instrText>GE </w:instrText>')}${_run('<w:fldChar w:fldCharType="separate"/>')}'
        '${_run('<w:t>12</w:t>', '<w:b/>')}${_run('<w:fldChar w:fldCharType="end"/>')}'
        '<w:fldSimple w:instr=" NUMPAGES \\* MERGEFORMAT ">${_run('<w:t>7</w:t>', '<w:b/>')}</w:fldSimple>');
    expect(p.text, 'ab127');
    final List<WoField> fields = p.fields;
    expect(<(String, int, int, int)>[for (final WoField f in fields) (f.name, f.begin, f.start, f.end)],
        <(String, int, int, int)>[('PAGE', 2, 2, 4), ('NUMPAGES', 4, 4, 5)]);
    // the formatting of the instruction
    expect(fields[0].formatRun!.properties.italic, isTrue);
    expect(fields[1].formatRun!.properties.bold, isTrue);
    expect(fields[0].pageText(_numbers), 'XXVIII');
    expect(fields[1].pageText(_numbers), '30');
  });

  test('a field that does not end in the paragraph is none', () {
    expect(paragraph(_run('<w:fldChar w:fldCharType="begin"/><w:instrText>TOC</w:instrText>'
        '<w:fldChar w:fldCharType="separate"/><w:t>x</w:t>')).fields, isEmpty);
    expect(paragraph(_run('<w:fldChar w:fldCharType="end"/><w:t>x</w:t>')).fields, isEmpty);
  });

  test('number formats', () {
    for (final (String code, String? text) in const <(String, String?)>[
      ('PAGE', 'XXVIII'), ('page', 'XXVIII'), (r'PAGE \* Arabic', '28'), (r'PAGE \* roman', 'xxviii'),
      (r'PAGE \* ALPHABETIC', 'BB'), (r'PAGE \* alphabetic', 'bb'), (r'PAGE \* MERGEFORMAT', 'XXVIII'),
      (r'PAGE \* ArabicDash', '- 28 -'), (r'NUMPAGES \# 000', '030'), (r'NUMPAGES \* ROMAN', 'XXX'),
      ('SECTIONPAGES', '4'), ('SECTION', '2'), ('DATE', null), ('', null), //
    ]) {
      final WoField f = paragraph('<w:fldSimple w:instr=" $code ">${_run('<w:t>1</w:t>')}</w:fldSimple>').fields.single;
      expect(f.pageText(_numbers), text, reason: code);
      expect(f.isPageNumber, text != null, reason: code);
    }
  });
}
