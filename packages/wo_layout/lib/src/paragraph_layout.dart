// Line breaking of one paragraph.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_hyphen/wo_hyphen.dart';

import 'fonts.dart';
import 'page_layout.dart';
import 'paragraph_frame.dart';
import 'symbols.dart';

/// A piece of text of one run with its effective formatting, the input of
/// [woLayoutParagraph].
typedef WoLayoutRun = ({String text, WoRunFormat format});

/// The tracked changes of a [WoLayoutRun]. With a [deletion] the run is only
/// shown: its boxes have no length in the text of the paragraph. [objects]
/// are then the objects in it (not in those of the paragraph).
typedef WoLayoutTrack = ({WoRevision? insertion, WoRevision? deletion, bool formatChanged, List<WoObject> objects});

/// What a [WoLayoutBox] holds.
enum WoBoxKind {
  /// Text without break opportunity inside.
  text,

  /// One or more spaces (stretched when justifying).
  space,

  /// A tab; its width reaches the tab stop.
  tab,

  /// The hyphen shown where a line breaks at a soft hyphen.
  hyphen,

  /// A drawing or another object (U+FFFC): as wide as the drawing (its
  /// height in [WoLayoutBox.objectHeight]), one em for objects without a
  /// size, no width for floating drawings.
  object,

  /// The label of a list item (its number or bullet), at the start of the
  /// first line; it is not part of the text (length 0, see
  /// `WoDocument.listLabel`).
  label,
}

/// A box on a line: drawn at [x] (twips from the left edge of the text
/// area) on the baseline of the line, moved up by [baselineShift].
class WoLayoutBox {
  WoLayoutBox._({
    required this.kind,
    required this.text,
    required this.start,
    required this.length,
    required this.format,
    required this.metrics,
    required this.fontSize,
    required this.x,
    required this.width,
    required this.baselineShift,
    this.object,
    this.track,
  });

  /// What the box holds.
  final WoBoxKind kind;

  /// The text to draw (capitals already applied; `-` for a hyphen; empty
  /// for tabs).
  final String text;

  /// Start of the box in the paragraph's text ([WoParagraph.text]), in
  /// UTF-16 code units.
  int start;

  /// Length in the paragraph's text (0 for a hyphen at a soft hyphen).
  int length;

  /// The effective formatting of the run.
  final WoRunFormat format;

  /// The metrics the box was measured with; draw with this font.
  final WoFontMetrics metrics;

  /// The size the text is measured and drawn at, in half points (smaller
  /// than the run's size for small capitals, superscript and subscript).
  final int fontSize;

  /// Left edge in twips from the left edge of the text area.
  int x;

  /// Width in twips.
  int width;

  /// How far the baseline of the box is raised (twips; negative: lowered).
  final int baselineShift;

  /// The object of an [WoBoxKind.object] box, if known.
  final WoObject? object;

  /// The tracked changes of the text, null for none.
  final WoLayoutTrack? track;

  /// Whether the box shows deleted text, which is not part of the text of the
  /// paragraph ([length] is 0).
  bool get isDeleted => track?.deletion != null;

  /// The height of an inline object with a size (twips above the
  /// baseline); 0 for other boxes.
  int get objectHeight {
    final WoObject? o = object;
    return o == null || o.isFloating ? 0 : o.height ?? 0;
  }

  /// The leader of a [WoBoxKind.tab] box (`dot`, `hyphen`, `underscore`,
  /// `heavy`, `middleDot`), null for none.
  String? leader;

  @override
  String toString() => '$x:${kind == WoBoxKind.text ? text : '<${kind.name}>'}';
}

/// One line of a paragraph.
class WoLayoutLine {
  WoLayoutLine._(this.boxes, this.end);

  /// The boxes of the line, left to right.
  final List<WoLayoutBox> boxes;

  /// How the line ends: `wrap` (the text goes on in the next line),
  /// `break` (a line break), `page` (a page break), `column` (a column break), `paragraph` (the last
  /// line).
  final String end;

  /// Top of the line in twips from the top of the paragraph's first line
  /// (the space before the paragraph is not included).
  int top = 0;

  /// The space left free above [top] because floating objects leave no room
  /// for text there ([WoObstacle]).
  int skip = 0;

  /// Where the caret stands on the line if it has no boxes, beside floating
  /// objects; null elsewhere (the indents and the alignment say it).
  int? emptyX;

  /// Height of the line in twips (with line spacing).
  int height = 0;

  /// Distance of the baseline from [top] in twips.
  int baseline = 0;

  /// The space for the border of the paragraph in [height]: above the text
  /// of the first line, below that of the last one
  /// ([WoParagraphFrame.above], [WoParagraphFrame.below]).
  int borderAbove = 0;

  /// See [borderAbove].
  int borderBelow = 0;

  /// Ascent and descent of the highest font on the line (twips), without
  /// line spacing.
  int ascent = 0;

  /// See [ascent].
  int descent = 0;

  /// Whether something on the line is a tracked change: a bar beside the
  /// text shows it.
  bool isChanged = false;

  /// The paragraph mark, shown on the last line where it was inserted or
  /// deleted as a tracked change; null otherwise. It is not one of [boxes]
  /// and may stand beyond the text area.
  WoLayoutBox? get trackedMark => _trackedMark;
  WoLayoutBox? _trackedMark;

  /// Right edge of the last box that is not a trailing space.
  int get contentRight {
    for (int i = boxes.length - 1; i >= 0; i--) {
      if (boxes[i].kind != WoBoxKind.space) return boxes[i].x + boxes[i].width;
    }
    return boxes.isEmpty ? 0 : boxes.first.x;
  }
}

/// A part of the page that lines leave free, for a floating object with the
/// distances around it. In twips from the left edge of the text area and the
/// top of the first line of the paragraph. With an [outline] lines leave only
/// that free within the rectangle.
typedef WoObstacle = ({int left, int top, int right, int bottom, WoWrap wrap, WoWrapSide side, WoOutline? outline});

/// The shape of a [WoObstacle] that is no rectangle: a polygon, with the
/// distances of the text from it.
class WoOutline {
  /// The polygon with these [corners], in twips.
  WoOutline(this.corners, this.distances);

  /// The corners; the last one is joined with the first one.
  final List<({int x, int y})> corners;

  /// The distances of the text.
  final ({int left, int top, int right, int bottom}) distances;

  /// The rectangle around the polygon with the distances.
  late final ({int left, int top, int right, int bottom}) bounds = (
    left: corners.map((({int x, int y}) c) => c.x).reduce(min) - distances.left,
    top: corners.map((({int x, int y}) c) => c.y).reduce(min) - distances.top,
    right: corners.map((({int x, int y}) c) => c.x).reduce(max) + distances.right,
    bottom: corners.map((({int x, int y}) c) => c.y).reduce(max) + distances.bottom,
  );

  /// The same polygon at another place.
  WoOutline moved(int dx, int dy) =>
      WoOutline(<({int x, int y})>[for (final ({int x, int y}) c in corners) (x: c.x + dx, y: c.y + dy)], distances);

  /// What a line from [top] to [bottom] leaves free, from left to right: the
  /// extent of the polygon between them with the distances, several parts
  /// where there are gaps in it over the whole height of the line. Empty if
  /// the polygon is above or below the line.
  List<({int left, int right})> spans(int top, int bottom) {
    final int from = max(top - distances.bottom, bounds.top + distances.top);
    final int to = min(bottom + distances.top, bounds.bottom - distances.bottom);
    if (from >= to) return const <({int left, int right})>[];
    // between two heights in a row no corner lies
    final List<double> heights = <double>{
      from.toDouble(),
      to.toDouble(),
      for (final ({int x, int y}) c in corners)
        if (c.y > from && c.y < to) c.y.toDouble(),
    }.toList()
      ..sort();
    final List<({double left, double right})> found = <({double left, double right})>[];
    for (int i = 0; i + 1 < heights.length; i++) {
      final double upper = heights[i];
      final double lower = heights[i + 1];
      final List<({double upper, double lower})> edges = <({double upper, double lower})>[];
      for (int k = 0; k < corners.length; k++) {
        final ({int x, int y}) a = corners[k];
        final ({int x, int y}) b = corners[(k + 1) % corners.length];
        if (min(a.y, b.y) > upper || max(a.y, b.y) < lower || a.y == b.y) continue;
        double at(double y) => a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y);
        edges.add((upper: at(upper), lower: at(lower)));
      }
      edges.sort((({double upper, double lower}) a, ({double upper, double lower}) b) =>
          (a.upper + a.lower).compareTo(b.upper + b.lower));
      for (int k = 0; k + 1 < edges.length; k += 2) {
        found.add((left: min(edges[k].upper, edges[k].lower), right: max(edges[k + 1].upper, edges[k + 1].lower)));
      }
    }
    found.sort((({double left, double right}) a, ({double left, double right}) b) => a.left.compareTo(b.left));
    final List<({int left, int right})> result = <({int left, int right})>[];
    for (final ({double left, double right}) f in found) {
      final int left = f.left.floor() - distances.left;
      final int right = f.right.ceil() + distances.right;
      if (result.isNotEmpty && left <= result.last.right) {
        result.last = (left: result.last.left, right: max(right, result.last.right));
      } else {
        result.add((left: left, right: right));
      }
    }
    return result;
  }
}

