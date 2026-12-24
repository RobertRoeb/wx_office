// Links: finding, making, changing and removing them, and in fragments.

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:xml/xml.dart';

void main() {
  WoDocument blank(String text) {
    final WoDocument d = WoDocument.blank();
    d.apply(WoInsertText(d.paragraphs.first, 0, text));
    return d;
  }

  WoParagraph p(WoDocument d, [int i = 0]) => d.paragraphs.elementAt(i);
  String xml(WoDocument d, [int i = 0]) => d.package
      .xmlOf(d.mainPart)
      .rootElement
      .descendantElements
      .where((XmlElement e) => e.name.local == 'p')
      .elementAt(i)
      .toXmlString();
  List<(int, int, String?)> links(WoDocument d, [int i = 0]) =>
      <(int, int, String?)>[for (final WoLink l in d.linksOf(p(d, i))) (l.start, l.end, l.url)];

  test('make, save, read, undo', () {
    final WoDocument d = blank('See the page now');
    final String before = xml(d);
    final WoChange change = d.apply(WoSetLink(p(d), 8, 12, url: ' https://x.org/ä b?q=1&r=%20 '));
    expect(links(d), <(int, int, String?)>[(8, 12, 'https://x.org/%C3%A4%20b?q=1&r=%20')]);
    expect(p(d).text, 'See the page now');
    final WoDocument again = WoDocument.read(d.save());
    expect(links(again), links(d));
    final WoRun run = p(again).runs.elementAt(1);
    expect(again.formats.runFormat(p(again), run).underline, 'single');
    expect(again.formats.runFormat(p(again), run).color, '0563C1');
    change.undo();
    expect(xml(d), before);
    change.redo();
    expect(links(d).single.$1, 8);
  });

  test('an equal address uses its relationship again', () {
    final WoDocument d = blank('one two');
    d.apply(WoSetLink(p(d), 0, 3, url: 'https://x.org'));
    d.apply(WoSetLink(p(d), 4, 7, url: 'https://x.org'));
    expect(d.package.relationshipsOf(d.mainPart).where((WoRelationship r) => r.isExternal), hasLength(1));
  });

  test('new text, insertion, and text needed', () {
    final WoDocument d = blank('one two');
    d.apply(WoSetLink(p(d), 0, 3, url: 'https://x.org', text: 'first'));
    expect((p(d).text, links(d).single.$2), ('first two', 5));
    d.apply(WoSetLink(p(d), 9, 9, url: 'https://y.org', text: ' more'));
    expect((p(d).text, links(d).last), ('first two more', (9, 14, 'https://y.org')));
    expect(() => d.apply(WoSetLink(p(d), 6, 6, url: 'https://x.org')), throwsA(isA<WoDocxException>()));
  });

  test('change, remove a part, remove all', () {
    final WoDocument d = blank('abcdef');
    d.apply(WoSetLink(p(d), 0, 6, url: 'https://x.org'));
    d.apply(WoSetLink(p(d), 0, 6, url: 'https://y.org'));
    expect(links(d), <(int, int, String?)>[(0, 6, 'https://y.org')]);
    d.apply(WoSetLink(p(d), 2, 4));
    expect(links(d), <(int, int, String?)>[(0, 2, 'https://y.org'), (4, 6, 'https://y.org')]);
    d.apply(WoSetLink(p(d), 0, 6));
    expect(links(d), isEmpty);
    expect(xml(d), isNot(contains('rStyle')));
    expect(p(d).text, 'abcdef');
  });

  test('typing at the edges stays outside, inside it is in the link', () {
    final WoDocument d = blank('link');
    d.apply(WoSetLink(p(d), 0, 4, url: 'https://x.org'));
    d.apply(WoInsertText(p(d), 4, ' b'));
    d.apply(WoInsertText(p(d), 0, 'a '));
    d.apply(WoInsertText(p(d), 4, 'XX'));
    expect(p(d).text, 'a liXXnk b');
    expect(links(d).single, (2, 8, 'https://x.org'));
    expect(d.formats.runFormat(p(d), p(d).runs.last).underline, isNull);
    expect(d.linkAt((paragraph: p(d), offset: 8))?.start, 2);
    expect(d.linkAt((paragraph: p(d), offset: 9)), isNull);
  });

  test('to a heading', () {
    final WoDocument d = blank('go');
    d.apply(WoSplitParagraph(p(d), 2));
    d.apply(WoInsertText(p(d, 1), 0, 'Head'));
    d.apply(WoSetParagraphStyle((paragraph: p(d, 1), offset: 0), (paragraph: p(d, 1), offset: 0), 'Heading 1'));
    expect(d.headings.single.level, 1);
    final String before = xml(d, 1);
    final WoChange change = d.apply(WoSetLink(p(d), 0, 2, heading: p(d, 1)));
    expect(d.linkTargetAt((paragraph: p(d), offset: 1))?.paragraph, p(d, 1));
    expect(d.paragraphOfBookmark(d.linksOf(p(d)).single.anchor!), p(d, 1));
    // the bookmark is used again
    final String marked = xml(d, 1);
    d.apply(WoSetLink(p(d), 0, 2, heading: p(d, 1)))
      ..undo()
      ..redo()
      ..undo();
    expect(xml(d, 1), marked);
    change.undo();
    expect(xml(d, 1), before);
  });

  test('HYPERLINK fields', () {
    final WoDocument d = blank('ab');
    final XmlElement e = d.package
        .xmlOf(d.mainPart)
        .rootElement
        .descendantElements
        .firstWhere((XmlElement e) => e.name.local == 'r');
    XmlNode run(String content) => XmlDocument.parse('<w:p xmlns:w="$woNsW"><w:r>$content</w:r></w:p>').rootElement.firstElementChild!.copy();
    e.parent!.children.insertAll(e.parent!.children.indexOf(e) + 1, <XmlNode>[
      run('<w:fldChar w:fldCharType="begin"/>'),
      run('<w:instrText xml:space="preserve"> HYPERLINK "https://x.org/a" \\l "there" </w:instrText>'),
      run('<w:fldChar w:fldCharType="separate"/>'),
      run('<w:t>link</w:t>'),
      run('<w:fldChar w:fldCharType="end"/>'),
      run('<w:t>c</w:t>'),
    ]);
    final WoLink link = d.linksOf(p(d)).single;
    expect((link.start, link.end, link.url, link.anchor), (2, 6, 'https://x.org/a', 'there'));
    d.apply(WoSetLink(p(d), 2, 6, url: 'https://y.org'));
    expect(links(d).single, (2, 6, 'https://y.org'));
    expect((p(d).text, xml(d).contains('fldChar')), ('ablinkc', false));
  });

  test('only safe addresses are opened', () {
    for (final String url in <String>['http://a', 'HTTPS://a.b', 'mailto:a@b.c', 'tel:1']) {
      expect(woIsSafeUrl(url), isTrue, reason: url);
    }
    for (final String url in <String>['javascript:alert(1)', 'file:///etc/passwd', 'data:text/html,x', 'x.org', '']) {
      expect(woIsSafeUrl(url), isFalse, reason: url);
    }
  });

  test('copied links', () async {
    final WoDocument d = blank('a link b');
    d.apply(WoSetLink(p(d), 2, 6, url: 'https://x.org/?a=1&b=2'));
    final WoFragment f = d.copyFragment((paragraph: p(d), offset: 3), (paragraph: p(d), offset: 8));
    expect(f.toHtml(), contains('<a href="https://x.org/?a=1&amp;b=2">'));
    for (final WoFragment copy in <WoFragment>[f, WoFragment.fromXml(f.toXml()), (await woFragmentFromHtml(f.toHtml()))!]) {
      final WoDocument other = blank('12');
      other.apply(WoInsertFragment(p(other), 1, copy));
      final WoDocument read = WoDocument.read(other.save());
      expect(p(read).text, '1ink b2');
      expect(links(read), <(int, int, String?)>[(1, 4, 'https://x.org/?a=1&b=2')]);
      expect(read.formats.runFormat(p(read), p(read).runs.elementAt(1)).underline, 'single');
    }
    expect((await woFragmentFromHtml('<a href="javascript:x()">a</a>'))!.toXml(), isNot(contains('hyperlink')));
  });
}
