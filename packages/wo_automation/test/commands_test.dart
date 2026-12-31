import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

typedef Json = Map<String, Object?>;

void main() {
  late WoDocument document;
  late WoHistory history;
  late WoCommandRegistry registry;

  void open(WoDocument d) {
    document = d;
    history = WoHistory(d);
    registry = WoCommandRegistry()..addAll(woDocumentCommands(WoHistoryHost(history)));
  }

  setUp(() => open(WoDocument.blank(random: Random(1))));

  Future<Json> call(String id, [Json json = const <String, Object?>{}]) async {
    final WoCommandResult result = await registry.call(id, json, grant: WoGrant.edit);
    expect(result.isOk, isTrue, reason: '$id: ${result.message}');
    return result.data;
  }

  Future<WoCommandError?> error(String id, [Json json = const <String, Object?>{}]) async =>
      (await registry.call(id, json, grant: WoGrant.edit)).error;

  String id(int i) => document.paragraphs.elementAt(i).paraId!;
  List<Json> list(Object? value) => (value! as List<Object?>).cast<Json>();

  Future<void> fill() => call('doc.insert_text', <String, Object?>{'paragraph': id(0), 'text': 'Title\nThe deep lake\nThe end'});

  test('text is inserted and read, ids stay', () async {
    final String first = id(0);
    await fill();
    expect(document.text, 'Title\nThe deep lake\nThe end');
    final Json read = await call('doc.read', <String, Object?>{'count': 2});
    expect(read['total'], 3);
    expect(read['next'], id(2));
    expect(list(read['paragraphs']).first, <String, Object?>{'paragraph': first, 'text': 'Title', 'style': 'Normal'});
    final Json rest = await call('doc.read', <String, Object?>{'from': read['next']});
    expect(list(rest['paragraphs']).single['text'], 'The end');
    expect(rest.containsKey('next'), isFalse);
  });

  test('every call is one undo step', () async {
    await fill();
    history.undo();
    expect(document.text, '');
    expect(history.canUndo, isFalse);
  });

  test('paragraphs before and after others, with styles', () async {
    await fill();
    await call('doc.set_style', <String, Object?>{'paragraph': id(0), 'style': 'Heading 1'});
    final String title = id(0);
    final Json after = await call('doc.insert_paragraphs', <String, Object?>{'after': title, 'text': 'one\ntwo'});
    expect(after['paragraphs'], <String>[id(1), id(2)]);
    expect(document.formats.paragraphStyleName(document.paragraphs.elementAt(1)), 'Normal');
    await call('doc.insert_paragraphs', <String, Object?>{'before': id(3), 'text': 'Part', 'style': 'Heading 2'});
    expect(document.text, 'Title\none\ntwo\nPart\nThe deep lake\nThe end');
    final Json top = await call('doc.insert_paragraphs', <String, Object?>{'before': title, 'text': 'Top', 'style': 'Normal'});
    expect(document.text, startsWith('Top\nTitle\none'));
    expect(top['moved'], <String, Object?>{'from': id(0), 'to': id(1)});
    final Json outline = await call('doc.outline');
    expect(list(outline['headings']).map((Json h) => (h['level'], h['text'])), <(int, String)>[(1, 'Title'), (2, 'Part')]);
    expect(await error('doc.insert_paragraphs', <String, Object?>{'text': 'x'}), WoCommandError.invalidParameters);
  });

  test('replacing keeps the formatting of the first character', () async {
    await fill();
    await call('doc.format_text', <String, Object?>{'paragraph': id(1), 'start': 4, 'end': 8, 'bold': true, 'size': 14, 'color': '#ff0000'});
    final Json end = await call('doc.replace_text', <String, Object?>{'paragraph': id(1), 'start': 4, 'end': 8, 'text': 'very cold'});
    expect(document.paragraphs.elementAt(1).text, 'The very cold lake');
    expect(end['end'], <String, Object?>{'paragraph': id(1), 'offset': 13});
    final Json formatting = await call('doc.formatting', <String, Object?>{'paragraph': id(1)});
    final List<Json> pieces = list(formatting['text']);
    expect(pieces.map((Json p) => (p['start'], p['end'], p['bold'])), <(int, int, bool)>[(0, 4, false), (4, 13, true), (13, 18, false)]);
    expect((pieces[1]['size'], pieces[1]['color']), (14, 'FF0000'));
    await call('doc.replace_text', <String, Object?>{'paragraph': id(1), 'text': 'a\nb'});
    expect(document.text, 'Title\na\nb\nThe end');
    await call('doc.replace_text', <String, Object?>{'paragraph': id(1), 'text': ''});
    expect(document.text, 'Title\n\nb\nThe end');
  });

  test('replacing with recorded changes', () async {
    await fill();
    document.apply(WoSetTracking(true, caret: (paragraph: document.paragraphs.first, offset: 0)));
    final Json end = await call('doc.replace_text', <String, Object?>{'paragraph': id(1), 'start': 4, 'end': 8, 'text': 'very cold'});
    expect(document.paragraphs.elementAt(1).text, 'The very cold lake');
    expect(end['end'], <String, Object?>{'paragraph': id(1), 'offset': 13});
    document.apply(WoResolveChanges.all((paragraph: document.paragraphs.first, offset: 0), accept: false));
    expect(document.text, 'Title\nThe deep lake\nThe end');
  });

  test('replace all, find and delete', () async {
    await fill();
    expect((await call('doc.replace_all', <String, Object?>{'text': 'the', 'replacement': 'a'}))['count'], 2);
    expect(document.text, 'Title\nA deep lake\nA end');
    final Json found = await call('doc.find', <String, Object?>{'text': 'e', 'limit': 1});
    expect((found['total'], list(found['matches']).length), (5, 1));
    await call('doc.delete_text', <String, Object?>{'paragraph': id(0), 'start': 2, 'endParagraph': id(1), 'end': 7});
    expect(document.text, 'Tilake\nA end');
  });

  test('deleting paragraphs leaves the others as they are', () async {
    await fill();
    await call('doc.set_style', <String, Object?>{'paragraph': id(2), 'style': 'Heading 1'});
    final String last = id(2);
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(0), 'endParagraph': id(1)});
    expect((document.text, id(0)), ('The end', last));
    expect(document.formats.paragraphStyleName(document.paragraphs.single)!.toLowerCase(), 'heading 1');
    history.undo();
    expect(document.text, 'Title\nThe deep lake\nThe end');
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': last});
    expect(document.text, 'Title\nThe deep lake');
    history.undo();
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(0), 'endParagraph': id(2)});
    expect(document.text, '');
  });

  test('comments: on deleted paragraphs they go, partly deleted ones stay', () async {
    await fill();
    final String a = (await call('doc.add_comment', <String, Object?>{'paragraph': id(1), 'text': 'only here'}))['comment']! as String;
    final String b = (await call('doc.add_comment',
        <String, Object?>{'paragraph': id(1), 'start': 4, 'endParagraph': id(2), 'end': 3, 'text': 'both'}))['comment']! as String;
    await call('doc.answer_comment', <String, Object?>{'comment': b, 'text': 'Yes'});
    await call('doc.resolve_comment', <String, Object?>{'comment': b});
    expect(<String>{a, b}, hasLength(2));
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(1)});
    final Json left = list((await call('doc.comments'))['comments']).single;
    expect((left['comment'], left['resolved'], list(left['answers']).single['text']), (b, true, 'Yes'));
    expect(left['start'], <String, Object?>{'paragraph': id(1), 'offset': 0});
    expect(left['end'], <String, Object?>{'paragraph': id(1), 'offset': 3});
    history.undo();
    expect(document.commentThreads, hasLength(2));
    await call('doc.delete_comment', <String, Object?>{'comment': a});
    expect(await error('doc.resolve_comment', <String, Object?>{'comment': a}), WoCommandError.notFound);
  });

  test('lists, paragraph formatting, links, notes', () async {
    await fill();
    await call('doc.set_list', <String, Object?>{'paragraph': id(1), 'endParagraph': id(2), 'kind': 'number', 'level': 2});
    final List<Json> read = list((await call('doc.read'))['paragraphs']);
    expect(read[1]['list'], <String, Object?>{'kind': 'number', 'level': 2, 'label': '1a.'});
    await call('doc.set_list', <String, Object?>{'paragraph': id(1), 'endParagraph': id(2), 'kind': 'none'});
    await call('doc.format_paragraphs', <String, Object?>{'paragraph': id(1), 'alignment': 'justify', 'spaceAfter': 6, 'lineSpacing': 1.5, 'keepWithNext': true, 'widowControl': false});
    final Json f = await call('doc.formatting', <String, Object?>{'paragraph': id(1)});
    expect((f['alignment'], f['spaceAfter'], f['lineSpacing'], f['list']), ('justify', 6, 1.5, null));
    expect((f['keepWithNext'], f['keepLines'], f['pageBreakBefore'], f['widowControl']), (true, false, false, false));

    await call('doc.set_link', <String, Object?>{'paragraph': id(1), 'start': 9, 'end': 13, 'url': 'https://example.org/'});
    expect(list((await call('doc.formatting', <String, Object?>{'paragraph': id(1)}))['links']).single,
        <String, Object?>{'start': 9, 'end': 13, 'url': 'https://example.org/'});
    expect(await error('doc.set_link', <String, Object?>{'paragraph': id(1), 'url': 'javascript:x'}), WoCommandError.invalidParameters);

    final String note = (await call('doc.insert_note', <String, Object?>{'paragraph': id(0), 'text': 'See'}))['note']! as String;
    await call('doc.insert_text', <String, Object?>{'paragraph': note, 'text': ' below'});
    final Json n = list((await call('doc.notes'))['notes']).single;
    expect(n['reference'], <String, Object?>{'paragraph': id(0), 'offset': 5});
    expect(list(n['paragraphs']).single['text'], contains('See below'));
    expect(list((await call('doc.read', <String, Object?>{'part': 'notes'}))['paragraphs']), hasLength(1));
  });

  test('a table is inserted with its text, and changed', () async {
    await fill();
    final Json made = await call('doc.insert_table', <String, Object?>{
      'after': id(1),
      'headerRow': true,
      'cells': <Object?>[
        <Object?>['Year', 'Depth'],
        <Object?>['2024', '80\n81'],
      ],
    });
    expect(document.text, 'Title\nThe deep lake\nYear\nDepth\n2024\n80\n81\nThe end');
    expect(made['next'], id(7));
    history.undo();
    expect(document.text, 'Title\nThe deep lake\nThe end');
    history.redo();
    final List<Json> read = list((await call('doc.read'))['paragraphs']);
    expect(read[5]['cell'], <String, Object?>{'table': 1, 'row': 2, 'column': 2});
    expect(read[0].containsKey('cell'), isFalse);
    await call('doc.edit_table', <String, Object?>{'paragraph': id(4), 'action': 'insertRowsBelow'});
    final Json table = list((await call('doc.tables'))['tables']).single;
    expect((table['columns'], (table['rows']! as List<Object?>).length), (2, 3));
    expect(await error('doc.edit_table', <String, Object?>{'paragraph': id(0), 'action': 'deleteTable'}), WoCommandError.failed);
    expect(await error('doc.insert_table', <String, Object?>{'after': id(0), 'cells': <Object?>[<Object?>['a'], <Object?>[]]}),
        WoCommandError.invalidParameters);
    expect(WoDocument.read(document.save()).text, document.text);
  });

  test('behind a table at the end is an empty paragraph, not a list item or heading', () async {
    await fill();
    await call('doc.set_list', <String, Object?>{'paragraph': id(2), 'kind': 'number'});
    const List<Object?> cells = <Object?>[<Object?>['a']];
    final Json made = await call('doc.insert_table', <String, Object?>{'after': id(2), 'cells': cells});
    final Json next = list((await call('doc.read', <String, Object?>{'from': made['next']}))['paragraphs']).single;
    expect(next, <String, Object?>{'paragraph': id(4), 'text': '', 'style': 'Normal'});
    history.undo();
    await call('doc.set_list', <String, Object?>{'paragraph': id(2), 'kind': 'none'});
    await call('doc.set_style', <String, Object?>{'paragraph': id(2), 'style': 'Heading 1'});
    await call('doc.insert_table', <String, Object?>{'after': id(2), 'cells': cells});
    expect(document.formats.paragraphStyleName(document.paragraphs.last), 'Normal');
  });

  test('errors change nothing', () async {
    await fill();
    final int version = history.version;
    expect(await error('doc.insert_text', <String, Object?>{'paragraph': '00000000', 'text': 'x'}), WoCommandError.notFound);
    expect(await error('doc.insert_text', <String, Object?>{'paragraph': id(0), 'offset': 99, 'text': 'x'}), WoCommandError.invalidParameters);
    expect(await error('doc.insert_text', <String, Object?>{'paragraph': id(0), 'text': 'ok\nbad\u0001'}), WoCommandError.failed);
    expect(await error('doc.set_style', <String, Object?>{'paragraph': id(0), 'style': 'No such'}), WoCommandError.failed);
    expect(await error('doc.format_text', <String, Object?>{'paragraph': id(0)}), WoCommandError.invalidParameters);
    expect(await error('doc.format_text', <String, Object?>{'paragraph': id(0), 'color': 'red'}), WoCommandError.invalidParameters);
    expect((history.version, document.text), (version, 'Title\nThe deep lake\nThe end'));
  });

  test('an edit with an old version is refused', () async {
    final int read = (await call('doc.read'))['version']! as int;
    await fill();
    final Json edit = <String, Object?>{'paragraph': id(0), 'offset': 0, 'text': 'x', 'version': read};
    expect(await error('doc.insert_text', edit), WoCommandError.conflict);
    await call('doc.insert_text', <String, Object?>{...edit, 'version': history.version});
    expect(document.text, startsWith('xTitle'));
  });

  test('a paragraph that ends a section is not deleted', () async {
    await fill();
    history.apply(WoInsertBreak.section(document.paragraphs.elementAt(1), 0));
    final int ends = document.sections.first.blocks.length - 1;
    expect(await error('doc.delete_paragraphs', <String, Object?>{'paragraph': id(ends)}), WoCommandError.failed);
  });

  // Random commands on real documents: whatever happens, undoing all of it
  // gives the text back, and the document can be saved and read.
  final Directory corpus = Directory('../../test/corpus');
  for (final File file in corpus.listSync(recursive: true).whereType<File>().where((File f) => f.path.endsWith('.docx'))) {
    for (final bool track in <bool>[false, true]) {
      test('random edits${track ? ' recorded' : ''}: ${file.uri.pathSegments.last}', () async {
        final WoDocument d;
        try {
          d = WoDocument.read(file.readAsBytesSync(), random: Random(2));
        } on WoDocxException {
          return; // (made to be refused)
        }
        open(d);
        if (track) d.apply(WoSetTracking(true, caret: (paragraph: d.paragraphs.first, offset: 0)));
        final Random random = Random(3);
        final String before = document.text;
        int done = 0;
        await call('doc.read');
        for (int i = 0; i < 40; i++) {
          final int n = document.paragraphs.length;
          final int at = random.nextInt(n);
          final WoParagraph p = document.paragraphs.elementAt(at);
          final String first = p.paraId!;
          final String last = id(min(n - 1, at + random.nextInt(3)));
          final int start = random.nextInt(p.text.length + 1);
          final (String, Json) command = switch (random.nextInt(9)) {
            0 => ('doc.insert_text', <String, Object?>{'paragraph': first, 'offset': start, 'text': 'new\ntext'}),
            1 => ('doc.insert_paragraphs', <String, Object?>{'before': first, 'text': 'one\ntwo', 'style': 'Heading 2'}),
            2 => ('doc.insert_paragraphs', <String, Object?>{'after': first, 'text': 'three'}),
            3 => ('doc.replace_text', <String, Object?>{'paragraph': first, 'start': start, 'text': 'a\nb'}),
            4 => ('doc.delete_paragraphs', <String, Object?>{'paragraph': first, 'endParagraph': last}),
            5 => ('doc.delete_text', <String, Object?>{'paragraph': first, 'start': start, 'endParagraph': last}),
            6 => ('doc.format_text', <String, Object?>{'paragraph': first, 'endParagraph': last, 'italic': true}),
            7 => ('doc.set_list', <String, Object?>{'paragraph': first, 'endParagraph': last, 'kind': 'bullet', 'level': 3}),
            _ => ('doc.insert_table', <String, Object?>{'after': first, 'cells': <Object?>[<Object?>['a', 'b']]}),
          };
          final WoCommandResult result = await registry.call(command.$1, command.$2, grant: WoGrant.edit);
          // refused by the model, or by nothing else
          if (result.isOk) {
            done++;
          } else {
            expect(result.error, WoCommandError.failed);
            expect(result.message, isNot(contains('Error')), reason: '${command.$1} ${command.$2}');
          }
        }
        expect(done, greaterThan(10));
        expect(WoDocument.read(document.save()).text, document.text);
        while (history.canUndo) {
          history.undo();
        }
        expect(document.text, before);
      });
    }
  }
}
