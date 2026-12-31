// The commands for tracked changes: going to them, accepting and rejecting
// them, in the main window. Needs the Flutter port (see pdf_export_test.dart).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/src/commands/change_edits.dart';
import 'package:wo_writer/src/ribbon/ribbon_content.dart';
import 'package:wo_writer/src/window/document_session.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

const String _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

String _r(String text, [String tag = 't']) => '<w:r><w:$tag xml:space="preserve">$text</w:$tag></w:r>';
String _c(String kind, String by, String content) =>
    '<w:$kind w:id="1" w:author="$by" w:date="2026-03-04T05:06:07Z">$content</w:$kind>';

// "The old new text", with "old" replaced by "new", and an inserted paragraph.
WoDocument _document() {
  final WoDocxPackage package = WoDocument.blank(bare: true).package;
  package.setBytes('word/document.xml', utf8.encode('<w:document xmlns:w="$_w"><w:body>'
      '<w:p>${_r('The ')}${_c('del', 'Ada', _r('old', 'delText'))}${_c('ins', 'Ada', _r('new'))}${_r(' text')}</w:p>'
      '<w:p><w:pPr><w:rPr>${_c('ins', 'Bob', '')}</w:rPr></w:pPr>${_c('ins', 'Bob', _r('more'))}</w:p>'
      '<w:p>${_r('end')}</w:p></w:body></w:document>'));
  return WoDocument.fromPackage(package);
}

