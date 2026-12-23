import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

String _ref(int id, {String kind = 'footnote', String? custom}) =>
    '<w:r><w:${kind}Reference${custom == null ? '' : ' w:customMarkFollows="1"'} w:id="$id"/>'
    '${custom == null ? '' : '<w:t>$custom</w:t>'}</w:r>';

String _p(String text, [String more = '', String pPr = '']) =>
    '<w:p><w:pPr>$pPr</w:pPr><w:r><w:t>$text</w:t></w:r>$more</w:p>';

WoDocument _doc(String body, {String last = ''}) {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  for (final String kind in <String>['footnote', 'endnote']) {
    package.addPart(
        'word/${kind}s.xml',
        utf8.encode('<w:${kind}s xmlns:w="$_w">'
            '<w:$kind w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:$kind>'
            '${<String>[for (int i = 1; i < 9; i++) '<w:$kind w:id="$i"><w:p><w:r><w:${kind}Ref/></w:r><w:r><w:t> $kind $i</w:t></w:r></w:p></w:$kind>'].join()}'
            '</w:${kind}s>'),
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.${kind}s+xml');
    package.addRelationship('word/document.xml', '$_r/${kind}s', 'word/${kind}s.xml');
  }
  package.setBytes('word/document.xml',
      utf8.encode('<w:document xmlns:w="$_w"><w:body>$body<w:sectPr>$last</w:sectPr></w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

String _section(String pr) => '<w:sectPr>$pr</w:sectPr>';

void main() {
  test('notes and separators', () {
    final WoDocument d = _doc(_p('a'));
    expect(d.note(WoNoteKind.footnote, '2')!.paragraphs.single.text, '$woObjectCharacter footnote 2');
    expect(d.note(WoNoteKind.endnote, '2')!.paragraphs.single.text, '$woObjectCharacter endnote 2');
    expect(d.note(WoNoteKind.footnote, '99'), isNull);
    expect(d.noteSeparator(WoNoteKind.footnote)!.paragraphs.single.runs.single.objects.single.kind, 'separator');
    expect(d.noteSeparator(WoNoteKind.footnote, continued: true), isNull);
    expect(d.noteReferences, isEmpty);
  });

  test('numbers, custom marks, places in the text', () {
    final WoDocument d = _doc('${_p('ab', '${_ref(3)}${_ref(1, kind: 'endnote')}')}${_p('c', _ref(4, custom: '*'))}<w:tbl><w:tr><w:tc>${_p('d', _ref(5))}</w:tc></w:tr></w:tbl>${_p('e', _ref(2, kind: 'endnote'))}');
    expect(<(String, String, String, int)>[for (final WoNoteReference r in d.noteReferences) (r.id, r.mark, r.noteMark, r.offset)],
        <(String, String, String, int)>[('3', '1', '1', 2), ('1', 'i', 'i', 3), ('4', '', '2', 1), ('5', '2', '2', 1), ('2', 'ii', 'ii', 1)]);
    expect(d.noteReferencesOf(d.paragraphs.first), hasLength(2));
    // an edit counts again
    d.apply(WoDeleteText((paragraph: d.paragraphs.first, offset: 2), (paragraph: d.paragraphs.first, offset: 3)));
    expect(<String>[for (final WoNoteReference r in d.noteReferences) r.mark], <String>['i', '', '1', 'ii']);
  });

  test('settings of the sections', () {
    final WoDocument d = _doc(
        _p('a', _ref(1)) +
            _p('b', _ref(2), _section('<w:footnotePr><w:numFmt w:val="lowerRoman"/><w:numStart w:val="5"/></w:footnotePr>')) +
            _p('c', '${_ref(3)}${_ref(4)}${_ref(5)}${_ref(6)}${_ref(7)}',
                _section('<w:footnotePr><w:numFmt w:val="chicago"/><w:numRestart w:val="eachSect"/></w:footnotePr>')) +
            _p('d', _ref(8), _section('<w:footnotePr><w:pos w:val="beneathText"/><w:numRestart w:val="eachPage"/></w:footnotePr>')) +
            _p('e', _ref(1)));
    expect(<String>[for (final WoNoteReference r in d.noteReferences) r.mark],
        <String>['v', 'vi', '*', '†', '‡', '§', '**', '1', '9']);
    expect(<int>[for (final WoNoteReference r in d.noteReferences) r.section], <int>[0, 0, 1, 1, 1, 1, 1, 2, 3]);
    expect(d.noteReferences[7].isNumberedByPage, isTrue);
    expect(d.noteReferences[7].settings.position, 'beneathText');
    expect(d.noteReferences[7].markFor(3), '4');
  });
}
