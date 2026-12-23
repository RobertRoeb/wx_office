// Headers, footers and page numbers, with the rules measured in Word.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const String _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

// Builds documents: a page has 2000 twips of text from 500 on, 20 lines of
// 100 twips.
class Builder {
  final Map<String, String> _parts = <String, String>{};
  String body = '';

  // [parts]: hd, hf, he, fd, ff, fe (header or footer; default, first, even).
  String sect({Map<String, String> parts = const <String, String>{}, String extra = '', String type = '',
      int top = 500, int bottom = 500, int distance = 200}) {
    final StringBuffer refs = StringBuffer();
    parts.forEach((String key, String xml) {
      final String kind = key[0] == 'h' ? 'header' : 'footer';
      final String name = '$kind${_parts.length + 1}';
      _parts[name] = xml;
      final String t = const <String, String>{'d': 'default', 'f': 'first', 'e': 'even'}[key[1]]!;
      refs.write('<w:${kind}Reference w:type="$t" r:id="$name"/>');
    });
    return '<w:sectPr>$refs${type.isEmpty ? '' : '<w:type w:val="$type"/>'}<w:pgSz w:w="6000" w:h="3000"/>'
        '<w:pgMar w:top="$top" w:bottom="$bottom" w:left="1000" w:right="1000" '
        'w:header="$distance" w:footer="$distance"/>$extra</w:sectPr>';
  }

  // A section of [lines] lines that is not the last one.
  void section(String name, int lines, String sectPr) =>
      body += '${ps(name, lines - 1)}${p('$name$lines', '$exact$sectPr')}';

  Uint8List build({String settings = ''}) {
    final Archive archive = Archive();
    void add(String name, String text) => archive.addFile(ArchiveFile.string(name, text));
    add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="$woContentTypeDocument"/></Types>');
    const String rels = '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
    add('_rels/.rels', '$rels<Relationship Id="rId1" Type="$woRelOfficeDocument" Target="word/document.xml"/></Relationships>');
    add('word/_rels/document.xml.rels', '$rels<Relationship Id="s" Type="$_rel/settings" Target="settings.xml"/>'
        '${<String>[
          for (final String name in _parts.keys)
            '<Relationship Id="$name" Type="$_rel/${name.substring(0, 6)}" Target="$name.xml"/>',
        ].join()}</Relationships>');
    add('word/settings.xml', '<w:settings xmlns:w="$_w">$settings</w:settings>');
    add('word/document.xml', '<w:document xmlns:w="$_w" xmlns:r="$_rel"><w:body>$body</w:body></w:document>');
    _parts.forEach((String name, String xml) {
      final String root = name.startsWith('h') ? 'w:hdr' : 'w:ftr';
      add('word/$name.xml', '<$root xmlns:w="$_w">$xml</$root>');
    });
    return ZipEncoder().encodeBytes(archive);
  }

  WoDocumentLayout layout({String settings = ''}) => woLayoutDocument(WoDocument.read(build(settings: settings)));
}

const String exact = '<w:spacing w:line="100" w:lineRule="exact"/>';
String spaced(int before, int after) =>
    '<w:spacing w:before="$before" w:after="$after" w:line="100" w:lineRule="exact"/>';
String run(String text) => '<w:r><w:t xml:space="preserve">$text</w:t></w:r>';
String p(String text, [String pPr = exact]) => '<w:p><w:pPr>$pPr</w:pPr>${run(text)}</w:p>';
String ps(String name, int count) => <String>[for (int i = 1; i <= count; i++) p('$name$i')].join();
String field(String code, [String result = '9']) => '<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
    '<w:r><w:instrText xml:space="preserve"> $code </w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>'
    '${result.isEmpty ? '' : run(result)}<w:r><w:fldChar w:fldCharType="end"/></w:r>';
String pf(String runs) => '<w:p><w:pPr>$exact</w:pPr>$runs</w:p>';

String textOf(WoPlacedLine l) =>
    l.line.boxes.map((WoLayoutBox b) => b.kind == WoBoxKind.space ? ' ' : b.text).join();
List<String> texts(WoPlacedContent? c) =>
    c == null ? <String>['none'] : <String>[for (final WoPlacedLine l in c.lines) textOf(l)];
List<int> tops(WoPlacedContent? c) => <int>[for (final WoPlacedLine l in c!.lines) l.y];