/// The result of [woLayoutParagraph].
class WoParagraphLayout {
  WoParagraphLayout._(this.lines, this.format, this.width, this.label, this.noteMarks, {this.isWrapped = false});

  /// Whether the text was laid out with room for floating objects
  /// ([WoObstacle]).
  final bool isWrapped;

  /// The boxes of the floating objects attached to the text (without deleted
  /// ones), in its order. They have no width.
  late final List<WoLayoutBox> floating = <WoLayoutBox>[
    for (final WoLayoutLine line in lines)
      for (final WoLayoutBox box in line.boxes)
        if (box.kind == WoBoxKind.object && !box.isDeleted && (box.object?.isFloating ?? false)) box,
  ];

  /// [WoParagraph.contentVersion] when it was laid out.
  int get contentVersion => _contentVersion;
  int _contentVersion = 0;

  /// The lines, top to bottom.
  final List<WoLayoutLine> lines;

  /// The paragraph formatting used.
  final WoParagraphFormat format;

  /// The borders and the background, null for none.
  WoParagraphFrame? get frame => _frame;
  WoParagraphFrame? _frame;

  /// Width of the text area (without paragraph indents) in twips.
  final int width;

  /// The text of the list label laid out, null for none.
  final String? label;

  /// The numbers shown at references to notes, by their place in the text;
  /// empty for none.
  final Map<int, String> noteMarks;

  /// Height of all lines in twips (without [WoParagraphFormat.spaceBefore]
  /// and [WoParagraphFormat.spaceAfter]).
  int get height => lines.isEmpty ? 0 : lines.last.top + lines.last.height;

  /// A text form for tests and comparisons: one line per layout line with
  /// top, height and baseline, then the boxes as `x:text`.
  String describe() {
    final StringBuffer out = StringBuffer();
    for (final WoLayoutLine line in lines) {
      out.write('${line.top} ${line.height} ${line.baseline} ${line.end} |');
      for (final WoLayoutBox box in line.boxes) {
        out.write(' ');
        switch (box.kind) {
          case WoBoxKind.text || WoBoxKind.hyphen:
            out.write('${box.x}:${box.text}');
          case WoBoxKind.label:
            out.write('${box.x}:#${box.text}');
          case WoBoxKind.space:
            out.write('${box.x}:_${box.width}');
          case WoBoxKind.tab:
            out.write('${box.x}:\\t${box.width}');
          case WoBoxKind.object:
            out.write('${box.x}:[obj]');
        }
      }
      out.writeln();
    }
    return out.toString();
  }
}

/// Automatic hyphenation for [woLayoutParagraph], with the settings of the
/// document (see `WoFormats` in `wo_docx`).
class WoHyphenation {
  /// Creates the settings. [hyphenatorFor] gives the hyphenator for a
  /// language tag (`w:lang`, e.g. `de-DE`), or null where there is none;
  /// see `woHyphenationPatternsFor` in `wo_hyphen`.
  const WoHyphenation({
    required this.hyphenatorFor,
    this.zone = 360,
    this.consecutiveLimit = 0,
    this.capitals = true,
  });

  /// The settings of [document], or null if it does not ask for automatic
  /// hyphenation.
  static WoHyphenation? of(WoDocument document, WoHyphenator? Function(String language) hyphenatorFor) {
    final WoFormats formats = document.formats;
    if (!formats.autoHyphenation) return null;
    return WoHyphenation(
      hyphenatorFor: hyphenatorFor,
      zone: formats.hyphenationZone,
      consecutiveLimit: formats.consecutiveHyphenLimit,
      capitals: !formats.doNotHyphenateCaps,
    );
  }

  /// The hyphenator of a language, or null.
  final WoHyphenator? Function(String language) hyphenatorFor;

  /// The hyphenation zone in twips: a word is hyphenated only where the
  /// line would otherwise leave more space than this at its end.
  final int zone;

  /// The most lines in a row that may end with a hyphen; 0 for no limit.
  final int consecutiveLimit;

  /// Whether words in capitals may be hyphenated.
  final bool capitals;
}

/// Lays out [paragraph] of [document] in a text area [width] twips wide,
/// with automatic [hyphenation] if given (see [WoHyphenation.of]). In a
/// table cell ([inTable]) page breaks in the text do nothing, as in Word.
///
/// With [pageNumbers] (in headers and footers) the page number fields show
/// these numbers instead of their last results. Their boxes have the place
/// of the last result in the paragraph's text ([WoLayoutBox.start]), whose
/// length may be another one.
///
/// Borders of the paragraph depend on its neighbours, the paragraphs
/// [previous] and [next] (null for none), see [WoParagraphFrame].
///
/// References to notes show [noteMarks] by their place in the text; without
/// it the numbers that the document gives them
/// ([WoDocumentNotes.noteReferencesOf]).
///
/// With [showRevisions] tracked changes are shown: deleted text is there,
/// struck through, inserted text is underlined, both in the colour of their
/// author ([woRevisionColor]); [WoLayoutLine.isChanged] and
/// [WoLayoutLine.trackedMark] are set. Without it the text is laid out as if
/// all changes had been accepted (but paragraphs with a deleted mark are not
/// joined).
///
/// The lines go around [obstacles]; the first one with the [space] before the
/// paragraph, as far as it is above it.
WoParagraphLayout woLayoutDocumentParagraph(WoDocument document, WoParagraph paragraph, int width,
    {WoHyphenation? hyphenation, bool inTable = false, WoPageNumbers? pageNumbers, Map<int, String>? noteMarks,
    int from = 0, WoParagraph? previous, WoParagraph? next, bool showRevisions = false,
    List<WoObstacle> obstacles = const <WoObstacle>[], int space = 0}) {
  noteMarks ??= woNoteMarks(document, paragraph);
  final WoFormats formats = document.formats;
  final List<WoLayoutRun> runs = <WoLayoutRun>[];
  final Map<int, WoObject> objects = <int, WoObject>{};
  final Map<int, WoLayoutTrack> tracks = <int, WoLayoutTrack>{};
  // where the fields are in the text shown
  final List<int> shownAt = <int>[];
  final List<_FieldText> fields =
      pageNumbers == null ? const <_FieldText>[] : _fieldTexts(paragraph, pageNumbers);
  int offset = 0; // in the text of the paragraph
  int shown = 0; // in the text shown
  int nextField = 0; // the next of the fields

  void addField() {
    final _FieldText field = fields[nextField++];
    shownAt.add(shown);
    if (field.text.isEmpty) return;
    final WoRun? run = field.run;
    runs.add((
      text: field.text,
      format: run == null ? formats.paragraphMarkFormat(paragraph) : formats.runFormat(paragraph, run),
    ));
    shown += field.text.length;
  }

  final Iterable<WoTrackedRun> shownRuns = showRevisions
      ? paragraph.trackedRuns
      : paragraph.runs.map((WoRun r) =>
          (run: r, text: r.text, insertion: null, deletion: null, formatChanged: false));
  for (final WoTrackedRun tracked in shownRuns) {
    final WoRun run = tracked.run;
    final String text = tracked.text;
    final WoRevision? deletion = tracked.deletion;
    if (deletion != null) {
      while (nextField < fields.length && fields[nextField].end <= offset) {
        addField();
      }
      // (not within a field that shows something else)
      if (text.isEmpty || nextField < fields.length && fields[nextField].begin < offset) continue;
      final WoLayoutTrack track = (
        insertion: tracked.insertion,
        deletion: deletion,
        formatChanged: tracked.formatChanged,
        objects: text.contains(woObjectCharacter) ? run.objects : const <WoObject>[],
      );
      tracks[runs.length] = track;
      runs.add((text: text, format: _trackedFormat(document, formats.runFormat(paragraph, run), track)));
      continue;
    }
    final WoLayoutTrack? track = tracked.insertion == null && !tracked.formatChanged
        ? null
        : (
            insertion: tracked.insertion,
            deletion: null,
            formatChanged: tracked.formatChanged,
            objects: const <WoObject>[],
          );
    final List<WoObject> list = text.contains(woObjectCharacter) ? run.objects : const <WoObject>[];
    int k = 0;
    final StringBuffer kept = StringBuffer();
    void flush() {
      if (kept.isEmpty) return;
      final WoRunFormat format = formats.runFormat(paragraph, run);
      if (track != null) tracks[runs.length] = track;
      runs.add((text: kept.toString(), format: track == null ? format : _trackedFormat(document, format, track)));
      kept.clear();
    }

    for (int i = 0; i < text.length; i++, offset++) {
      while (nextField < fields.length && fields[nextField].end <= offset) {
        flush();
        addField();
      }
      final int c = text.codeUnitAt(i);
      final WoObject? object = c == 0xFFFC && k < list.length ? list[k++] : null;
      if (nextField < fields.length && fields[nextField].begin <= offset) continue;
      if (object != null) {
        objects[shown] = switch (object.kind) {
          // the line above notes: two inches, or as wide as the text
          'separator' => (kind: object.kind, width: width < 2880 ? width : 2880, height: null, floating: null, picture: null, shape: null),
          'continuationSeparator' => (kind: object.kind, width: width, height: null, floating: null, picture: null, shape: null),
          _ => object,
        };
        if (object.shape != null) woPrepareShape(document, object.shape!, pageNumbers, showRevisions: showRevisions);
      }
      kept.writeCharCode(c);
      shown++;
    }
    flush();
  }
  while (nextField < fields.length) {
    addField();
  }
  final WoParagraphFormat format = formats.paragraphFormat(paragraph);
  final WoParagraphFrame? frame =
      WoParagraphFrame.of(document, paragraph, format, width, previous: previous, next: next);
  final WoParagraphLayout layout = woLayoutParagraph(
    format: format,
    runs: runs,
    objects: objects,
    markFormat: formats.paragraphMarkFormat(paragraph),
    width: width,
    defaultTabStop: formats.defaultTabStop,
    hyphenation: hyphenation,
    compressSpaces: formats.compatibilityMode >= 15,
    label: document.listLabel(paragraph),
    pageBreaks: !inTable,
    noteMarks: noteMarks,
    from: from,
    tracks: tracks,
    obstacles: obstacles,
    above: from == 0 ? frame?.above ?? 0 : 0,
    space: space,
  );
  if (showRevisions) _showParagraphChanges(document, paragraph, layout);
  if (fields.isNotEmpty) _placeInParagraph(layout, fields, shownAt);
  layout._frame = frame;
  layout._contentVersion = paragraph.contentVersion;
  if (frame != null && layout.lines.isNotEmpty) _makeSpace(layout, from == 0 ? frame.above : 0, frame.below);
  return layout;
}

