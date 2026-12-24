// The commands for links. Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/link_edits.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

void main() {
  late WoDocument document;
  late WoHistory history;

  setUp(() {
    document = WoDocument.blank();
    history = WoHistory(document);
    history.apply(WoInsertText(document.paragraphs.first, 0, 'one two'));
    history.apply(WoSplitParagraph(document.paragraphs.first, 7));
    history.apply(WoInsertText(document.paragraphs.last, 0, 'three'));
  });

  WoViewSelection select(int p, int from, int q, int to) {
    final WoLayoutJob job = WoLayoutJob(document);
    while (!job.step(1000)) {}
    return (
      map: WoTextMap(job.pages),
      anchor: WoTextPosition(document.paragraphs.elementAt(p), from),
      caret: WoTextPosition(document.paragraphs.elementAt(q), to),
    );
  }

  List<String> links() => <String>[
        for (final WoParagraph p in document.paragraphs)
          for (final WoLink l in document.linksOf(p)) '${p.text.substring(l.start, l.end)}>${l.url}',
      ];

  test('typed addresses', () {
    expect(woUrlOf('x.org/a'), 'https://x.org/a');
    expect(woUrlOf(' http://x.org '), 'http://x.org');
    expect(woUrlOf('me@x.org'), 'mailto:me@x.org');
    expect(woUrlOf('localhost:8080/a'), 'https://localhost:8080/a');
    for (final String bad in <String>['', 'a b', 'javascript:alert(1)', 'file:///x']) {
      expect(woUrlOf(bad), isNull, reason: bad);
    }
  });

  test('make, change at the caret, remove, undo', () {
    woSetLink(history, select(0, 7, 0, 4), url: 'https://x.org');
    expect(links(), <String>['two>https://x.org']);
    expect(woLinkPlaceOf(document, select(0, 5, 0, 5)).text, 'two');
    final WoTextSelection s = woSetLink(history, select(0, 5, 0, 5), url: 'https://y.org', text: '2')!;
    expect(links(), <String>['2>https://y.org']);
    expect(s.caret.offset, 5);
    expect(woRemoveLink(history, select(0, 0, 0, 0)), isNull);
    expect(woRemoveLink(history, select(0, 4, 0, 4))!.caret.offset, 4);
    expect(links(), isEmpty);
    history.undo();
    history.undo();
    expect(links(), <String>['two>https://x.org']);
    history.undo();
    expect(links(), isEmpty);
    expect(document.text, 'one two\nthree');
  });

  test('nothing selected: the address is the text; several paragraphs are one step', () {
    woSetLink(history, select(1, 5, 1, 5), url: 'https://x.org');
    expect(links(), <String>['https://x.org>https://x.org']);
    history.undo();
    expect(woLinkPlaceOf(document, select(0, 4, 1, 5)).text, isNull);
    woSetLink(history, select(0, 4, 1, 5), url: 'https://x.org', text: 'ignored');
    expect(links(), <String>['two>https://x.org', 'three>https://x.org']);
    expect(woLinkPlaceOf(document, select(0, 0, 0, 4)).text, 'one');
    woRemoveLink(history, select(0, 0, 1, 5));
    expect(links(), isEmpty);
    history.undo();
    history.undo();
    expect(links(), isEmpty);
  });
}
