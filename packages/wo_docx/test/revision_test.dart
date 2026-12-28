import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

WoDocument _doc(String body) {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>$body</w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

String _change(String kind, String author, String content, {int id = 1}) =>
    '<w:$kind w:id="$id" w:author="$author" w:date="2026-03-04T05:06:07Z">$content</w:$kind>';

String _r(String text, {String tag = 't', String rPr = ''}) =>
    '<w:r><w:rPr>$rPr</w:rPr><w:$tag xml:space="preserve">$text</w:$tag></w:r>';

void main() {
  test('runs with their changes', () {
    final WoDocument d = _doc('<w:p>${_r('a')}${_change('ins', 'Ann', _r('b'))}'
        '${_change('del', 'Bob', _r('c', tag: 'delText'), id: 7)}'
        '${_change('ins', 'Ann', _change('del', 'Bob', _r('d', tag: 'delText')))}'
        '<w:hyperlink>${_change('moveFrom', 'Ann', _r('e'))}${_change('moveTo', 'Ann', _r('f'))}</w:hyperlink>'
        '${_r('g', rPr: '<w:b/><w:rPrChange w:id="9" w:author="Ann"><w:rPr/></w:rPrChange>')}</w:p>');
    final WoParagraph p = d.paragraphs.single;
    expect(p.text, 'abfg');
    final List<WoTrackedRun> runs = p.trackedRuns;
    expect(runs.map((WoTrackedRun r) => r.text).join(), 'abcdefg');
    expect(<String>[for (final WoTrackedRun r in runs) '${r.insertion?.author ?? '-'} ${r.deletion?.author ?? '-'}'],
        <String>['- -', 'Ann -', '- Bob', 'Ann Bob', '- Ann', 'Ann -', '- -']);
    expect(runs[2].deletion!.id, '7');
    expect(runs[2].deletion!.date, DateTime(2026, 3, 4, 5, 6, 7));
    expect(runs[4].deletion!.kind, WoRevisionKind.moveFrom);
    expect(runs[5].insertion!.isMove, isTrue);
    expect(runs.map((WoTrackedRun r) => r.formatChanged).toList(), <bool>[for (int i = 0; i < 7; i++) i == 6]);
    // the runs that are not deleted are those of the text
    expect(<WoRun>[for (final WoTrackedRun r in runs) if (r.deletion == null) r.run], p.runs);
  });

  test('paragraph marks, table rows, formatting', () {
    final WoDocument d = _doc('<w:p><w:pPr><w:rPr>${_change('ins', 'Ann', '')}</w:rPr></w:pPr></w:p>'
        '<w:p><w:pPr><w:rPr>${_change('del', 'Bob', '')}</w:rPr></w:pPr></w:p>'
        '<w:p><w:pPr><w:jc w:val="center"/><w:pPrChange w:id="3" w:author="Ann"><w:pPr/></w:pPrChange></w:pPr></w:p>'
        '<w:tbl><w:tr><w:trPr>${_change('ins', 'Ann', '')}</w:trPr><w:tc><w:p/></w:tc></w:tr>'
        '<w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>');
    final List<WoParagraph> all = d.paragraphs.toList();
    expect(all[0].trackedMark.insertion!.author, 'Ann');
    expect(all[0].trackedMark.deletion, isNull);
    expect(all[1].trackedMark.deletion!.author, 'Bob');
    expect(all.map((WoParagraph p) => p.hasTrackedFrame).toList(), <bool>[false, false, true, true, false]);
  });

  test('authors keep their place', () {
    final WoDocument d = _doc('<w:p>${_change('ins', 'Ann', _r('b'))}${_change('del', 'Bob', '')}</w:p>');
    expect(d.revisionAuthorIndex('Cid'), 2);
    expect(d.revisionAuthorIndex('Ann'), 0);
    expect(d.revisionAuthorIndex('Bob'), 1);
    expect(d.revisionAuthorIndex('Cid'), 2);
  });
}