// The colours of people for their tracked changes, dark enough for text.
const List<String> _revisionColors = <String>[
  'C00000', '1F6FC4', '7B3FA8', 'B45F06', '00797A', 'A61C6B', '4B5BC9', '7A6500', //
];

/// The colour (`RRGGBB`) in which the changes of the author of [revision] are
/// shown; moved text is green, whoever moved it, as in Word.
String woRevisionColor(WoDocument document, WoRevision revision) => revision.isMove
    ? '1E7B34'
    : _revisionColors[document.revisionAuthorIndex(revision.author) % _revisionColors.length];

// [format] as [track] shows it: what was moved with two lines.
WoRunFormat _trackedFormat(WoDocument document, WoRunFormat format, WoLayoutTrack track) {
  final WoRevision? insertion = track.insertion;
  final WoRevision? deletion = track.deletion;
  if (insertion == null && deletion == null) return format;
  return format.tracked(
    color: woRevisionColor(document, deletion ?? insertion!),
    underline: insertion == null ? null : (insertion.isMove ? 'double' : 'single'),
    underlineColor: insertion == null ? null : woRevisionColor(document, insertion),
    strike: deletion != null && !deletion.isMove,
    doubleStrike: deletion != null && deletion.isMove,
  );
}

// Marks the lines of [layout] with tracked changes, and shows a paragraph
// mark that was inserted or deleted.
void _showParagraphChanges(WoDocument document, WoParagraph paragraph, WoParagraphLayout layout) {
  final bool all = paragraph.hasTrackedFrame;
  for (final WoLayoutLine line in layout.lines) {
    line.isChanged = all || line.boxes.any((WoLayoutBox b) => b.track != null);
  }
  final WoTrackedMark mark = paragraph.trackedMark;
  if (mark.insertion == null && mark.deletion == null || layout.lines.isEmpty) return;
  final WoLayoutTrack track =
      (insertion: mark.insertion, deletion: mark.deletion, formatChanged: false, objects: const <WoObject>[]);
  layout.lines.last
    ..isChanged = true
    .._trackedMark = _paragraphMark(document, paragraph, layout, '\u00B6', track);
}

/// The sign for the end of [paragraph], laid out as [layout], after the text of
/// its last line and with the formatting of the paragraph mark. It is not one
/// of the boxes of the line and may stand beyond the text area. [text] is ¶, or
/// ¤ at the end of a table cell.
WoLayoutBox woParagraphMark(WoDocument document, WoParagraph paragraph, WoParagraphLayout layout,
        {String text = '\u00B6'}) =>
    _paragraphMark(document, paragraph, layout, text, null);

WoLayoutBox _paragraphMark(
    WoDocument document, WoParagraph paragraph, WoParagraphLayout layout, String text, WoLayoutTrack? track) {
  WoRunFormat format = document.formats.paragraphMarkFormat(paragraph);
  if (track != null) format = _trackedFormat(document, format, track);
  final WoFontMetrics metrics = woLayoutMetrics(format, text.codeUnitAt(0));
  final int size = _sizeOf(format);
  final WoLayoutBox? before = layout.lines.last.boxes.lastOrNull;
  return WoLayoutBox._(
    kind: WoBoxKind.text, text: text, start: before == null ? 0 : before.start + before.length, length: 0,
    format: format, metrics: metrics, fontSize: size, x: woLineEnd(layout, layout.lines.last),
    width: _width(text, format, metrics, size), baselineShift: _shiftOf(format), track: track,
  );
}

/// Where the content of [line] of [layout] ends, with the spaces after it: on
/// an empty line where text would begin. In twips as [WoLayoutBox.x].
int woLineEnd(WoParagraphLayout layout, WoLayoutLine line) {
  final WoLayoutBox? last = line.boxes.lastOrNull;
  if (last != null) return last.x + last.width;
  final int? emptyX = line.emptyX;
  if (emptyX != null) return emptyX;
  final WoParagraphFormat f = layout.format;
  final int left = f.indentLeft + (identical(line, layout.lines.first) ? f.indentFirstLine : 0);
  final int right = layout.width - f.indentRight;
  return switch (f.alignment) { 'center' => (left + right) ~/ 2, 'right' || 'end' => right, _ => left };
}

/// The width of [text] in twips, laid out as the text of [box].
int woLayoutWidth(String text, WoLayoutBox box) => _width(text, box.format, box.metrics, box.fontSize);

// Adds the space for borders to the first and the last line of [layout].
void _makeSpace(WoParagraphLayout layout, int above, int below) {
  if (above > 0) {
    for (final WoLayoutLine line in layout.lines.skip(1)) {
      line.top += above;
    }
    layout.lines.first
      ..borderAbove = above
      ..height += above
      ..baseline += above;
  }
  layout.lines.last
    ..borderBelow = below
    ..height += below;
}

// Gives the boxes of [layout], whose offsets count in the text shown, those
// in the text of the paragraph. A field is at [shownAt] in the text shown;
// its boxes share the length of its last result.
void _placeInParagraph(WoParagraphLayout layout, List<_FieldText> fields, List<int> shownAt) {
  int next = 0;
  int by = 0; // from the text shown to the paragraph's text
  int left = 0; // of the length of the last result
  for (final WoLayoutLine line in layout.lines) {
    for (final WoLayoutBox box in line.boxes) {
      if (box.length == 0) continue;
      // fields before the box
      while (next < fields.length && shownAt[next] + fields[next].text.length <= box.start) {
        final _FieldText f = fields[next++];
        by = f.end - shownAt[next - 1] - f.text.length;
        left = 0;
      }
      if (next == fields.length || box.start < shownAt[next]) {
        box.start += by;
        continue;
      }
      final _FieldText f = fields[next];
      if (box.start == shownAt[next]) left = f.end - f.begin;
      final bool last = box.start + box.length >= shownAt[next] + f.text.length;
      box.start = f.end - left;
      box.length = last || left == 0 ? left : 1;
      left -= box.length;
    }
  }
}

/// The numbers of the notes in [paragraph] by the place of their references
/// in the text.
Map<int, String> woNoteMarks(WoDocument document, WoParagraph paragraph) {
  final List<WoNoteReference> references = document.noteReferencesOf(paragraph);
  if (references.isEmpty) return const <int, String>{};
  return <int, String>{for (final WoNoteReference r in references) r.offset: r.mark};
}

// What is shown instead of the text of a paragraph from [begin] to [end],
// with the formatting of [run].
typedef _FieldText = ({int begin, int end, String text, WoRun? run});

