// The paragraph commands, from the selection of the view to the document.
// Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_writer/src/commands/text_edits.dart';

void main() {
  test('borders for the paragraphs of the selection', () {
    final WoDocument document = WoDocument.blank();
    final WoHistory history = WoHistory(document);
    WoTextPoint at = (paragraph: document.body.paragraphs.first, offset: 0);
    at = history.apply(WoInsertText(at.paragraph, at.offset, 'ab')).caret;
    at = history.apply(WoSplitParagraph(at.paragraph, 1)).caret;

    void set(WoParagraphEdges edges) {
      final List<WoParagraph> all = document.paragraphs.toList();
      woFormatParagraphs(
          history,
          (
            map: WoTextMap(woLayoutDocument(document).pages),
            anchor: WoTextPosition(all.first, 0),
            caret: WoTextPosition(all.last, 1),
          ),
          WoParagraphSettings(borders: edges));
    }

    List<WoParagraphBorders?> borders() =>
        <WoParagraphBorders?>[for (final WoParagraph p in document.paragraphs) document.formats.paragraphFormat(p).borders];

    set(WoParagraphEdges.outside);
    expect(borders().map((WoParagraphBorders? b) => (b?.top != null, b?.right != null, b?.between != null)).toList(),
        <(bool, bool, bool)>[(true, true, false), (true, true, false)]);
    set(WoParagraphEdges.all);
    expect(borders().first!.between, isNotNull);
    set(WoParagraphEdges.none);
    expect(borders(), <WoParagraphBorders?>[null, null]);
    // one step each
    history.undo();
    history.undo();
    history.undo();
    expect(borders(), <WoParagraphBorders?>[null, null]);
    history.redo();
    expect(borders().last!.bottom, isNotNull);
  });
}
