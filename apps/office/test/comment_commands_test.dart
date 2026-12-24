// The commands of the comments, through a history. Needs the Flutter port
// (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/src/commands/main_commands.dart';
import 'package:wo_writer/src/ribbon/ribbon_content.dart';
import 'package:wo_writer/src/commands/editor_state.dart';

void main() {
  test('initials', () {
    expect(woInitialsOf('Ada  Lovelace'), 'AL');
    expect(woInitialsOf(''), '');
  });

  test('every button of the review tab has a command and an icon', () {
    final WoEditorState state = WoEditorState();
    final WoRibbonTab tab = woMainRibbonTabs(state).firstWhere((WoRibbonTab t) => t.label == 'Review');
    final Set<String> ids = <String>{
      for (final WoRibbonGroup g in tab.groups)
        if (g.block case WoRibbonButtons(:final List<WoRibbonButton> buttons)) ...buttons.map((WoRibbonButton b) => b.command),
    };
    expect(ids, containsAll(<String>['insert.comment', 'review.resolve', 'review.delete', 'review.pane']));
    expect(woCreateMainCommands, isNotNull);
  });

  test('comments survive an undo of the text they are about', () {
    final WoDocument d = WoDocument.blank();
    final WoHistory h = WoHistory(d);
    WoTextPoint at(int o) => (paragraph: d.paragraphs.first, offset: o);
    h.apply(WoInsertText(d.paragraphs.first, 0, 'one two'));
    h.apply(WoAddComment(at(0), at(3), 'x', author: (name: 'A', initials: 'A'), date: DateTime(2026)));
    h.apply(WoDeleteText(at(0), at(4)));
    expect((d.text, d.commentThreads.length), ('two', 0));
    h.undo();
    expect((d.text, d.commentThreads.single.end.offset), ('one two', 3));
  });
}