// The page number fields of [paragraph] with their new results, and what
// is not shown of other fields (fields in their instructions).
List<_FieldText> _fieldTexts(WoParagraph paragraph, WoPageNumbers numbers) {
  final List<_FieldText> result = <_FieldText>[];
  int end = 0;
  for (final WoField f in paragraph.fields) {
    if (f.inInstruction || f.begin < end) continue; // part of the field before
    final String? text = f.pageText(numbers);
    if (text != null) {
      result.add((begin: f.begin, end: f.end, text: text, run: f.formatRun));
      end = f.end;
    } else if (f.start > f.begin) {
      result.add((begin: f.begin, end: f.start, text: '', run: null));
      end = f.start;
    }
  }
  return result;
}

/// Breaks [runs] into lines of a text area [width] twips wide, with the
/// indents, alignment, tabs and line spacing of [format].
///
/// [markFormat] is the formatting of the paragraph mark; it gives the
/// height of an empty paragraph and of an empty last line. Tabs without a
/// custom stop go to the next multiple of [defaultTabStop].
///
/// The rules follow Word where known:
/// - a line breaks after spaces, after `-`, `–`, `—` and at soft hyphens;
///   trailing spaces hang over the right edge; a word longer than a line
///   is broken between characters;
/// - "single" line spacing is the font's win ascent plus win descent plus
///   the external leading of GDI above them (the part of the hhea height
///   with its line gap beyond them: 87 units for Times New Roman, 0 for
///   Calibri), as Word does (measured);
///   multiple spacing (`auto`) scales it and puts the extra space below
///   the text, `atLeast` above it; `exact` puts the baseline at 4/5 of
///   the height (all measured in PDFs of Word);
/// - justified lines (`both`) stretch the spaces after the last tab, all
///   lines but the last; `distribute` also the last;
/// - small capitals at 4/5, superscript and subscript at 2/3 of the size;
/// - with [hyphenation] (unless the paragraph suppresses it), a word that
///   does not fit is hyphenated if the line would otherwise leave more
///   than the hyphenation zone free: at the last place the patterns of
///   its language allow where the part and a hyphen still fit. Only words
///   of letters within one run; not after more lines in a row ending with
///   a hyphen than the limit; not words in capitals if the document says
///   so;
/// - with [compressSpaces] (Word 2013 and later, see
///   `WoFormats.compatibilityMode`), a justified line may take a word that
///   does not fit if its spaces shrink by at most a quarter and the word
///   overhangs by at most 0.341 of its width with the space before it; the
///   spaces then shrink evenly. Measured in Word, which does this only in
///   compatibility mode 15; it does not change left, centred or right
///   aligned text;
/// - a custom tab stop behind the end of the line: with [compressSpaces]
///   the text after a right, center or decimal tab ends at the end of the
///   line; without it the text goes over the edge, as in the Word versions.
///
/// Drawings ([objects], by their offset in the text) are as wide and high
/// as given; floating ones take no space on the line.
///
/// The [label] of a list item stands at the start of the first line (the
/// left indent plus the first line indent), aligned there as its level
/// says (right: it ends there), followed by a tab (to the next tab stop;
/// a hanging indent counts as one), a space or nothing.
///
/// An object whose offset is in [noteMarks] is the reference to a note: it
/// shows that text, as a part of the word before it.
///
/// Without [pageBreaks], `\f` and U+000E in the text take no space
/// and end no line.
///
/// [tracks] are the tracked changes of the [runs] by their index. Deleted
/// runs take no place in the offsets: the runs without them are the text of
/// the paragraph. A break in one breaks nothing, and note references and
/// floating drawings in it are not shown.
///
/// With [from] the layout begins with the text at that offset, as in the
/// middle of the paragraph: for the rest of one that goes on in a column of
/// another width.
///
/// The lines go around [obstacles]: a line has text on all sides of them
/// where there is room, at least a quarter of an inch, and starts below them
/// if there is none ([WoLayoutLine.skip]). The indents count from the edge of
/// the text area, or from the obstacle if that reaches further. [above] is the
/// space for a border above the first line, [space] the one before the
/// paragraph, which the first line takes with it. (Measured in Word.)
///
/// Open: right-to-left text, East Asian line breaking.
WoParagraphLayout woLayoutParagraph({
  required WoParagraphFormat format,
  required List<WoLayoutRun> runs,
  required WoRunFormat markFormat,
  required int width,
  int defaultTabStop = 720,
  WoHyphenation? hyphenation,
  bool compressSpaces = false,
  Map<int, WoObject> objects = const <int, WoObject>{},
  WoListLabel? label,
  bool pageBreaks = true,
  Map<int, String> noteMarks = const <int, String>{},
  int from = 0,
  Map<int, WoLayoutTrack> tracks = const <int, WoLayoutTrack>{},
  List<WoObstacle> obstacles = const <WoObstacle>[],
  int above = 0,
  int space = 0,
}) {
  _LineBreaker newBreaker(Map<int, int>? heights) => _LineBreaker(
      format, markFormat, width, defaultTabStop, format.suppressAutoHyphens ? null : hyphenation,
      compressSpaces: compressSpaces && (format.alignment == 'both' || format.alignment == 'distribute'),
      word2013: compressSpaces, obstacles: obstacles, above: above, space: space, heights: heights)
    ..atStart = from == 0;
  List<_Fragment> fragments = _fragments(runs, objects, noteMarks, tracks, pageBreaks: pageBreaks);
  if (from > 0) {
    fragments = <_Fragment>[
      for (final _Fragment f in fragments)
        if (f.start + f.length > from) f.from(from),
    ];
  }
  final WoListLabel? shownLabel = from > 0 ? null : label;
  if (obstacles.isEmpty) {
    final _LineBreaker breaker = newBreaker(null)..run(fragments, label: shownLabel);
    return WoParagraphLayout._(breaker.lines, format, width, label?.text, noteMarks);
  }
  // Which room a line has depends on its height, which is known only with
  // its text: again from the start with the height found.
  final Map<int, int> heights = <int, int>{};
  for (int tries = 0;; tries++) {
    final _LineBreaker breaker = newBreaker(tries < 100 ? heights : null);
    try {
      breaker.run(<_Fragment>[...fragments], label: shownLabel);
      return WoParagraphLayout._(breaker.lines, format, width, label?.text, noteMarks, isWrapped: true);
    } on _OtherHeight {
      continue;
    }
  }
}

// ------------------------------------------------------------------ pieces

// A piece of text that is measured as a whole.
class _Fragment {
  _Fragment(this.kind, this.text, this.start, this.length, this.format, this.metrics, this.fontSize,
      this.shift, this.track);

  final WoBoxKind kind;
  final String text;
  final int start;
  final int length;
  final WoRunFormat format;
  final WoFontMetrics metrics;
  final int fontSize;
  final int shift;
  final WoLayoutTrack? track;

  // A break is allowed after this fragment.
  bool breakAfter = false;

  // Soft hyphen: zero width, a break opportunity that shows a hyphen.
  bool softHyphen = false;

  // A line ends after it: 'break', 'page' or 'column'.
  String? lineEnd;

  // The object of an object fragment, if known.
  WoObject? object;

  late final int width = _measure();

  int _measure() {
    if (kind == WoBoxKind.tab || softHyphen || lineEnd != null) return 0;
    if (kind == WoBoxKind.object) {
      final WoObject? o = object;
      if (o != null && o.isFloating) return 0;
      return o?.width ?? metrics.unitsToTwips(metrics.unitsPerEm, fontSize);
    }
    return _width(text, format, metrics, fontSize);
  }

  // The part from [offset] in the text on.
  _Fragment from(int offset) => offset <= start || text.length != length
      ? this
      : (_Fragment(kind, text.substring(offset - start), offset, length - (offset - start), format, metrics, fontSize, shift, track)
        ..breakAfter = breakAfter);

  WoLayoutBox box() => WoLayoutBox._(
        kind: kind,
        text: kind == WoBoxKind.text ? text : '',
        start: start,
        length: length,
        format: format,
        metrics: metrics,
        fontSize: fontSize,
        x: 0,
        width: width,
        baselineShift: shift,
        object: object,
        track: track,
      );
}

int _width(String text, WoRunFormat format, WoFontMetrics metrics, int fontSize) {
  final int units = metrics.widthOf(text, kerning: format.kerning);
  int twips = metrics.unitsToTwips(units, fontSize);
  if (format.scale != 100) twips = (twips * format.scale + 50) ~/ 100;
  return twips + format.characterSpacing * woVisibleLength(text);
}

// The metrics for a short text that stays one box (labels, note marks): of
// its first character, or of the first one that needs another font.
WoFontMetrics _metricsOfAll(WoRunFormat format, String text) {
  if (text.isEmpty) return woLayoutMetrics(format, 0x20);
  for (final int c in text.runes) {
    final WoFontMetrics m = woLayoutMetrics(format, c);
    if (!identical(m, woLayoutLineMetrics(format, m))) return m;
  }
  return woLayoutMetrics(format, text.runes.first);
}

bool _isSpace(int c) => c == 0x20 || c == 0x3000;

bool _breaksAfter(int c) => c == 0x2D || c == 0x2013 || c == 0x2014;

