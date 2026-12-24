import 'package:test/test.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

class _Window extends WoHistoryHost implements WoSelectionHost {
  _Window(super.history);

  @override
  WoTextSelection? selection;

  @override
  void select(WoTextSelection selection) => this.selection = selection;

  @override
  void edit(void Function() change) {
    final WoKeptSelection kept = WoKeptSelection(history.document, selection);
    change();
    selection = kept.restore();
  }
}

void main() {
  late WoDocument document;
  late _Window window;
  late WoCommandRegistry registry;

  Future<void> call(String id, [Map<String, Object?> json = const <String, Object?>{}]) async {
    final WoCommandResult result = await registry.call(id, json, grant: WoGrant.edit);
    expect(result.isOk, isTrue, reason: '$id: ${result.message}');
  }

  String id(int i) => document.paragraphs.elementAt(i).paraId!;

  // the selection as (paragraph, offset) of anchor and caret
  (int, int, int, int) now() {
    final List<WoParagraph> all = document.paragraphs.toList();
    final WoTextSelection s = window.selection!;
    return (all.indexOf(s.anchor.paragraph), s.anchor.offset, all.indexOf(s.caret.paragraph), s.caret.offset);
  }

  setUp(() async {
    document = WoDocument.blank();
    window = _Window(WoHistory(document));
    registry = WoCommandRegistry()..addAll(woDocumentCommands(window));
    await call('doc.insert_text', <String, Object?>{'paragraph': id(0), 'text': 'one\ntwo three\nfour'});
    await call('doc.select', <String, Object?>{'paragraph': id(1), 'start': 4, 'end': 7});
  });

  test('stays on its text', () async {
    expect(now(), (1, 4, 1, 7));
    await call('doc.insert_text', <String, Object?>{'paragraph': id(1), 'offset': 0, 'text': 'and '});
    expect(now(), (1, 8, 1, 11));
    await call('doc.insert_text', <String, Object?>{'paragraph': id(1), 'text': ' end'});
    expect(now(), (1, 8, 1, 11));
    await call('doc.insert_paragraphs', <String, Object?>{'after': id(0), 'text': 'a\nb'});
    expect(now(), (3, 8, 3, 11));
    await call('doc.undo');
    await call('doc.undo');
    await call('doc.undo');
    expect(now(), (1, 4, 1, 7));
    await call('doc.format_text', <String, Object?>{'paragraph': id(0), 'endParagraph': id(2), 'bold': true});
    expect(now(), (1, 4, 1, 7));
  });

  test('its text is deleted', () async {
    await call('doc.delete_text', <String, Object?>{'paragraph': id(1), 'start': 3, 'end': 6});
    expect(document.paragraphs.elementAt(1).text, 'tworee');
    expect(now(), (1, 3, 1, 4));
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(1)});
    expect(now(), (0, 3, 0, 3));
    await call('doc.delete_paragraphs', <String, Object?>{'paragraph': id(0)});
    expect(now(), (0, 0, 0, 0));
  });

  test('is told', () async {
    final Map<String, Object?> data = (await registry.call('doc.selection', <String, Object?>{}, grant: WoGrant.edit)).data;
    expect(data['anchor'], <String, Object?>{'paragraph': id(1), 'offset': 4});
    expect(data['caret'], <String, Object?>{'paragraph': id(1), 'offset': 7});
    expect((await registry.call('doc.redo', <String, Object?>{}, grant: WoGrant.edit)).error, WoCommandError.notEnabled);
  });
}
