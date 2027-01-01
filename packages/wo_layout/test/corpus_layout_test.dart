@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

// Every paragraph of the corpus lays out; no line is wider than the text
// area unless it holds a single unbreakable box.
void main() {
  final List<File> files = Directory('../../test/corpus')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.docx'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  for (final File file in files) {
    test(file.path.substring(file.path.indexOf('corpus/') + 7), () {
      final WoDocument document = WoDocument.read(file.readAsBytesSync());
      final WoSectionProperties section = document.sections.last.properties;
      final int width = (section.pageWidth ?? 11906) - (section.marginLeft ?? 1440) - (section.marginRight ?? 1440);
      int lines = 0;
      for (final WoParagraph paragraph in document.paragraphs) {
        final WoParagraphLayout layout = woLayoutDocumentParagraph(document, paragraph, width);
        expect(layout.lines, isNotEmpty);
        int top = 0;
        for (final WoLayoutLine line in layout.lines) {
          expect(line.top, top);
          expect(line.height, greaterThan(0));
          top += line.height;
          final int right = width - layout.format.indentRight;
          final int content = line.boxes.where((WoLayoutBox b) => b.kind != WoBoxKind.space).length;
          if (content > 1) expect(line.contentRight, lessThanOrEqualTo(right), reason: paragraph.text);
          lines++;
        }
      }
      expect(lines, greaterThan(0));

      // Pages: every line below the top margin and, unless it is the first
      // line of its page, above the bottom margin.
      final WoDocumentLayout pages = woLayoutDocument(document);
      final String name = file.uri.pathSegments.last;
      expect(pages.pages, hasLength(name == 'Doc_03.docx' || name == 'shapes.docx' ? 2 : 1), reason: name);
      for (final WoPage page in pages.pages) {
        for (int i = 0; i < page.lines.length; i++) {
          final WoPlacedLine placed = page.lines[i];
          expect(placed.y, greaterThanOrEqualTo(page.marginTop));
          if (i > 0) expect(placed.y + placed.line.height, lessThanOrEqualTo(page.height - page.marginBottom));
        }
      }
    });
  }
}