// Splits the runs into fragments: text in one font without a break
// opportunity inside, spaces, tabs, line ends, objects.
List<_Fragment> _fragments(List<WoLayoutRun> runs, Map<int, WoObject> objects, Map<int, String> noteMarks,
    Map<int, WoLayoutTrack> tracks, {required bool pageBreaks}) {
  final List<_Fragment> result = <_Fragment>[];
  int offset = 0;
  for (int r = 0; r < runs.length; r++) {
    final WoLayoutRun run = runs[r];
    final WoRunFormat format = run.format;
    final int runStart = offset;
    final WoLayoutTrack? track = tracks[r];
    // deleted text takes no place
    final bool deleted = track?.deletion != null;
    int deletedObjects = 0;
    if (!deleted) offset += run.text.length;
    if (format.hidden) continue;
    final StringBuffer text = StringBuffer();
    WoBoxKind? kind;
    WoFontMetrics? metrics;
    int size = format.fontSize;
    int start = runStart;
    int position = runStart;

    void flush() {
      if (kind == null || text.isEmpty) {
        kind = null;
        text.clear();
        return;
      }
      final int shift = _shiftOf(format);
      result.add(_Fragment(kind!, text.toString(), start, position - start, format, metrics!, size, shift, track));
      text.clear();
      kind = null;
    }

    final List<int> runes = run.text.runes.toList();
    for (int index = 0; index < runes.length; index++) {
      final int c = runes[index];
      final int length = deleted ? 0 : (c > 0xFFFF ? 2 : 1);
      // A combining accent belongs to the letter before it.
      if (kind == WoBoxKind.text && woIsCombiningMark(c)) {
        text.writeCharCode(c);
        position += length;
        continue;
      }
      if (c == 0x09 || c == 0x0A || c == 0x0C || c == 0x0E || c == 0xAD || c == 0xFFFC) {
        flush();
        if (deleted && c != 0x09) {
          if (c == 0xFFFC) {
            final WoObject? object = deletedObjects < track!.objects.length ? track.objects[deletedObjects] : null;
            deletedObjects++;
            if (object?.width == null || object!.isFloating) continue;
            result.add(_Fragment(WoBoxKind.object, '', position, 0, format, woLayoutMetrics(format, 0x20),
                format.fontSize, _shiftOf(format), track)
              ..object = object);
          } else if (result.isNotEmpty) {
            result.last.breakAfter = true;
          }
          continue;
        }
        final String? mark = c == 0xFFFC ? noteMarks[position] : null;
        if (mark != null) {
          final WoFontMetrics m = _metricsOfAll(format, mark);
          result.add(_Fragment(WoBoxKind.text, mark, position, length, format, m, _sizeOf(format), _shiftOf(format), track));
          position += length;
          start = position;
          continue;
        }
        final WoFontMetrics m = woLayoutMetrics(format, 0x20);
        final WoBoxKind k = c == 0xFFFC ? WoBoxKind.object : (c == 0x09 ? WoBoxKind.tab : WoBoxKind.text);
        final _Fragment f = _Fragment(k, '', position, length, format, m, format.fontSize, _shiftOf(format), track);
        if (c == 0xFFFC) f.object = objects[position];
        if (c == 0x0A) f.lineEnd = 'break';
        if (c == 0x0C && pageBreaks) f.lineEnd = 'page';
        if (c == 0x0E && pageBreaks) f.lineEnd = 'column';
        if (c == 0xAD) {
          f.softHyphen = true;
          f.breakAfter = true;
        }
        result.add(f);
        position += length;
        start = position;
        continue;
      }
      // Capitals: the text is drawn as capitals; small capitals smaller.
      int shown = c;
      int shownSize = _sizeOf(format);
      if (format.caps || format.smallCaps) {
        final String upper = String.fromCharCode(c).toUpperCase();
        if (upper.runes.length == 1 && upper.runes.first != c) {
          shown = upper.runes.first;
          if (format.smallCaps && !format.caps) shownSize = (shownSize * 4 + 2) ~/ 5;
        }
      }
      final WoBoxKind k = _isSpace(c) ? WoBoxKind.space : WoBoxKind.text;
      int end = index + 1;
      while (end < runes.length && woIsCombiningMark(runes[end])) {
        end++;
      }
      final WoFontMetrics m = end == index + 1 || k == WoBoxKind.space
          ? woLayoutMetrics(format, shown)
          : woLayoutClusterMetrics(format, String.fromCharCodes(<int>[shown, ...runes.sublist(index + 1, end)]));
      if (kind != k || !identical(metrics, m) || size != shownSize) {
        flush();
        kind = k;
        metrics = m;
        size = shownSize;
        start = position;
      }
      text.writeCharCode(shown);
      position += length;
      if (k == WoBoxKind.text && _breaksAfter(c)) {
        flush();
        result.last.breakAfter = true;
        start = position;
      }
    }
    flush();
  }
  return result;
}

int _sizeOf(WoRunFormat format) =>
    format.verticalAlign == null ? format.fontSize : (format.fontSize * 2 + 1) ~/ 3;

// Superscript raised by a third, subscript lowered by a sixth of the
// run's size; w:position in half points.
int _shiftOf(WoRunFormat format) {
  int shift = format.position * 10;
  if (format.verticalAlign == 'superscript') shift += format.fontSize * 10 ~/ 3;
  if (format.verticalAlign == 'subscript') shift -= format.fontSize * 10 ~/ 6;
  return shift;
}

// ------------------------------------------------------------ line breaking

// A line is of another height than expected and has other room therefore.
class _OtherHeight implements Exception {
  const _OtherHeight();
}

// The least room for text beside an obstacle, with the indent (measured in
// Word: a quarter of an inch, with every font and size).
const int _leastRoom = 360;

class _LineBreaker {
  _LineBreaker(this.format, this.markFormat, this.width, this.defaultTabStop, this.hyphenation,
      {required this.compressSpaces, required this.word2013, this.obstacles = const <WoObstacle>[],
      this.above = 0, this.space = 0, this.heights});

  // ---- obstacles: the text of a line is in one or more parts side by side

  final List<WoObstacle> obstacles;

  // The space for a border above the first line, and the one between the
  // paragraphs, which the first line takes with it.
  final int above;
  final int space;

  // The heights expected of the lines, found in the attempts before; null
  // to take the lines as they come.
  final Map<int, int>? heights;

  // The top of the current line, with [_skip] free above it.
  int _top = 0;
  int _skip = 0;
  int _height = 0;

  // The parts of the line, and the current one with its first box.
  List<({int left, int right})> _parts = const <({int left, int right})>[];
  int _part = 0;
  int _partStart = 0;

  int get _outerLeft => format.indentLeft + min<int>(0, _firstLine ? format.indentFirstLine : 0);
  int get _outerRight => width - format.indentRight;

  // How far obstacles move the text of the line to the right.
  int get _moved => _parts.isEmpty ? 0 : _parts.first.left - _outerLeft;

  // The obstacles beside a line at [top], with what it leaves free for them.
  List<({WoObstacle obstacle, List<({int left, int right})> spans})> _beside(int top, int height) {
    final int from = lines.isEmpty ? top - space : top + above;
    final int to = top + above + max<int>(1, height);
    final List<({WoObstacle obstacle, List<({int left, int right})> spans})> result =
        <({WoObstacle obstacle, List<({int left, int right})> spans})>[];
    for (final WoObstacle o in obstacles) {
      if (o.top >= to || o.bottom <= from || o.right <= _outerLeft || o.left >= _outerRight) continue;
      List<({int left, int right})> spans = o.outline?.spans(from, to) ?? <({int left, int right})>[(left: o.left, right: o.right)];
      if (spans.isEmpty) continue;
      if (o.wrap != WoWrap.through || o.side != WoWrapSide.both) {
        spans = <({int left, int right})>[(left: spans.first.left, right: spans.last.right)];
      }
      result.add((obstacle: o, spans: spans));
    }
    return result;
  }

  // The room for a line at [top].
  List<({int left, int right})> _roomAt(int top, int height) {
    // the least room counts from the edges of the text area
    final int left = min(0, _outerLeft);
    final int right = max(width, _outerRight);
    List<({int left, int right})> room = <({int left, int right})>[(left: left, right: right)];
    for (final (obstacle: WoObstacle o, spans: List<({int left, int right})> spans) in _beside(top, height)) {
      if (o.wrap == WoWrap.topAndBottom) return const <({int left, int right})>[];
      final bool moreOnLeft = spans.first.left - _outerLeft > _outerRight - spans.last.right;
      final bool onLeft = o.side == WoWrapSide.both || o.side == WoWrapSide.left || o.side == WoWrapSide.largest && moreOnLeft;
      final bool onRight =
          o.side == WoWrapSide.both || o.side == WoWrapSide.right || o.side == WoWrapSide.largest && !moreOnLeft;
      for (final ({int left, int right}) s in spans) {
        room = <({int left, int right})>[
          for (final ({int left, int right}) r in room) ...<({int left, int right})>[
            if (onLeft && r.left < s.left) (left: r.left, right: min(r.right, s.left)),
            if (onRight && r.right > s.right) (left: max(r.left, s.right), right: r.right),
          ],
        ];
      }
    }
    final int least = min(_leastRoom, right - left);
    return <({int left, int right})>[
      for (final ({int left, int right}) r in room)
        if (r.right - r.left >= least && r.right > _outerLeft && r.left < _outerRight)
          (left: max(r.left, _outerLeft), right: min(r.right, _outerRight)),
    ];
  }