void main() {
  test('a header starts and a footer ends at its distance from the edge', () {
    final Builder b = Builder()..body = ps('A', 25);
    b.body += b.sect(parts: <String, String>{'hd': p('H'), 'fd': '${p('F1')}${p('F2')}'});
    final WoDocumentLayout l = b.layout();
    expect(l.pages, hasLength(2));
    for (final WoPage page in l.pages) {
      expect(texts(page.header), <String>['H']);
      expect(tops(page.header), <int>[200]);
      expect(tops(page.footer), <int>[2600, 2700]);
      expect(page.lines.first.y, 500);
    }
    expect(l.pages[0].lines, hasLength(20));
    // the header is the same object: laid out once
    expect(identical(l.pages[0].header, l.pages[1].header), isTrue);
  });

  test('a header or footer higher than the margin moves the text, with its spaces', () {
    final String parts = '${p('x', spaced(50, 0))}${ps('y', 3)}${p('z', spaced(0, 70))}';
    final Builder b = Builder()..body = ps('A', 3);
    b.body += b.sect(parts: <String, String>{'hd': parts, 'fd': parts});
    final WoPage page = b.layout().pages.single;
    expect(tops(page.header), <int>[250, 350, 450, 550, 650]);
    expect(page.marginTop, 820);
    expect(page.lines.first.y, 820);
    expect(tops(page.footer), <int>[2230, 2330, 2430, 2530, 2630]);
    expect(page.marginBottom, 3000 - 2180);
  });

  test('negative margins are not moved', () {
    final Builder b = Builder()..body = ps('A', 3);
    b.body += b.sect(top: -500, bottom: -500, parts: <String, String>{'hd': ps('H', 6), 'fd': ps('F', 6)});
    final WoPage page = b.layout().pages.single;
    expect(page.marginTop, 500);
    expect(page.marginBottom, 500);
  });

  test('very high headers and footers show two fifths of the page', () {
    // 23 lines fit (2300 of 2400 twips) …
    final Builder b = Builder()..body = ps('A', 1);
    b.body += b.sect(parts: <String, String>{'hd': ps('H', 23)});
    expect(b.layout().pages.single.header!.lines, hasLength(23));
    // … 15 + 10 lines do not
    final Builder c = Builder()..body = ps('A', 1);
    c.body += c.sect(parts: <String, String>{'hd': ps('H', 15), 'fd': ps('F', 10)});
    final WoPage page = c.layout().pages.single;
    expect(page.header!.lines, hasLength(12));
    expect(tops(page.footer).last, 2700);
    // no space for the text at all: it goes on, a line on each page at least
    final Builder d = Builder()..body = ps('A', 3);
    d.body += d.sect(parts: <String, String>{'hd': ps('H', 100), 'fd': ps('F', 100)});
    final WoPage high = d.layout().pages.first;
    expect(texts(high.footer).first, 'F1');
    expect(high.lines, isNotEmpty);
    expect(high.lines.first.y, 1400);
  });

  test('first page, even pages and the headers of the section before', () {
    WoDocumentLayout make(String settings) {
      final Builder b = Builder();
      b.section('A', 41, b.sect(parts: <String, String>{'hd': p('Ad')}, extra: '<w:titlePg/>'));
      b.section('B', 41, b.sect(parts: <String, String>{'hf': p('Bf'), 'he': p('Be')}, extra: '<w:titlePg/>'));
      b.section('C', 21, b.sect(extra: '<w:titlePg/>'));
      b.body += '${ps('D', 21)}${b.sect(parts: <String, String>{'hd': p('Dd')})}';
      return b.layout(settings: settings);
    }

    List<String> headers(WoDocumentLayout l) =>
        <String>[for (final WoPage page in l.pages) texts(page.header).single];
    expect(headers(make('')), <String>['none', 'Ad', 'Ad', 'Bf', 'Ad', 'Ad', 'Bf', 'Ad', 'Dd', 'Dd']);
    // no header for even pages in the first section
    expect(headers(make('<w:evenAndOddHeaders/>')),
        <String>['none', 'none', 'Ad', 'Bf', 'Ad', 'Be', 'Bf', 'Be', 'Dd', 'Be']);
  });

  test('page numbers start again; empty pages between two odd or even ones', () {
    List<int> numbers(String settings) {
      final Builder b = Builder();
      b.section('A', 1, b.sect(parts: <String, String>{'hd': p('H')}));
      b.section('B', 1, b.sect(type: 'oddPage')); // 2 is empty
      b.section('C', 1, b.sect(type: 'oddPage', extra: '<w:pgNumType w:start="2"/>')); // 3, not 2
      b.section('D', 1, b.sect(extra: '<w:pgNumType w:start="7"/>'));
      b.section('E', 1, b.sect(type: 'continuous', extra: '<w:pgNumType w:start="50"/>'));
      b.body += '${ps('F', 1)}${b.sect()}';
      final WoDocumentLayout l = b.layout(settings: settings);
      expect(<int>[for (final WoPage page in l.pages) page.number],
          <int>[for (int i = 1; i <= l.pages.length; i++) i]);
      for (final WoPage page in l.pages) {
        expect(page.header == null, page.isEmpty);
      }
      return <int>[for (final WoPage page in l.pages) page.isEmpty ? -page.pageNumber : page.pageNumber];
    }

    expect(numbers(''), <int>[1, -2, 3, 3, 7, 51]);
    expect(numbers('<w:evenAndOddHeaders/>'), <int>[1, -2, 3, -4, 3, -4, 7, -8, 51]);
  });

  test('page number fields', () {
    final Builder b = Builder();
    final String fields = pf('${field('PAGE')}${run(' of ')}${field('NUMPAGES', '')}${run(' in ')}'
        '${field('SECTIONPAGES')}${run(' s ')}${field('SECTION')}');
    b.section('A', 25, b.sect(parts: <String, String>{'hd': fields}, extra: '<w:pgNumType w:fmt="lowerRoman"/>'));
    b.body += '${ps('B', 1)}${b.sect(parts: <String, String>{
          'fd': pf('${field(r'PAGE \* ROMAN')} ${run(' ')}${field(r'PAGE \* alphabetic')}${run(' ')}'
              '${field(r'PAGE \# "000"')}${run(' ')}${field(r'PAGE \* ArabicDash')}${run(' ')}${field('DATE', 'today')}'
              '<w:fldSimple w:instr=" NUMPAGES ">${run('77')}</w:fldSimple>'),
        })}';
    final WoDocumentLayout l = b.layout();
    expect(<String>[for (final WoPage page in l.pages) texts(page.header).single],
        <String>['i of 3 in 2 s 1', 'ii of 3 in 2 s 1', '3 of 3 in 1 s 2']);
    expect(texts(l.pages[2].footer).single, 'III c 003 - 3 - today3');
  });

  test('a field in the instruction of another one is not shown', () {
    final Builder b = Builder()..body = ps('A', 1);
    b.body += b.sect(parts: <String, String>{
      'hd': pf('<w:r><w:fldChar w:fldCharType="begin"/><w:instrText> = </w:instrText></w:r>${field('PAGE')}'
          '<w:r><w:instrText> + 1</w:instrText><w:fldChar w:fldCharType="separate"/><w:t>2</w:t>'
          '<w:fldChar w:fldCharType="end"/><w:t> and </w:t></w:r>${field('PAGE')}'),
    });
    expect(texts(b.layout().pages.single.header).single, '2 and 1');
  });

  test('tables in headers', () {
    final Builder b = Builder()..body = ps('A', 1);
    b.body += b.sect(parts: <String, String>{
      'hd': '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="2000"/></w:tblGrid><w:tr>'
          '<w:tc>${p('left')}</w:tc><w:tc>${pf(field('PAGE'))}</w:tc></w:tr></w:tbl>${ps('H', 3)}',
    });
    final WoPage page = b.layout().pages.single;
    expect(texts(page.header), <String>['left', '1', 'H1', 'H2', 'H3']);
    expect(page.header!.cells, hasLength(2));
    expect(page.header!.cells.first.y, 200);
    expect(tops(page.header), <int>[200, 200, 300, 400, 500]);
    expect(page.marginTop, 600);
    expect(page.cells, isEmpty);
  });

  test('a new job shows the page count of the one before until it is done', () {
    final Builder b = Builder()..body = ps('A', 60);
    b.body += b.sect(parts: <String, String>{'hd': pf('${field('PAGE')}${run('/')}${field('NUMPAGES')}')});
    final WoDocument document = WoDocument.read(b.build());
    final WoLayoutJob first = WoLayoutJob(document);
    while (!first.step(1)) {}
    final WoLayoutJob second = WoLayoutJob(document, reuse: first)..step(5);
    expect(texts(second.pages.single.header).single, '1/3');
    while (!second.step(5)) {}
    expect(second.layout.describe(boxes: true), first.layout.describe(boxes: true));
    expect(texts(second.pages.last.header).single, '3/3');
    // the caret does not go into the headers
    expect(WoTextMap(second.pages).paragraphs, hasLength(60));
  });

  test('a long document', () {
    final Builder b = Builder()..body = ps('A', 20000);
    b.body += b.sect(parts: <String, String>{'hd': pf('${field('PAGE')}${run('/')}${field('NUMPAGES')}')});
    final WoDocument document = WoDocument.read(b.build());
    final WoLayoutJob first = WoLayoutJob(document);
    while (!first.step(1000)) {}
    expect(texts(first.pages.last.header).single, '1000/1000');
    final Stopwatch watch = Stopwatch()..start();
    final WoLayoutJob second = WoLayoutJob(document, reuse: first);
    while (!second.step(1000)) {}
    printOnFailure('${watch.elapsedMilliseconds} ms');
    expect(watch.elapsedMilliseconds, lessThan(3000));
  });

  group('the caret in headers and footers', () {
    String field(String code, String result) =>
        '<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText> $code </w:instrText></w:r>'
        '<w:r><w:fldChar w:fldCharType="separate"/></w:r>${run(result)}<w:r><w:fldChar w:fldCharType="end"/></w:r>';
    String para(String content) => '<w:p><w:pPr>$exact</w:pPr>$content</w:p>';

    // 12 pages with a header and a table in the footer
    List<WoPage> pages(String code, String result) {
      final Builder b = Builder();
      final String sect = b.sect(parts: <String, String>{
        'hd': '${para('${run('ab')}${field(code, result)}${run('cd')}')}${p('second')}',
        'fd': '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid><w:tr>'
            '<w:tc>${p('one')}</w:tc><w:tc>${p('two')}</w:tc></w:tr></w:tbl>${p('three')}',
      });
      b.body = '${ps('b', 240)}$sect';
      return b.layout().pages;
    }

    test('goes over a page number, whatever its length', () {
      for (final (String code, String result, int page) in const <(String, String, int)>[
        ('PAGE', '9', 11), ('PAGE', '123', 2), ('PAGE', '10', 10), (r'PAGE \* ArabicDash', '- 3 -', 11), //
        (r'PAGE \* ArabicDash', '3', 11), (r'PAGE \* ArabicDash', '- 13 -', 11),
      ]) {
        final List<WoPage> all = pages(code, result);
        final WoTextMap map = WoTextMap.story(all, page, all[page].header!);
        expect(map.paragraphs, hasLength(2));
        final int n = result.length;
        final List<int> stops = <int>[];
        final List<int> xs = <int>[];
        WoTextPosition at = map.start!;
        while (at.paragraph == map.start!.paragraph) {
          stops.add(at.offset);
          final WoCaretRect rect = map.caretRect(at)!;
          expect(rect.page, page);
          xs.add(rect.x);
          // a click there finds it again
          expect(map.positionAt(page, rect.x, rect.y + 5), at, reason: '$code $result');
          final WoTextPosition next = map.nextCharacter(at);
          expect(map.previousCharacter(next), at);
          at = next;
        }
        expect(stops, <int>[0, 1, 2, 2 + n, 3 + n, 4 + n]);
        // the field is as wide as the number shown
        for (int i = 1; i < xs.length; i++) {
          expect(xs[i], greaterThan(xs[i - 1]));
        }
        final WoLayoutLine line = all[page].header!.lines.first.line;
        expect(xs.last, 1000 + line.boxes.last.x + line.boxes.last.width);
        expect(map.clamp(WoTextPosition(map.start!.paragraph, 3)).offset, n > 1 ? 2 : 3);
      }
    });

    test('stays in the header or footer of its page', () {
      final List<WoPage> all = pages('PAGE', '1');
      final WoTextMap map = WoTextMap.story(all, 3, all[3].footer!);
      expect(<String>[for (final WoParagraph q in map.paragraphs) q.text], <String>['one', 'two', 'three']);
      final WoTextPosition two = WoTextPosition(map.paragraphs[1], 1);
      expect(map.lineAbove(two, 2100), isNull);
      expect(map.lineBelow(two, 2100)!.paragraph.text, 'three');
      expect(map.lineBelow(map.end!, 1000), isNull);
      expect(map.nextCharacter(map.end!), map.end);
      expect(map.positionAt(4, 1000, 2900), isNull);
      expect(map.positionAt(3, 2200, all[3].footer!.lines[1].y + 10)!.paragraph.text, 'two');
      expect(map.selectionRects(map.start!, map.end!, 3), hasLength(3));
      expect(map.selectionRects(map.start!, map.end!, 2), isEmpty);
      expect(all[3].footer!.part, startsWith('word/footer'));
    });
  });
}