late WxMainFrame _frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    _frame = WxMainFrame()..show();
    return true;
  }
}

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  test('every button for changes is in the ribbon and has an icon', () {
    final WoRibbonTab tab = woMainRibbonTabs(WoEditorState()).firstWhere((WoRibbonTab t) => t.label == 'Review');
    final Set<String> ids = <String>{
      for (final WoRibbonGroup g in tab.groups)
        if (g.block case WoRibbonButtons(:final List<WoRibbonButton> buttons)) ...buttons.map((WoRibbonButton b) => b.command),
    };
    expect(ids, containsAll(<String>[
      'review.track_changes',
      for (final String id in <String>['previous', 'next', 'accept', 'reject', 'accept_all', 'reject_all'])
        'review.$id${id.endsWith('all') ? '_changes' : '_change'}',
    ]));
  });

  test('which changes are at the selection, and which come next', () {
    final WoDocument d = _document();
    final WoLayoutJob job = WoLayoutJob(d, showRevisions: true);
    while (!job.step(1000)) {}
    final WoTextMap map = WoTextMap(job.pages);
    final List<WoTrackedChange> all = d.trackedChanges;
    WoViewSelection select(int p, int from, int q, int to) => (
          map: map,
          anchor: WoTextPosition(d.paragraphs.elementAt(p), from),
          caret: WoTextPosition(d.paragraphs.elementAt(q), to),
        );
    List<int> at(WoViewSelection s) => woChangesAt(all, s).map(all.indexOf).toList();
    expect(at(select(0, 2, 0, 2)), isEmpty);
    expect(at(select(0, 4, 0, 4)), <int>[0]);
    expect(at(select(0, 5, 0, 5)), <int>[1]);
    expect(at(select(0, 7, 0, 7)), <int>[1]);
    expect(at(select(2, 3, 0, 0)), <int>[0, 1, 2]);
    expect(at(select(0, 5, 0, 6)), <int>[1]);
    int? next(WoViewSelection s, {WoTrackedChange? current, bool back = false}) =>
        all.indexOf(woNextChange(all, s, current: current, back: back)!);
    expect(next(select(0, 0, 0, 0)), 0);
    expect(next(select(0, 4, 0, 4), current: all[0]), 1);
    expect(next(select(0, 6, 0, 6)), 2);
    expect(next(select(2, 1, 2, 1)), 0);
    expect(next(select(2, 1, 2, 1), back: true), 2);
    expect(next(select(0, 0, 0, 0), back: true), 2);
    expect(woDescribeChange(all[0]), 'Deleted by Ada, 2026-03-04 05:06');
  });

  testWidgets('in the window', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    final Directory folder = Directory.systemTemp.createTempSync('wo_changes_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump(const Duration(seconds: 1));
    bool enabled(String id) => _frame.commands.find('review.$id')!.isEnabled;
    expect((enabled('next_change'), enabled('accept_all_changes')), (false, false));

    _frame.setDocument(WoDocumentSession.recovered(_document(), 'changes'));
    await tester.pump(const Duration(seconds: 1));
    String text() => _frame.document.document.text;
    void run(String id) => _frame.commands.executeById('review.$id');
    expect((enabled('next_change'), enabled('accept_all_changes'), enabled('accept_change')), (true, true, false));

    // the deletion, accepted; then the insertion, rejected
    run('next_change');
    expect(enabled('accept_change'), isTrue);
    run('accept_change');
    expect(_frame.document.document.trackedChanges.length, 2);
    expect(text(), 'The new text\nmore\nend');
    run('reject_change');
    expect(text(), 'The  text\nmore\nend');
    // the paragraph
    run('reject_change');
    expect(text(), 'The  text\nend');
    expect((enabled('next_change'), enabled('accept_change'), enabled('reject_all_changes')), (false, false, false));
    _frame.undo();
    _frame.undo();
    _frame.undo();
    await tester.pump(const Duration(seconds: 1));
    expect((text(), enabled('next_change')), ('The new text\nmore\nend', true));

    // going on from one to the other at the same place, and back
    final WoTextPoint begin = (paragraph: _frame.document.document.paragraphs.first, offset: 0);
    _frame.select((anchor: begin, caret: begin));
    run('next_change');
    run('next_change');
    run('previous_change');
    run('reject_change');
    expect(text(), 'The oldnew text\nmore\nend');
    _frame.undo();

    // all, in one step; the changes need not be shown
    _frame.commands.executeById('review.show_changes');
    run('reject_all_changes');
    expect(text(), 'The old text\nend');
    _frame.undo();
    run('accept_all_changes');
    expect(text(), 'The new text\nmore\nend');
    expect(_frame.document.document.hasTrackedChanges, isFalse);

    // ---- Recording
    final WoDocument typed = WoDocument.blank(bare: true)..clock = () => DateTime(2026, 12, 31, 10, 20);
    typed.apply(WoInsertText(typed.paragraphs.first, 0, 'The old text'));
    typed.apply(WoSplitParagraph(typed.paragraphs.first, 12));
    typed.apply(WoInsertText(typed.paragraphs.last, 0, 'end'));
    _frame.document.history.markSaved();
    _frame.setDocument(WoDocumentSession.recovered(typed, 'typed'));
    await tester.pump(const Duration(seconds: 1));
    WoTextPoint at(int p, int o) => (paragraph: _frame.document.document.paragraphs.elementAt(p), offset: o);
    void select(WoTextPoint a, WoTextPoint b) => _frame.select((anchor: a, caret: b));
    Future<void> edit(String id, [Map<String, Object?> params = const <String, Object?>{}]) async {
      _frame.commands.executeById('edit.$id', params);
      await tester.pump(const Duration(seconds: 1));
    }

    (int, int) caret() {
      final WoTextPoint p = _frame.selection!.caret;
      return (_frame.document.document.paragraphs.toList().indexOf(p.paragraph), p.offset);
    }

    String changes() => <String>[
          for (final WoTrackedChange c in _frame.document.document.trackedChanges) '${c.kind.name} ${c.text}',
        ].join(', ');
    bool checked(String id) => _frame.commands.find('review.$id')!.isChecked;

    expect((checked('track_changes'), checked('show_changes')), (false, false));
    run('track_changes');
    expect((checked('track_changes'), checked('show_changes')), (true, true));
    // typing over the selected word: the new one goes behind the old one
    select(at(0, 4), at(0, 7));
    await edit('insert_text', <String, Object?>{'text': 'n'});
    await edit('insert_text', <String, Object?>{'text': 'ew'});
    expect((text(), changes(), caret()), ('The new text\nend', 'deletion old, insertion new', (0, 7)));
    expect(_frame.document.document.trackedChanges.first.author, woUserName);
    const String marked = 'deletion old, insertion new, deletion \n';
    // Delete at the end of a paragraph marks it and goes on in the next one
    select(at(0, 12), at(0, 12));
    await edit('delete_forward');
    expect((text(), changes(), caret()), ('The new text\nend', marked, (1, 0)));
    // Backspace goes back over it, and changes nothing
    await edit('delete_backward');
    expect((changes(), caret()), (marked, (0, 12)));
    await edit('delete_forward');
    expect((changes(), caret()), (marked, (1, 0)));
    run('accept_all_changes');
    expect(text(), 'The new textend');
    // the switch is part of the document, so of undo
    _frame.undo();
    while (_frame.canUndo) {
      _frame.undo();
    }
    expect((text(), checked('track_changes'), changes()), ('The old text\nend', false, ''));

    _frame.document.history.markSaved();
    await tester.pump(const Duration(seconds: 1));
    _frame.close(true);
  });
}