  // Finds the room for the next line, further down if there is none.
  ({int skip, List<({int left, int right})> parts}) _findRoom(int height, {int from = 0}) {
    int skip = from;
    while (true) {
      final List<({int left, int right})> parts = _roomAt(_top + skip, height);
      if (parts.isNotEmpty) return (skip: skip, parts: parts);
      final int below = _below(_top + skip, height);
      if (below <= skip) return (skip: skip, parts: <({int left, int right})>[(left: _outerLeft, right: _outerRight)]);
      skip = below;
    }
  }

  // How far a line at [top] has to go down to leave the first obstacle.
  int _below(int top, int height) {
    int? bottom;
    for (final (obstacle: WoObstacle o, spans: _) in _beside(top, height)) {
      // along an outline it goes down by its own height at a time
      // (measured in Word)
      final int end = o.outline == null ? o.bottom : top + above + max<int>(1, height);
      if (bottom == null || end < bottom) bottom = end;
    }
    return bottom == null ? 0 : bottom - (lines.isEmpty ? -space : above) - _top;
  }

  void _startLine({int skip = 0}) {
    if (obstacles.isNotEmpty) {
      final ({int skip, List<({int left, int right})> parts}) room = _findRoom(_height, from: skip);
      _skip = room.skip;
      _parts = room.parts;
    }
    _part = 0;
    _partStart = _boxes.length;
    _x = _left;
  }

  // Whether the part of the line has text.
  bool get _hasText => _boxes.skip(_partStart).any((WoLayoutBox b) => b.kind != WoBoxKind.space);

  // Goes to the next part of the line. False if there is none.
  bool _nextPart() {
    if (_part + 1 >= _parts.length) return false;
    _finishPart(last: false, wraps: true);
    _part++;
    _partStart = _boxes.length;
    _reach = null;
    _x = _left;
    return true;
  }

  // Looks for more room for a word that does not fit into an empty part.
  // False if the line has all the room there is.
  bool _moreRoom() {
    if (_parts.isEmpty || _parts.length == 1 && _parts.first == (left: _outerLeft, right: _outerRight)) return false;
    if (_nextPart()) return true;
    if (_boxes.isNotEmpty) {
      _endLine('wrap');
      return true;
    }
    // Before Word 2013 the word is broken instead (measured).
    if (!word2013) return false;
    final int below = _below(_top + _skip, _height);
    if (below <= _skip) return false;
    _startLine(skip: below);
    return true;
  }

  // The [line] is complete: whether it has the room that it was given.
  void _checkHeight(WoLayoutLine line) {
    final Map<int, int>? known = heights;
    final int index = lines.length - 1;
    if (known != null && line.height != _height && !(known.containsKey(index) && line.height < _height)) {
      lines.removeLast();
      final ({int skip, List<({int left, int right})> parts}) room = _findRoom(line.height);
      bool same = room.skip == _skip && room.parts.length == _parts.length;
      for (int i = 0; same && i < _parts.length; i++) {
        same = room.parts[i] == _parts[i];
      }
      if (!same) {
        known[index] = line.height;
        known.removeWhere((int k, int _) => k > index);
        throw const _OtherHeight();
      }
      lines.add(line);
    }
    line
      ..skip = _skip
      ..top = _top + _skip;
    _top = line.top + line.height;
    _height = known?[lines.length] ?? line.height;
  }

  final WoParagraphFormat format;
  final WoRunFormat markFormat;
  final int width;
  final int defaultTabStop;
  final WoHyphenation? hyphenation;
  final bool compressSpaces;
  final bool word2013;

  // Lines in a row that end with a hyphen.
  int _hyphenatedLines = 0;

  final List<WoLayoutLine> lines = <WoLayoutLine>[];
  List<WoLayoutBox> _boxes = <WoLayoutBox>[];
  int _x = 0;

  // A tab whose alignment (right, center, decimal) waits for the text
  // after it: the tab box, its stop and the index of the first box after it.
  ({WoLayoutBox tab, int stop, String alignment, int first})? _pendingTab;

  // Whether the text starts with that of the paragraph.
  bool atStart = true;

  bool get _firstLine => atStart && lines.isEmpty;

  int get _left =>
      _part > 0 ? _parts[_part].left : format.indentLeft + (_firstLine ? format.indentFirstLine : 0) + _moved;

  // Where the lines end, and where the current one does: a tab to a stop
  // behind that lets the text of the line go further (see [_tab]).
  int get _baseRight => _parts.isEmpty ? width - format.indentRight : _parts[_part].right;

  int? _reach;

  int get _right => _reach ?? _baseRight;

  // The boxes of the list label and what follows it, at the start of the
  // first line, and the height of the font of a bullet, if known.
  int _labelBoxes = 0;
  WoFontHeight? _labelHeight;

  void run(List<_Fragment> fragments, {WoListLabel? label}) {
    if (obstacles.isNotEmpty) {
      final WoLayoutLine first = WoLayoutLine._(<WoLayoutBox>[
        ...fragments.where((_Fragment f) => f.kind != WoBoxKind.object && f.lineEnd == null).take(1).map(
            (_Fragment f) => f.box()),
      ], 'wrap');
      _measureLine(first, labelBoxes: 0);
      _height = heights?[0] ?? first.height;
    }
    _startLine();
    if (label != null) _placeLabel(label);
    int i = 0;
    while (i < fragments.length) {
      final _Fragment f = fragments[i];
      if (f.lineEnd != null) {
        _endLine(f.lineEnd!);
        i++;
        continue;
      }
      if (f.kind == WoBoxKind.tab) {
        _tab(f);
        i++;
        continue;
      }
      // A word: text fragments up to a break opportunity, then spaces.
      int j = i;
      int wordWidth = 0;
      while (j < fragments.length && fragments[j].kind != WoBoxKind.space &&
          fragments[j].kind != WoBoxKind.tab && fragments[j].lineEnd == null) {
        wordWidth += fragments[j].width;
        j++;
        if (fragments[j - 1].breakAfter || fragments[j - 1].kind == WoBoxKind.object) break;
      }
      int k = j;
      while (k < fragments.length && fragments[k].kind == WoBoxKind.space) {
        k++;
      }
      // Word 2013 and later: a justified line takes the word if its spaces
      // may shrink enough.
      final bool compressed = _x + wordWidth > _right && _hasText && _fitsCompressed(wordWidth);
      if (_x + wordWidth > _right && _hasText && !compressed) {
        if (j == i + 1 && _hyphenate(fragments, i)) {
          // The rest of the word is now fragments[i], on the next line.
          continue;
        }
        if (!_nextPart()) _endLine('wrap');
        // (there it may be compressed or hyphenated)
        if (obstacles.isNotEmpty) continue;
      }
      if (_x + wordWidth > _right && !compressed && _moreRoom()) continue;
      if (_x + wordWidth > _right && !compressed) {
        _placeBroken(fragments.sublist(i, j));
      } else {
        for (int n = i; n < j; n++) {
          _place(fragments[n].box());
        }
      }
      for (int n = j; n < k; n++) {
        _place(fragments[n].box());
      }
      i = k;
    }
    // Behind a page break at its end the paragraph has no line on the next
    // page (behind a column break it has one).
    if (fragments.lastOrNull?.lineEnd != 'page') _endLine('paragraph');
    if (obstacles.isEmpty) _verticalMetrics();
  }

  // The label of a list item and what follows it.
  void _placeLabel(WoListLabel label) {
    _placeLabelBoxes(label);
    _labelBoxes = _boxes.length;
    _labelHeight = label.level.isBullet ? woLayoutFontHeight(label.level.font ?? '') : null;
  }

  void _placeLabelBoxes(WoListLabel label) {
    final WoRunFormat format = label.format;
    final WoFontMetrics spaceMetrics = woLayoutMetrics(format, 0x20);
    if (label.text.isNotEmpty) {
      final WoFontMetrics metrics = _metricsOfAll(format, label.text);
      final int size = _sizeOf(format);
      final int width = _width(label.text, format, metrics, size);
      final int x = switch (label.level.alignment) {
        'right' => _x - width,
        'center' => _x - width ~/ 2,
        _ => _x,
      };
      _boxes.add(WoLayoutBox._(
        kind: WoBoxKind.label, text: label.text, start: 0, length: 0, format: format, metrics: metrics,
        fontSize: size, x: x, width: width, baselineShift: _shiftOf(format),
      ));
      _x = x + width;
    }
    switch (label.level.suffix) {
      case 'nothing':
        break;
      case 'space':
        _place(WoLayoutBox._(
          kind: WoBoxKind.space, text: '', start: 0, length: 0, format: format, metrics: spaceMetrics,
          fontSize: format.fontSize, x: 0, width: _width(' ', format, spaceMetrics, format.fontSize), baselineShift: 0,
        ));
      default:
        _tab(_Fragment(WoBoxKind.tab, '', 0, 0, format, spaceMetrics, format.fontSize, 0, null));
    }
  }

