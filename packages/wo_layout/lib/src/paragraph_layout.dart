// Line breaking of one paragraph.

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_hyphen/wo_hyphen.dart';

import 'fonts.dart';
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
    return o == null || o.floating ? 0 : o.height ?? 0;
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

/// The result of [woLayoutParagraph].
class WoParagraphLayout {
  WoParagraphLayout._(this.lines, this.format, this.width, this.label, this.noteMarks);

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
WoParagraphLayout woLayoutDocumentParagraph(WoDocument document, WoParagraph paragraph, int width,
    {WoHyphenation? hyphenation, bool inTable = false, WoPageNumbers? pageNumbers, Map<int, String>? noteMarks,
    int from = 0, WoParagraph? previous, WoParagraph? next, bool showRevisions = false}) {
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
          'separator' => (kind: object.kind, width: width < 2880 ? width : 2880, height: null, floating: false, picture: null),
          'continuationSeparator' => (kind: object.kind, width: width, height: null, floating: false, picture: null),
          _ => object,
        };
      }
      kept.writeCharCode(c);
      shown++;
    }
    flush();
  }
  while (nextField < fields.length) {
    addField();
  }
  final WoParagraphLayout layout = woLayoutParagraph(
    format: formats.paragraphFormat(paragraph),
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
  );
  if (showRevisions) _showParagraphChanges(document, paragraph, layout);
  if (fields.isNotEmpty) _placeInParagraph(layout, fields, shownAt);
  final WoParagraphFrame? frame = layout._frame =
      WoParagraphFrame.of(document, paragraph, layout.format, width, previous: previous, next: next);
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
  final WoRunFormat format = _trackedFormat(document, document.formats.paragraphMarkFormat(paragraph), track);
  final WoFontMetrics metrics = woLayoutMetrics(format, 0xB6);
  final int size = _sizeOf(format);
  final WoLayoutLine last = layout.lines.last..isChanged = true;
  final WoParagraphFormat f = layout.format;
  final WoLayoutBox? before = last.boxes.lastOrNull;
  final int left = f.indentLeft + (layout.lines.length == 1 ? f.indentFirstLine : 0);
  final int right = layout.width - f.indentRight;
  last._trackedMark = WoLayoutBox._(
    kind: WoBoxKind.text, text: '\u00B6', start: before == null ? 0 : before.start + before.length, length: 0,
    format: format, metrics: metrics, fontSize: size,
    x: before != null
        ? before.x + before.width
        : switch (f.alignment) { 'center' => (left + right) ~/ 2, 'right' || 'end' => right, _ => left },
    width: _width('\u00B6', format, metrics, size), baselineShift: _shiftOf(format), track: track,
  );
}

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
/// as given; floating ones take no space on the line (not placed yet).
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
/// Open: right-to-left text, East Asian line breaking, text wrapping
/// around floating drawings.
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
}) {
  final _LineBreaker breaker = _LineBreaker(
      format, markFormat, width, defaultTabStop, format.suppressAutoHyphens ? null : hyphenation,
      compressSpaces: compressSpaces && (format.alignment == 'both' || format.alignment == 'distribute'),
      word2013: compressSpaces);
  List<_Fragment> fragments = _fragments(runs, objects, noteMarks, tracks, pageBreaks: pageBreaks);
  if (from > 0) {
    breaker.atStart = false;
    fragments = <_Fragment>[
      for (final _Fragment f in fragments)
        if (f.start + f.length > from) f.from(from),
    ];
  }
  breaker.run(fragments, label: from > 0 ? null : label);
  return WoParagraphLayout._(breaker.lines, format, width, label?.text, noteMarks);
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
      if (o != null && o.floating) return 0;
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
            if (object?.width == null || object!.floating) continue;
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

class _LineBreaker {
  _LineBreaker(this.format, this.markFormat, this.width, this.defaultTabStop, this.hyphenation,
      {required this.compressSpaces, required this.word2013});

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

  int get _left => format.indentLeft + (_firstLine ? format.indentFirstLine : 0);

  // Where the lines end, and where the current one does: a tab to a stop
  // behind that lets the text of the line go further (see [_tab]).
  int get _baseRight => width - format.indentRight;

  int? _reach;

  int get _right => _reach ?? _baseRight;

  // The boxes of the list label and what follows it, at the start of the
  // first line, and the height of the font of a bullet, if known.
  int _labelBoxes = 0;
  WoFontHeight? _labelHeight;

  void run(List<_Fragment> fragments, {WoListLabel? label}) {
    _x = _left;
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
      final bool compressed = _x + wordWidth > _right &&
          _boxes.any((WoLayoutBox b) => b.kind != WoBoxKind.space) &&
          _fitsCompressed(wordWidth);
      if (_x + wordWidth > _right && _boxes.any((WoLayoutBox b) => b.kind != WoBoxKind.space) && !compressed) {
        if (j == i + 1 && _hyphenate(fragments, i)) {
          // The rest of the word is now fragments[i], on the next line.
          continue;
        }
        _endLine('wrap');
      }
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
    _verticalMetrics();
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
    int first = 0;
    for (int i = _boxes.length - 1; i >= 0; i--) {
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
    for (int i = _boxes.length - 1; i >= 0; i--) {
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
      _endLine('wrap');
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
        if (_x + f.width > _right && _boxes.isNotEmpty) _endLine('wrap');
        _place(f.box());
        continue;
      }
      final StringBuffer part = StringBuffer();
      int partStart = f.start;
      int position = f.start;
      for (final int c in f.text.runes) {
        final String next = '$part${String.fromCharCode(c)}';
        final int w = _width(next, f.format, f.metrics, f.fontSize);
        if (_x + w > _right && (part.isNotEmpty || _boxes.isNotEmpty)) {
          if (part.isNotEmpty) _placePart(f, part.toString(), partStart, position);
          _endLine('wrap');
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
    if (_firstLine && format.indentFirstLine < 0 && format.indentLeft > _x &&
        (stop == null || format.indentLeft < stop.position)) {
      stop = (position: format.indentLeft, alignment: 'left', leader: 'none');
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
    if (stop.position > (custom ? _right : _baseRight) && _boxes.isNotEmpty && (custom || _reach == null)) {
      _endLine('wrap');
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
    _alignPendingTab();
    final WoLayoutLine line = WoLayoutLine._(_boxes, end);
    final bool last = end == 'paragraph';
    // A soft hyphen where the line wraps shows a hyphen.
    if (end == 'wrap') {
      for (int i = _boxes.length - 1; i >= 0; i--) {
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
    for (int i = _boxes.length - 1; i >= 0; i--) {
      if (_boxes[i].kind != WoBoxKind.space) {
        lastKind = _boxes[i].kind;
        break;
      }
    }
    _hyphenatedLines = end == 'wrap' && lastKind == WoBoxKind.hyphen ? _hyphenatedLines + 1 : 0;
    _align(line, last);
    lines.add(line);
    _boxes = <WoLayoutBox>[];
    _reach = null;
    _x = _left;
  }

  void _align(WoLayoutLine line, bool last) {
    final List<WoLayoutBox> boxes = line.boxes;
    if (boxes.isEmpty) return;
    final int free = _baseRight - line.contentRight;
    if (free == 0 || (free < 0 && (!compressSpaces || _reach != null))) return;
    // Alignment applies to the text after the last tab.
    int first = 0;
    for (int i = boxes.length - 1; i >= 0; i--) {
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
    final WoFontMetrics markMetrics = woLayoutMetrics(markFormat, 0x20);
    int top = 0;
    for (final WoLayoutLine line in lines) {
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
      final int labelBoxes = identical(line, lines.first) ? _labelBoxes : 0;
      for (final WoLayoutBox b in line.boxes.take(labelBoxes)) {
        if (b.kind != WoBoxKind.label) continue;
        if (_labelHeight != null) {
          measureHeight(_labelHeight!, b.format.fontSize);
        } else {
          measureBox(b);
        }
      }
      descent = 0;

      for (final WoLayoutBox b in line.boxes.skip(labelBoxes)) {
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
        ..top = top
        ..height = height
        ..baseline = baseline;
      top += height;
    }
  }
}
