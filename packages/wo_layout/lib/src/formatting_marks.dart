import 'package:wo_docx/wo_docx.dart';

import 'page_layout.dart';
import 'paragraph_layout.dart';

/// What a [WoFormattingMark] stands for.
enum WoFormattingMarkKind {
  /// A space.
  space,

  /// A space at which no line ends (U+00A0).
  fixedSpace,

  /// A tab.
  tab,

  /// A line break (Shift+Enter).
  lineBreak,

  /// A page break; the mark reaches to the end of the line.
  pageBreak,

  /// A column break (likewise).
  columnBreak,

  /// The end of a section, instead of the mark of its last paragraph
  /// (likewise).
  sectionBreak,

  /// The end of a paragraph.
  paragraph,

  /// The end of a table cell, instead of the mark of its last paragraph.
  cell,
}

/// A sign for something that is not seen: [x] and [width] in twips as those of
/// [WoLayoutBox]. [box] is the box a space or a tab is in; for a paragraph and
/// a cell the sign as text (¶, ¤), and null for breaks. [startsWith] is, for a
/// section break, how the next section starts ([WoSectionProperties.startType]).
typedef WoFormattingMark = ({WoFormattingMarkKind kind, int x, int width, WoLayoutBox? box, String? startsWith});

/// The formatting marks of a line, left to right. They take no space: the
/// layout is the same whether they are shown or not. The mark of a paragraph
/// that is a tracked change is not among them ([WoLayoutLine.trackedMark]).
///
/// ```dart
/// for (final WoFormattingMark mark in woFormattingMarks(document, placed)) {
///   print('${mark.kind.name} at ${placed.x + mark.x}');
/// }
/// ```
List<WoFormattingMark> woFormattingMarks(WoDocument document, WoPlacedLine placed) {
  final WoLayoutLine line = placed.line;
  final List<WoFormattingMark> marks = <WoFormattingMark>[];
  for (final WoLayoutBox box in line.boxes) {
    // (what follows a list label is no space of the text)
    if (box.length == 0 && !box.isDeleted) continue;
    switch (box.kind) {
      case WoBoxKind.space:
        final int count = box.text.isEmpty ? box.length : box.text.length;
        for (int i = 0; i < count; i++) {
          final int from = box.width * i ~/ count;
          final int to = box.width * (i + 1) ~/ count;
          marks.add((kind: WoFormattingMarkKind.space, x: box.x + from, width: to - from, box: box, startsWith: null));
        }
      case WoBoxKind.tab:
        marks.add((kind: WoFormattingMarkKind.tab, x: box.x, width: box.width, box: box, startsWith: null));
      case WoBoxKind.text:
        for (int i = box.text.indexOf('\u00A0'); i >= 0; i = box.text.indexOf('\u00A0', i + 1)) {
          final int from = woLayoutWidth(box.text.substring(0, i), box);
          final int to = woLayoutWidth(box.text.substring(0, i + 1), box);
          marks.add((kind: WoFormattingMarkKind.fixedSpace, x: box.x + from, width: to - from, box: box, startsWith: null));
        }
      case WoBoxKind.hyphen || WoBoxKind.object || WoBoxKind.label:
        break;
    }
  }

  final int x = woLineEnd(placed.layout, line);
  final int right = placed.layout.width - placed.layout.format.indentRight;
  void end(WoFormattingMarkKind kind, {String? startsWith}) {
    final int width = right > x ? right - x : 0;
    // the paragraph ends with the break: its mark is behind the line, as in Word
    final WoLayoutBox? sign = kind != WoFormattingMarkKind.lineBreak &&
            startsWith == null &&
            identical(line, placed.layout.lines.last) &&
            line.trackedMark == null
        ? woParagraphMark(document, placed.paragraph, placed.layout)
        : null;
    final int room = sign != null && width > sign.width ? width - sign.width : width;
    marks.add((kind: kind, x: x, width: room, box: null, startsWith: startsWith));
    if (sign != null) {
      marks.add((kind: WoFormattingMarkKind.paragraph, x: x + room, width: sign.width, box: sign, startsWith: null));
    }
  }

  switch (line.end) {
    case 'break':
      end(WoFormattingMarkKind.lineBreak);
    case 'page':
      end(WoFormattingMarkKind.pageBreak);
    case 'column':
      end(WoFormattingMarkKind.columnBreak);
    case 'paragraph':
      final WoParagraph paragraph = placed.paragraph;
      if (paragraph.properties.endsSection) {
        final List<WoSection> sections = document.sections;
        final int next = document.sectionIndexOf(paragraph) + 1;
        end(WoFormattingMarkKind.sectionBreak,
            startsWith: next > 0 && next < sections.length ? sections[next].properties.startType : 'nextPage');
      } else if (line.trackedMark == null) {
        final bool endsCell = document.cellOf(paragraph)?.paragraphs.last == paragraph;
        final WoLayoutBox box = woParagraphMark(document, paragraph, placed.layout, text: endsCell ? '\u00A4' : '\u00B6');
        marks.add((
          kind: endsCell ? WoFormattingMarkKind.cell : WoFormattingMarkKind.paragraph,
          x: box.x, width: box.width, box: box, startsWith: null, //
        ));
      }
  }
  return marks;
}