  void _place(WoLayoutBox box) {
    box.x = _x;
    _x += box.width;
    _boxes.add(box);
  }

  // Word 2013 and later: whether a word that overhangs the line still fits
  // if the spaces of the line shrink (measured in Word: by at most a
  // quarter, and the overhang at most 0.341 of the word with the space
  // before it).
  bool _fitsCompressed(int wordWidth) {
    if (!compressSpaces || _pendingTab != null) return false;
    final int overhang = _x + wordWidth - _right;
    int first = _partStart;
    for (int i = _boxes.length - 1; i >= _partStart; i--) {
      if (_boxes[i].kind == WoBoxKind.tab) {
        first = i + 1;
        break;
      }
    }
    int spaces = 0;
    for (int i = first; i < _boxes.length; i++) {
      if (_boxes[i].kind == WoBoxKind.space) spaces += _boxes[i].width;
    }
    final int spaceBefore = _boxes.isNotEmpty && _boxes.last.kind == WoBoxKind.space ? _boxes.last.width : 0;
    return overhang * 4 <= spaces && overhang * 1000 <= 341 * (wordWidth + spaceBefore);
  }

  static final RegExp _letters = RegExp(r'^(\P{L}*)(\p{L}+)(\P{L}*)$', unicode: true);

  // Hyphenates the word fragments[index] at the end of the line if the
  // rules allow it: places the first part and a hyphen, ends the line and
  // puts the rest of the word into fragments[index].
  bool _hyphenate(List<_Fragment> fragments, int index) {
    final WoHyphenation? settings = hyphenation;
    if (settings == null) return false;
    final _Fragment f = fragments[index];
    if (f.kind != WoBoxKind.text || f.softHyphen || f.lineEnd != null || f.text.length != f.length) return false;
    if (settings.consecutiveLimit > 0 && _hyphenatedLines >= settings.consecutiveLimit) return false;
    // Only where wrapping would leave more than the zone free.
    int contentRight = _left;
    for (int i = _boxes.length - 1; i >= _partStart; i--) {
      if (_boxes[i].kind != WoBoxKind.space) {
        contentRight = _boxes[i].x + _boxes[i].width;
        break;
      }
    }
    if (_right - contentRight <= settings.zone) return false;
    final String? language = f.format.language;
    if (language == null) return false;
    final WoHyphenator? hyphenator = settings.hyphenatorFor(language);
    if (hyphenator == null) return false;
    final RegExpMatch? match = _letters.firstMatch(f.text);
    if (match == null) return false;
    final String word = match.group(2)!;
    if (!settings.capitals &&
        (f.format.caps || f.format.smallCaps || (word == word.toUpperCase() && word != word.toLowerCase()))) {
      return false;
    }
    final int offset = match.group(1)!.length;
    final List<int> positions = hyphenator.positions(word);
    final int hyphenWidth = _width('-', f.format, f.metrics, f.fontSize);
    for (int n = positions.length - 1; n >= 0; n--) {
      final int at = offset + positions[n];
      final String head = f.text.substring(0, at);
      final int headWidth = _width(head, f.format, f.metrics, f.fontSize);
      if (_x + headWidth + hyphenWidth > _right) continue;
      _place(_Fragment(f.kind, head, f.start, at, f.format, f.metrics, f.fontSize, f.shift, f.track).box());
      _place(WoLayoutBox._(
        kind: WoBoxKind.hyphen, text: '-', start: f.start + at, length: 0, format: f.format,
        metrics: f.metrics, fontSize: f.fontSize, x: 0, width: hyphenWidth, baselineShift: f.shift, track: f.track,
      ));
      if (!_nextPart()) _endLine('wrap');
      fragments[index] = _Fragment(
          f.kind, f.text.substring(at), f.start + at, f.length - at, f.format, f.metrics, f.fontSize, f.shift, f.track)
        ..breakAfter = f.breakAfter;
      return true;
    }
    return false;
  }

  // A word that does not fit on an empty line: break between characters.
  void _placeBroken(List<_Fragment> word) {
    for (final _Fragment f in word) {
      if (f.kind != WoBoxKind.text || f.text.isEmpty) {
        if (_x + f.width > _right && _boxes.length > _partStart && !_nextPart()) _endLine('wrap');
        _place(f.box());
        continue;
      }
      final StringBuffer part = StringBuffer();
      int partStart = f.start;
      int position = f.start;
      for (final int c in f.text.runes) {
        final String next = '$part${String.fromCharCode(c)}';
        final int w = _width(next, f.format, f.metrics, f.fontSize);
        if (_x + w > _right && (part.isNotEmpty || _boxes.length > _partStart)) {
          if (part.isNotEmpty) _placePart(f, part.toString(), partStart, position);
          if (!_nextPart()) _endLine('wrap');
          part.clear();
          partStart = position;
        }
        part.writeCharCode(c);
        if (f.length > 0) position += c > 0xFFFF ? 2 : 1;
      }
      if (part.isNotEmpty) _placePart(f, part.toString(), partStart, position);
    }
  }

  void _placePart(_Fragment f, String text, int start, int end) {
    final _Fragment part = _Fragment(f.kind, text, start, end - start, f.format, f.metrics, f.fontSize, f.shift, f.track);
    _place(part.box());
  }

  void _tab(_Fragment f) {
    _alignPendingTab();
    // The next custom stop after x, else the next default stop; a hanging
    // indent counts as a stop on the first line.
    ({int position, String alignment, String leader})? stop;
    bool custom = false;
    for (final WoTabStop tab in format.tabs) {
      if (tab.alignment == 'bar') continue;
      if (tab.position > _x) {
        stop = (position: tab.position, alignment: tab.alignment, leader: tab.leader);
        custom = true;
        break;
      }
    }
    final int hanging = format.indentLeft + _moved;
    if (_firstLine && _part == 0 && format.indentFirstLine < 0 && hanging > _x &&
        (stop == null || hanging < stop.position)) {
      stop = (position: hanging, alignment: 'left', leader: 'none');
      custom = false;
    }
    stop ??= (position: (_x ~/ defaultTabStop + 1) * defaultTabStop, alignment: 'left', leader: 'none');
    // A custom stop behind the end of the line (measured in Word). Word 2013
    // and later: one before the edge of the text area counts, and the line
    // then goes up to that edge; at one behind it the text after a right,
    // center or decimal tab ends at the end of the line, a left one wraps.
    // Before: every one counts, and the text goes on over the edge.
    if (custom && stop.position > _right) {
      if (!word2013) {
        _reach = 1 << 30;
      } else if (stop.position <= width) {
        _reach = width;
      } else if (stop.alignment != 'left' && _x < _right) {
        stop = (position: _right, alignment: 'right', leader: stop.leader);
      }
    }
    if (stop.position > (custom ? _right : _baseRight) && _boxes.length > _partStart && (custom || _reach == null)) {
      if (!_nextPart()) _endLine('wrap');
      _tab(f);
      return;
    }
    final WoLayoutBox box = f.box();
    if (stop.leader != 'none') box.leader = stop.leader;
    _place(box);
    if (stop.alignment == 'left') {
      box.width = stop.position > (custom ? _right : _baseRight) ? 0 : stop.position - box.x;
      _x = box.x + box.width;
    } else {
      box.width = 0;
      _pendingTab = (tab: box, stop: stop.position, alignment: stop.alignment, first: _boxes.length);
    }
  }

  // Moves the text after a right, center or decimal tab into place.
  void _alignPendingTab() {
    final ({WoLayoutBox tab, int stop, String alignment, int first})? pending = _pendingTab;
    if (pending == null) return;
    _pendingTab = null;
    int textWidth = 0;
    int beforeDecimal = 0;
    bool decimalFound = false;
    for (int i = pending.first; i < _boxes.length; i++) {
      final WoLayoutBox b = _boxes[i];
      if (pending.alignment == 'decimal' && !decimalFound) {
        final int dot = b.text.indexOf(RegExp('[.,]'));
        if (dot >= 0) {
          beforeDecimal += _width(b.text.substring(0, dot), b.format, b.metrics, b.fontSize);
          decimalFound = true;
        } else {
          beforeDecimal += b.width;
        }
      }
      if (i < _boxes.length - 1 || b.kind != WoBoxKind.space) textWidth += b.width;
    }
    int target = switch (pending.alignment) {
      'right' => pending.stop - textWidth,
      'center' => pending.stop - textWidth ~/ 2,
      'decimal' => pending.stop - beforeDecimal,
      _ => pending.tab.x,
    };
    // not over the end of the line
    if (target + textWidth > _right) target = _right - textWidth;
    final int tabWidth = target > pending.tab.x ? target - pending.tab.x : 0;
    pending.tab.width = tabWidth;
    for (int i = pending.first; i < _boxes.length; i++) {
      _boxes[i].x += tabWidth;
    }
    _x += tabWidth;
  }

  void _endLine(String end) {
    _finishPart(last: end == 'paragraph', wraps: end == 'wrap');
    final WoLayoutLine line = WoLayoutLine._(_boxes, end);
    if (_boxes.isEmpty && _parts.isNotEmpty) {
      line.emptyX = switch (format.alignment) {
        'center' => (_left + _baseRight) ~/ 2,
        'right' || 'end' => _baseRight,
        _ => _left,
      };
    }
    lines.add(line);
    if (obstacles.isNotEmpty) {
      _measureLine(line, labelBoxes: lines.length == 1 ? _labelBoxes : 0);
      _checkHeight(line);
    }
    _boxes = <WoLayoutBox>[];
    _reach = null;
    _startLine();
  }

  // The text of a part of the line is complete.
  void _finishPart({required bool last, required bool wraps}) {
    _alignPendingTab();
    // A soft hyphen where the line wraps shows a hyphen.
    if (wraps) {
      for (int i = _boxes.length - 1; i >= _partStart; i--) {
        final WoLayoutBox b = _boxes[i];
        if (b.kind == WoBoxKind.space) continue;
        if (b.kind == WoBoxKind.text && b.text.isEmpty && b.length == 1) {
          final int w = _width('-', b.format, b.metrics, b.fontSize);
          _boxes[i] = WoLayoutBox._(
            kind: WoBoxKind.hyphen, text: '-', start: b.start, length: b.length, format: b.format,
            metrics: b.metrics, fontSize: b.fontSize, x: b.x, width: w, baselineShift: b.baselineShift, track: b.track,
          );
        }
        break;
      }
    }
    WoBoxKind? lastKind;
    for (int i = _boxes.length - 1; i >= _partStart; i--) {
      if (_boxes[i].kind != WoBoxKind.space) {
        lastKind = _boxes[i].kind;
        break;
      }
    }
    _hyphenatedLines = wraps && lastKind == WoBoxKind.hyphen ? _hyphenatedLines + 1 : 0;
    _align(last);
  }

  // The right edge of the text in the current part, without spaces at its
  // end.
  int get _contentRight {
    for (int i = _boxes.length - 1; i >= _partStart; i--) {
      if (_boxes[i].kind != WoBoxKind.space) return _boxes[i].x + _boxes[i].width;
    }
    return _boxes[_partStart].x;
  }

  void _align(bool last) {
    final List<WoLayoutBox> boxes = _boxes;
    if (boxes.length == _partStart) return;
    final int free = _baseRight - _contentRight;
    if (free == 0 || (free < 0 && (!compressSpaces || _reach != null))) return;
    // Alignment applies to the text after the last tab.
    int first = _partStart;
    for (int i = boxes.length - 1; i >= _partStart; i--) {
      if (boxes[i].kind == WoBoxKind.tab) {
        first = i + 1;
        break;
      }
    }
    if (free < 0) {
      // A compressed justified line, also the last one of the paragraph.
      _justify(boxes, first, free);
      return;
    }
    switch (format.alignment) {
      case 'center':
        _shift(boxes, first, free ~/ 2);
      case 'right':
        _shift(boxes, first, free);
      case 'both' || 'distribute':
        if (last && format.alignment == 'both') return;
        _justify(boxes, first, free);
    }
  }

  // Distributes [free] (negative to shrink) evenly over the spaces from
  // [first] on, except trailing ones.
  void _justify(List<WoLayoutBox> boxes, int first, int free) {
    int end = boxes.length;
    while (end > first && boxes[end - 1].kind == WoBoxKind.space) {
      end--;
    }
    final List<WoLayoutBox> spaces = <WoLayoutBox>[
      for (int i = first; i < end; i++)
        if (boxes[i].kind == WoBoxKind.space) boxes[i],
    ];
    if (spaces.isEmpty) return;
    final int each = free ~/ spaces.length;
    int rest = free - each * spaces.length;
    int added = 0;
    for (int i = first; i < boxes.length; i++) {
      final WoLayoutBox b = boxes[i];
      b.x += added;
      if (i < end && b.kind == WoBoxKind.space) {
        final int extra = each + (rest > 0 ? 1 : (rest < 0 ? -1 : 0));
        if (rest > 0) rest--;
        if (rest < 0) rest++;
        b.width += extra;
        added += extra;
      }
    }
  }

  void _shift(List<WoLayoutBox> boxes, int first, int by) {
    for (int i = first; i < boxes.length; i++) {
      boxes[i].x += by;
    }
  }

  // Heights and baselines of all lines.
  void _verticalMetrics() {
    int top = 0;
    for (final WoLayoutLine line in lines) {
      _measureLine(line, labelBoxes: identical(line, lines.first) ? _labelBoxes : 0);
      line.top = top;
      top += line.height;
    }
  }

  // The height and the baseline of [line], which begins with [labelBoxes]
  // for the list label.
  void _measureLine(WoLayoutLine line, {required int labelBoxes}) {
    final WoFontMetrics markMetrics = woLayoutMetrics(markFormat, 0x20);
    int ascent = 0;
    int descent = 0;
    // As in Word (measured): the Windows ascent and descent, and above
    // them the external leading of GDI, the part of the hhea height
    // (with its line gap) beyond them (Times New Roman, Arial).
    void measureHeight(WoFontHeight h, int size) {
      // twips = units * half points * 10 / 2048
      final int a = (h.ascent * size * 10 + 1024) ~/ 2048;
      final int d = (h.descent * size * 10 + 1024) ~/ 2048;
      if (a > ascent) ascent = a;
      if (d > descent) descent = d;
    }

    // [font] is what the document names, [m] what stands in for it.
    void measure(String font, WoFontMetrics m, int size) {
      final WoFontHeight? known = woLayoutFontHeight(font);
      if (known != null) return measureHeight(known, size);
      final int leading = m.hheaAscender - m.hheaDescender + m.hheaLineGap - m.winAscent - m.winDescent;
      final int a = m.unitsToTwips(m.winAscent + (leading > 0 ? leading : 0), size);
      final int d = m.unitsToTwips(m.winDescent, size);
      if (a > ascent) ascent = a;
      if (d > descent) descent = d;
    }

    void measureBox(WoLayoutBox b) {
      final bool ascii = b.text.isEmpty || b.text.codeUnitAt(0) < 0x80;
      measure(ascii ? b.format.font : b.format.fontOther, woLayoutLineMetrics(b.format, b.metrics, b.text),
          b.format.fontSize);
      final WoFontHeight? symbols = woLayoutSymbolHeight(b.format, b.text);
      if (symbols != null) measureHeight(symbols, b.format.fontSize);
    }

    // Of a list label only the ascent counts, and nothing of the tab or
    // space behind it (measured with labels of 30 pt before text of 11 pt).
    for (final WoLayoutBox b in line.boxes.take(labelBoxes)) {
      if (b.kind != WoBoxKind.label) continue;
      if (_labelHeight != null) {
        measureHeight(_labelHeight!, b.format.fontSize);
      } else {
        measureBox(b);
      }
    }
    descent = 0;

    // (measured: a floating object does not count beside text)
    final bool onlyFloating = line.boxes.skip(labelBoxes).every((WoLayoutBox b) => b.object?.isFloating ?? false);
    for (final WoLayoutBox b in line.boxes.skip(labelBoxes)) {
      if (!onlyFloating && (b.object?.isFloating ?? false)) continue;
      measureBox(b);
      // an inline drawing stands on the baseline
      if (b.objectHeight > ascent) ascent = b.objectHeight;
    }
    if (line.boxes.length <= labelBoxes) measure(markFormat.font, markMetrics, markFormat.fontSize);
    final int natural = ascent + descent;
    final int height = switch (format.lineRule) {
      'exact' => format.lineSpacing,
      'atLeast' => format.lineSpacing > natural ? format.lineSpacing : natural,
      _ => (natural * format.lineSpacing + 120) ~/ 240,
    };
    // Measured in PDFs of Word: the extra space of multiple spacing is
    // below the text, that of atLeast above; less than single spacing
    // takes from both in proportion; with exact spacing the baseline is
    // at 4/5 of the height, whatever the font.
    final int baseline = switch (format.lineRule) {
      'exact' => (height * 4 + 2) ~/ 5,
      'atLeast' => height - descent,
      _ => height >= natural ? ascent : (ascent * height / natural).round(),
    };
    line
      ..ascent = ascent
      ..descent = descent
      ..height = height
      ..baseline = baseline;
  }
}
