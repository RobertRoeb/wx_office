// Positions in the laid out text: caret, hit testing, moving, selections.

import 'dart:math';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';

import 'page_layout.dart';
import 'paragraph_layout.dart';

part 'smart_spaces.dart';

/// A place between two characters of a paragraph: [offset] in UTF-16 code
/// units of [WoParagraph.text], from 0 to its length.
///
/// Where a line wraps, the end of one line and the start of the next are
/// the same offset; [upstream] says that the caret is shown at the end of
/// the upper line (after End, or a click right of the line). Two positions
/// are equal when paragraph and offset are, whatever [upstream] says.
class WoTextPosition {
  /// Creates a position.
  const WoTextPosition(this.paragraph, this.offset, {this.upstream = false});

  /// The paragraph.
  final WoParagraph paragraph;

  /// The offset in the paragraph's text.
  final int offset;

  /// Whether the caret is shown at the end of the line above where the
  /// offset is also the start of the next line.
  final bool upstream;

  /// The same position with [upstream] set as given.
  WoTextPosition withUpstream(bool upstream) =>
      upstream == this.upstream ? this : WoTextPosition(paragraph, offset, upstream: upstream);

  @override
  bool operator ==(Object other) => other is WoTextPosition && other.paragraph == paragraph && other.offset == offset;

  @override
  int get hashCode => Object.hash(paragraph, offset);

  @override
  String toString() => 'WoTextPosition(${paragraph.paraId}, $offset${upstream ? ', upstream' : ''})';
}

/// Where the caret is drawn: on page [page] (index in the pages), a
/// vertical line at [x] from [y] down for [height], in twips from the top
/// left corner of the page.
typedef WoCaretRect = ({int page, int x, int y, int height});

/// A rectangle of a selection on a page, in twips from the top left
/// corner of the page.
typedef WoSelectionRect = ({int x, int y, int width, int height});

/// The caret geometry of laid out pages: where a [WoTextPosition] is
/// shown, which position is at a point, and where the caret goes with
/// the arrow keys.
///
/// ```dart
/// final WoTextMap map = WoTextMap(job.pages);
/// WoTextPosition caret = map.start!;
/// caret = map.nextCharacter(caret);
/// final WoCaretRect? rect = map.caretRect(caret);
/// final WoTextPosition? hit = map.positionAt(0, 2000, 3000);
/// ```
///
/// Only the pages given are known: while a [WoLayoutJob] runs, the text
/// beyond its last page cannot be reached yet. Call [update] when pages
/// have been added; a new layout of the same document needs a new map
/// (positions stay valid, as they name paragraphs, not lines).
///
/// Paragraphs are in document order; table cells come row by row, left to
/// right. Copies of repeated header rows of a table are left out: the caret
/// is in the row itself only.
///
/// [WoTextMap.story] is the map of a header or footer, as one page shows it,
/// [WoTextMap.notes] that of the footnotes or endnotes of all pages.
///
/// [WoTextMap.textBox] is that of the text in a text box. Its places are those on
/// the page before the text is turned ([WoPlacedTextBox.toText]).
///
/// Page number fields count as one character for the caret: it goes over
/// them and is never inside.
class WoTextMap {
  /// Creates the map of the body text of [pages].
  WoTextMap(this.pages)
      : story = null,
        box = null,
        notes = null,
        storyPage = -1 {
    update();
  }

  /// Creates the map of the text of all footnotes or endnotes on [pages], in
  /// the order in which they stand there.
  WoTextMap.notes(this.pages, WoNoteKind this.notes)
      : story = null,
        box = null,
        storyPage = -1 {
    update();
  }

  /// Creates the map of [story], the header or footer of the page with the
  /// index [storyPage]. There is no text on other pages then.
  WoTextMap.story(this.pages, this.storyPage, WoPlacedContent this.story)
      : notes = null,
        box = null {
    _addLines(story!.lines, storyPage, 0);
  }

  /// Creates the map of the text in [box], on the page with the index
  /// [storyPage].
  WoTextMap.textBox(this.pages, this.storyPage, WoPlacedTextBox this.box)
      : notes = null,
        story = box.content {
    _addLines(story!.lines, storyPage, 0);
  }

  /// The text box whose text it knows ([story] is its text then), null for other
  /// text.
  final WoPlacedTextBox? box;

  /// The notes whose text it knows, null for other text.
  final WoNoteKind? notes;

  /// The header or footer, or the text of a text box, whose text it knows, null
  /// for other text.
  final WoPlacedContent? story;

  /// The index of the page with [story].
  final int storyPage;

  // The text of a page the map knows.
  WoPlacedContent _content(int page) => contentOn(page) ?? WoPlacedContent.empty;

  /// What page [page] (index) shows of the text the map knows, null for
  /// nothing.
  WoPlacedContent? contentOn(int page) => switch (notes) {
        _ when story != null => page == storyPage ? story : null,
        WoNoteKind.footnote => pages[page].footnotes,
        WoNoteKind.endnote => pages[page].endnotes,
        null => pages[page],
      };

  bool get _isBody => story == null && notes == null;

  // Whether [placed] is text for the caret: not the copy of a header row,
  // nor the line above the notes.
  // Nor a line with only deleted text that wraps: its place in the text is
  // that of the next line.
  bool _isText(WoPlacedLine placed) =>
      !placed.repeated &&
      _paragraphs.containsKey(placed.paragraph) &&
      !(placed.line.end == 'wrap' &&
          placed.line.boxes.isNotEmpty &&
          placed.line.boxes.every((WoLayoutBox b) => b.isDeleted));

  // Its columns of text.
  List<({int x, int width, int line})> _columns(int page) =>
      _isBody ? pages[page].columns : <({int x, int width, int line})>[(x: 0, width: pages[page].width, line: 0)];

  /// The pages, as given (the list may grow; see [update]).
  final List<WoPage> pages;

  final List<WoParagraph> _order = <WoParagraph>[];
  final Map<WoParagraph, _ParagraphLines> _paragraphs = <WoParagraph, _ParagraphLines>{};
  // pages indexed so far, and lines indexed of the last of them
  int _pagesDone = 0;
  int _linesDone = 0;
  // and how often it had been arranged anew
  int _rearranged = 0;

  /// Takes in the lines added to [pages] since the last call.
  /// (A header or footer does not grow.)
  void update() {
    if (story != null) return;
    if (notes != null) {
      // (the notes of a page are arranged anew with each one added)
      _order.clear();
      _paragraphs.clear();
      for (int i = 0; i < pages.length && !pages[i].isChanging; i++) {
        _addLines(<WoPlacedLine>[
          for (final WoPlacedLine l in _content(i).lines)
            if (l.paragraph.document.noteOf(l.paragraph) != null) l,
        ], i, 0);
      }
      return;
    }
    if (_pagesDone > 0 && _pagesDone <= pages.length && pages[_pagesDone - 1].rearranged != _rearranged) {
      _order.clear();
      _paragraphs.clear();
      _pagesDone = 0;
    }
    // the last page indexed may have grown
    int index = _pagesDone > 0 ? _pagesDone - 1 : 0;
    int linesFrom = _pagesDone > 0 ? _linesDone : 0;
    for (; index < pages.length; index++) {
      // what it has may be arranged anew
      if (pages[index].isChanging) break;
      final List<WoPlacedLine> lines = pages[index].lines;
      _addLines(lines, index, linesFrom);
      _linesDone = lines.length;
      _rearranged = pages[index].rearranged;
      linesFrom = 0;
    }
    _pagesDone = index;
  }

  void _addLines(List<WoPlacedLine> lines, int page, int from) {
    for (int i = from; i < lines.length; i++) {
      final WoPlacedLine placed = lines[i];
      if (placed.repeated) continue;
      _ParagraphLines? p = _paragraphs[placed.paragraph];
      if (p == null) {
        // nearly always at the end; before it where a cell of a table row
        // goes on on the next page and the next cell does not
        int at = _order.length;
        while (_isBody && at > 0 && _info(_order[at - 1]).order > placed.order) {
          at--;
          _info(_order[at]).index++;
        }
        p = _ParagraphLines(at, placed.order, placed.paragraph, placed.layout);
        _paragraphs[placed.paragraph] = p;
        _order.insert(at, placed.paragraph);
      }
      p.add(_Line(page, placed));
    }
  }

  /// The paragraphs known, in document order.
  List<WoParagraph> get paragraphs => _order;

  /// Whether [paragraph] has been laid out.
  bool contains(WoParagraph paragraph) => _paragraphs.containsKey(paragraph);

  /// The index of [paragraph] in [paragraphs], -1 if unknown.
  int indexOf(WoParagraph paragraph) => _paragraphs[paragraph]?.index ?? -1;

  /// The start of the first paragraph, null without text.
  WoTextPosition? get start => _order.isEmpty ? null : WoTextPosition(_order.first, 0);

  /// The end of the last paragraph laid out, null without text.
  WoTextPosition? get end => _order.isEmpty ? null : WoTextPosition(_order.last, _info(_order.last).length);

  /// Negative if [a] comes before [b], 0 if equal, positive if after.
  /// Unknown paragraphs come first.
  int compare(WoTextPosition a, WoTextPosition b) {
    final int pa = indexOf(a.paragraph);
    final int pb = indexOf(b.paragraph);
    if (pa != pb) return pa - pb;
    return a.offset - b.offset;
  }

  /// [position] moved into the text of its paragraph (offset from 0 to
  /// the length, not inside a surrogate pair), or the start if its
  /// paragraph is unknown.
  WoTextPosition clamp(WoTextPosition position) {
    final _ParagraphLines? p = _paragraphs[position.paragraph];
    if (p == null) return start ?? position;
    int offset = position.offset.clamp(0, p.length);
    if (offset > 0 && offset < p.length && _isLowSurrogate(p.text.codeUnitAt(offset))) offset--;
    offset = p.fieldStart(offset);
    return offset == position.offset ? position : WoTextPosition(position.paragraph, offset);
  }

  _ParagraphLines _info(WoParagraph paragraph) => _paragraphs[paragraph]!;

  // ------------------------------------------------------------ geometry

  /// Where the caret is drawn at [position], null if its paragraph has
  /// not been laid out.
  WoCaretRect? caretRect(WoTextPosition position) {
    final _ParagraphLines? p = _paragraphs[position.paragraph];
    if (p == null) return null;
    final int i = p.lineOf(position.offset, upstream: position.upstream);
    final _Line line = p.lines[i];
    final WoPlacedLine placed = line.placed;
    final WoLayoutLine l = placed.line;
    final int x = placed.x + _xOf(p, i, position.offset);
    int ascent = l.ascent;
    int descent = l.descent;
    if (ascent + descent == 0) {
      ascent = l.baseline;
      descent = l.height - l.baseline;
    }
    return (page: line.page, x: x, y: placed.y + l.baseline - ascent, height: ascent + descent);
  }

  /// The position nearest to the point ([x], [y]) on page [page] (index),
  /// in twips from its top left corner; null if the page has no text.
  ///
  /// The line is the one at [y] in the column of text or table cell at [x],
  /// else the nearest; on the line, the nearest boundary between
  /// characters. Right of a line that wraps the position is [upstream].
  WoTextPosition? positionAt(int page, int x, int y) {
    if (page < 0 || page >= pages.length) return null;
    if (story != null && page != storyPage) return null;
    final List<WoPlacedLine> lines = _content(page).lines;
    if (lines.isEmpty) return null;
    // in a table the innermost cell at the point, if it has lines there
    Iterable<WoPlacedLine> candidates = _isBody ? _columnAt(pages[page], x, y) : lines;
    for (final WoPlacedCell cell in _content(page).cells.reversed) {
      if (x < cell.x || x >= cell.x + cell.width || y < cell.y || y >= cell.y + cell.height) continue;
      final List<WoPlacedLine> inside = <WoPlacedLine>[
        for (final WoPlacedLine l in lines)
          if (_isText(l) && l.x >= cell.x && l.x < cell.x + cell.width && l.y >= cell.y && l.y < cell.y + cell.height) l,
      ];
      if (inside.isNotEmpty) candidates = inside;
      break;
    }
    // a line in the column (or cell) at x wins, then the nearest one
    WoPlacedLine? best;
    (int, int, int)? bestKey;
    for (final WoPlacedLine placed in candidates) {
      if (!_isText(placed)) continue;
      final int top = placed.y;
      final int bottom = placed.y + placed.line.height;
      final int dy = y < top ? top - y : (y >= bottom ? y - bottom + 1 : 0);
      final int dx = _distance(x, placed);
      final (int, int, int) key = (dx == 0 ? 0 : 1, dy, dx);
      if (bestKey == null || _less(key, bestKey)) {
        best = placed;
        bestKey = key;
      }
    }
    return best == null ? null : _positionOnLine(best, x - best.x);
  }

  // How far [x] is left or right of the text area of [placed] (0 inside).
  // The lines of the column of text at the point, or the nearest one: first
  // by height among the parts of the page that have columns side by side,
  // then to the left or right.
  static Iterable<WoPlacedLine> _columnAt(WoPage page, int x, int y) {
    final List<({int x, int width, int line})> columns = page.columns;
    if (columns.length < 2) return page.lines;
    Iterable<WoPlacedLine> best = page.lines;
    (int, int, int)? bestKey;
    int i = 0;
    while (i < columns.length) {
      int end = i + 1;
      while (end < columns.length && columns[end].x > columns[end - 1].x) {
        end++;
      }
      final Iterable<WoPlacedLine> region =
          page.lines.getRange(columns[i].line, end < columns.length ? columns[end].line : page.lines.length);
      if (region.isNotEmpty) {
        final int top = region.map((WoPlacedLine l) => l.y).reduce(min);
        final int bottom = region.map((WoPlacedLine l) => l.y + l.line.height).reduce(max);
        final int dy = y < top ? top - y : (y >= bottom ? y - bottom + 1 : 0);
        for (int k = i; k < end; k++) {
          final ({int x, int width, int line}) c = columns[k];
          final Iterable<WoPlacedLine> lines =
              page.lines.getRange(c.line, k + 1 < columns.length ? columns[k + 1].line : page.lines.length);
          if (lines.isEmpty) continue;
          final int dx = x < c.x ? c.x - x : (x > c.x + c.width ? x - c.x - c.width : 0);
          final (int, int, int) key = (dy, dx, 0);
          if (bestKey == null || _less(key, bestKey)) {
            best = lines;
            bestKey = key;
          }
        }
      }
      i = end;
    }
    return best;
  }

  static int _distance(int x, WoPlacedLine placed) {
    final int left = placed.x;
    final int right = placed.x + placed.layout.width;
    return x < left ? left - x : (x > right ? x - right : 0);
  }

  static bool _less((int, int, int) a, (int, int, int) b) =>
      a.$1 != b.$1 ? a.$1 < b.$1 : (a.$2 != b.$2 ? a.$2 < b.$2 : a.$3 < b.$3);

  WoTextPosition _positionOnLine(WoPlacedLine placed, int x) {
    final _ParagraphLines p = _info(placed.paragraph);
    final int i = p.indexOf(placed);
    final ({int start, int end}) range = p.rangeOf(i);
    int bestOffset = range.start;
    int bestDistance = -1;
    for (final (int, int) boundary in _boundaries(p, i)) {
      if (p.fieldStart(boundary.$1) != boundary.$1) continue;
      final int d = (boundary.$2 - x).abs();
      if (bestDistance < 0 || d < bestDistance) {
        bestDistance = d;
        bestOffset = boundary.$1;
      }
    }
    final bool upstream = bestOffset == range.end && i + 1 < p.lines.length && p.rangeOf(i + 1).start == bestOffset;
    return WoTextPosition(placed.paragraph, bestOffset, upstream: upstream);
  }

  /// The selection between [a] and [b] (in any order) on page [page]
  /// (index): one rectangle per line, as high as the line. A line whose
  /// paragraph end is selected gets a little more room for the paragraph
  /// mark, as in Word.
  List<WoSelectionRect> selectionRects(WoTextPosition a, WoTextPosition b, int page) {
    final List<WoSelectionRect> result = <WoSelectionRect>[];
    if (page < 0 || page >= pages.length || a == b || story != null && page != storyPage) return result;
    final bool ordered = compare(a, b) <= 0;
    final WoTextPosition from = ordered ? a : b;
    final WoTextPosition to = ordered ? b : a;
    final int first = indexOf(from.paragraph);
    final int last = indexOf(to.paragraph);
    if (first < 0 || last < 0) return result;
    for (final WoPlacedLine placed in _content(page).lines) {
      if (!_isText(placed)) continue;
      final _ParagraphLines p = _info(placed.paragraph);
      if (p.index < first || p.index > last) continue;
      final int i = p.indexOf(placed);
      final ({int start, int end}) range = p.rangeOf(i);
      final int s = p.index == first && from.offset > range.start ? from.offset : range.start;
      final int e = p.index == last && to.offset < range.end ? to.offset : range.end;
      if (s > e) continue;
      // the paragraph mark, a line break or page break at the end of the
      // line is selected too
      final bool continues = p.index < last || to.offset > range.end;
      final String end = placed.line.end;
      final bool mark = e == range.end && continues && end != 'wrap';
      final int x1 = _xOf(p, i, s);
      final int x2 = _xOf(p, i, e) + (mark ? _markWidth(placed.line) : 0);
      if (x2 <= x1) continue;
      final WoLayoutLine line = placed.line;
      result.add((
        x: placed.x + x1,
        y: placed.y + line.borderAbove,
        width: x2 - x1,
        height: line.height - line.borderAbove - line.borderBelow,
      ));
    }
    return result;
  }

  // The width shown for a selected paragraph mark: half the line's font
  // height, about a space.
  static int _markWidth(WoLayoutLine line) {
    final int h = line.ascent + line.descent;
    return h > 0 ? h ~/ 4 : 60;
  }

  // ------------------------------------------------------------ moving

  /// One character to the right (to the start of the next paragraph at
  /// the end of one); unchanged at the end.
  WoTextPosition nextCharacter(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    if (position.offset < p.length) {
      int offset = position.offset + 1;
      if (offset < p.length && _isLowSurrogate(p.text.codeUnitAt(offset))) offset++;
      return WoTextPosition(position.paragraph, p.fieldEnd(offset));
    }
    if (p.index + 1 < _order.length) return WoTextPosition(_order[p.index + 1], 0);
    return position.withUpstream(false);
  }

  /// One character to the left (to the end of the previous paragraph at
  /// the start of one); unchanged at the start.
  WoTextPosition previousCharacter(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    if (position.offset > 0) {
      int offset = position.offset - 1;
      if (offset > 0 && _isLowSurrogate(p.text.codeUnitAt(offset))) offset--;
      return WoTextPosition(position.paragraph, p.fieldStart(offset));
    }
    if (p.index > 0) {
      final WoParagraph previous = _order[p.index - 1];
      return WoTextPosition(previous, _info(previous).length);
    }
    return position.withUpstream(false);
  }

  /// To the start of the next word (Ctrl+Right on Windows and Linux): over
  /// the rest of the word or punctuation, then over spaces. At the end of
  /// a paragraph to the start of the next one.
  WoTextPosition nextWordStart(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final String text = p.text;
    int i = position.offset;
    if (i >= text.length) return nextCharacter(position);
    final _CharClass c = _classOf(text.codeUnitAt(i));
    if (c != _CharClass.space) {
      while (i < text.length && _classOf(text.codeUnitAt(i)) == c) {
        i++;
      }
    }
    while (i < text.length && _classOf(text.codeUnitAt(i)) == _CharClass.space) {
      i++;
    }
    return WoTextPosition(position.paragraph, p.fieldEnd(i));
  }

  /// To the end of the word (Option+Right on macOS): over spaces and
  /// punctuation, then over the word. At the end of a paragraph to the
  /// start of the next one.
  WoTextPosition nextWordEnd(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final String text = p.text;
    int i = position.offset;
    if (i >= text.length) return nextCharacter(position);
    while (i < text.length && _classOf(text.codeUnitAt(i)) != _CharClass.word) {
      i++;
    }
    while (i < text.length && _classOf(text.codeUnitAt(i)) == _CharClass.word) {
      i++;
    }
    return WoTextPosition(position.paragraph, p.fieldEnd(i));
  }

  /// To the start of the word (Ctrl+Left, Option+Left): over spaces, then
  /// over the word or punctuation before. At the start of a paragraph to
  /// the end of the previous one.
  WoTextPosition previousWordStart(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final String text = p.text;
    int i = position.offset;
    if (i <= 0) return previousCharacter(position);
    while (i > 0 && _classOf(text.codeUnitAt(i - 1)) == _CharClass.space) {
      i--;
    }
    if (i > 0) {
      final _CharClass c = _classOf(text.codeUnitAt(i - 1));
      while (i > 0 && _classOf(text.codeUnitAt(i - 1)) == c) {
        i--;
      }
    }
    return WoTextPosition(position.paragraph, p.fieldStart(i));
  }

  /// The word at [position] (for a double click): the letters and digits
  /// around it with the spaces after them, or the run of spaces or
  /// punctuation there. Returns start and end in the paragraph.
  ({WoTextPosition start, WoTextPosition end}) wordAt(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final String text = p.text;
    if (text.isEmpty) return (start: position, end: position);
    int at = position.offset;
    if (at >= text.length) at = text.length - 1;
    final _CharClass c = _classOf(text.codeUnitAt(at));
    int s = at;
    while (s > 0 && _classOf(text.codeUnitAt(s - 1)) == c) {
      s--;
    }
    int e = at;
    while (e < text.length && _classOf(text.codeUnitAt(e)) == c) {
      e++;
    }
    if (c == _CharClass.word) {
      while (e < text.length && _classOf(text.codeUnitAt(e)) == _CharClass.space) {
        e++;
      }
    }
    return (
      start: WoTextPosition(position.paragraph, p.fieldStart(s)),
      end: WoTextPosition(position.paragraph, p.fieldEnd(e)),
    );
  }

  /// The start of the line of [position] (Home).
  WoTextPosition lineStart(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final int i = p.lineOf(position.offset, upstream: position.upstream);
    return WoTextPosition(position.paragraph, p.rangeOf(i).start);
  }

  /// The end of the line of [position] (End): after the last character of
  /// the line, before a line break; [WoTextPosition.upstream] where the
  /// line wraps.
  WoTextPosition lineEnd(WoTextPosition position) {
    final _ParagraphLines p = _info(position.paragraph);
    final int i = p.lineOf(position.offset, upstream: position.upstream);
    final int end = p.rangeOf(i).end;
    final bool wraps = i + 1 < p.lines.length && p.rangeOf(i + 1).start == end;
    return WoTextPosition(position.paragraph, end, upstream: wraps);
  }

  /// The start of the paragraph of [position], or of the previous one if
  /// already there (Ctrl+Up).
  WoTextPosition paragraphStart(WoTextPosition position) {
    if (position.offset > 0) return WoTextPosition(position.paragraph, 0);
    final int index = indexOf(position.paragraph);
    return index > 0 ? WoTextPosition(_order[index - 1], 0) : position;
  }

  /// The start of the next paragraph, or the end of the last one (Ctrl+Down).
  WoTextPosition nextParagraphStart(WoTextPosition position) {
    final int index = indexOf(position.paragraph);
    if (index + 1 < _order.length) return WoTextPosition(_order[index + 1], 0);
    return WoTextPosition(position.paragraph, _info(position.paragraph).length);
  }

  /// The position on the line below [position] nearest to [goalX] (twips
  /// from the left edge of the page; the x of the caret when the vertical
  /// movement began). The line below is the nearest one under it on the
  /// same page in the table column at [goalX] (else any one), then on the
  /// next page. From the last line of a column of text it is the first one
  /// of the next column, at the same distance from its left edge. Null on
  /// the last line.
  WoTextPosition? lineBelow(WoTextPosition position, int goalX) => _verticalMove(position, goalX, true);

  /// Like [lineBelow], the line above.
  WoTextPosition? lineAbove(WoTextPosition position, int goalX) => _verticalMove(position, goalX, false);

  WoTextPosition? _verticalMove(WoTextPosition position, int goalX, bool down) {
    final _ParagraphLines p = _info(position.paragraph);
    final _Line current = p.lines[p.lineOf(position.offset, upstream: position.upstream)];
    final int top = current.placed.y;
    int page = current.page;
    int column = _columnOf(page, current.placed);
    bool sameColumn = true;
    // columns that can have [goalX]: it is moved into the one searched
    ({int x, int width, int line})? goalColumn;
    for (final ({int x, int width, int line}) c in _columns(page)) {
      if (goalX >= c.x && goalX <= c.x + c.width) goalColumn ??= c;
    }
    while (true) {
      final WoPlacedContent at = _content(page);
      final List<({int x, int width, int line})> columns = _columns(page);
      final ({int x, int width, int line}) c = columns[column];
      final int end = column + 1 < columns.length ? columns[column + 1].line : at.lines.length;
      final int goal = goalColumn == null || goalX >= c.x && goalX <= c.x + c.width ? goalX : goalX - goalColumn.x + c.x;
      // a line in the table column at the goal wins, then the nearest one
      WoPlacedLine? best;
      (int, int, int)? bestKey;
      for (int i = c.line; i < end; i++) {
        final WoPlacedLine placed = at.lines[i];
        if (!_isText(placed)) continue;
        if (sameColumn && (down ? placed.y <= top : placed.y >= top)) continue;
        final int dy = sameColumn ? (placed.y - top).abs() : (down ? placed.y : pages[page].height - placed.y);
        final int dx = _distance(goal, placed);
        final (int, int, int) key = (dx == 0 ? 0 : 1, dy, dx);
        if (bestKey == null || _less(key, bestKey)) {
          best = placed;
          bestKey = key;
        }
      }
      if (best != null) return _positionOnLine(best, goal - best.x);
      if (story != null) return null;
      sameColumn = false;
      column += down ? 1 : -1;
      while (column < 0 || column >= _columns(page).length) {
        page += down ? 1 : -1;
        if (page < 0 || page >= pages.length || pages[page].isChanging) return null;
        column = down ? 0 : _columns(page).length - 1;
      }
    }
  }

  // The column of the page [page] with the line [placed].
  int _columnOf(int page, WoPlacedLine placed) {
    if (!_isBody) return 0;
    final int line = pages[page].lines.indexOf(placed);
    final List<({int x, int width, int line})> columns = pages[page].columns;
    int i = columns.length - 1;
    while (i > 0 && columns[i].line > line) {
      i--;
    }
    return i;
  }

  // ------------------------------------------------------------ lines

  // x of [offset] on line [i] of [p], in twips from the left edge of the
  // text area of the paragraph.
  int _xOf(_ParagraphLines p, int i, int offset) {
    final WoLayoutLine line = p.lines[i].placed.line;
    int? x;
    for (final WoLayoutBox box in line.boxes) {
      if (box.length == 0) continue;
      if (offset < box.start) return x ?? box.x;
      if (offset <= box.start + box.length) return box.x + _prefixWidth(box, offset - box.start);
      x = box.x + box.width;
    }
    return x ?? _afterLabel(line) ?? _emptyLineX(p, i);
  }

  // On a line with only a list label (an empty list item): after the
  // label and what follows it.
  static int? _afterLabel(WoLayoutLine line) {
    if (line.boxes.isEmpty || line.boxes.any((WoLayoutBox b) => b.length > 0)) return null;
    final WoLayoutBox last = line.boxes.last;
    return last.x + last.width;
  }

  // Where the caret stands on a line without boxes.
  static int _emptyLineX(_ParagraphLines p, int i) {
    final int? emptyX = p.lines[i].placed.line.emptyX;
    if (emptyX != null) return emptyX;
    final WoParagraphFormat format = p.layout.format;
    final int left = format.indentLeft + (i == 0 ? format.indentFirstLine : 0);
    final int right = p.layout.width - format.indentRight;
    return switch (format.alignment) {
      'center' => (left + right) ~/ 2,
      'right' || 'end' => right,
      _ => left,
    };
  }

  // The boundaries between characters on line [i] of [p]: offset and x.
  List<(int, int)> _boundaries(_ParagraphLines p, int i) {
    final ({int start, int end}) range = p.rangeOf(i);
    final List<(int, int)> result = <(int, int)>[];
    final WoLayoutLine line = p.lines[i].placed.line;
    for (final WoLayoutBox box in line.boxes) {
      if (box.length == 0) continue;
      for (int k = 0; k <= box.length; k++) {
        final int offset = box.start + k;
        if (k > 0 && k < box.length && _isLowSurrogate(p.text.codeUnitAt(offset))) continue;
        if (k < box.length && box.text.length != box.length && k > 0) continue;
        result.add((offset, box.x + _prefixWidth(box, k)));
      }
    }
    if (result.isEmpty) result.add((range.start, _afterLabel(line) ?? _emptyLineX(p, i)));
    return result;
  }

  // The width of the first [count] code units of [box] as the layout
  // measures them (justified spaces share their stretched width).
  static int _prefixWidth(WoLayoutBox box, int count) {
    if (count <= 0) return 0;
    if (count >= box.length) return box.width;
    if (box.kind != WoBoxKind.text || box.text.length != box.length) {
      return box.width * count ~/ box.length;
    }
    final String text = box.text.substring(0, count);
    final WoRunFormat format = box.format;
    final WoFontMetrics m = box.metrics;
    int twips = m.unitsToTwips(m.widthOf(text, kerning: format.kerning), box.fontSize);
    if (format.scale != 100) twips = (twips * format.scale + 50) ~/ 100;
    twips += format.characterSpacing * woVisibleLength(text);
    return twips > box.width ? box.width : twips;
  }
}

// A line of a paragraph and the page it is on.
class _Line {
  _Line(this.page, this.placed);

  final int page;
  final WoPlacedLine placed;
}

// The lines of one paragraph, in order, with their ranges of offsets.
class _ParagraphLines {
  _ParagraphLines(this.index, this.order, this.paragraph, this.layout) : text = paragraph.text;

  // the place in the list of paragraphs, and in the document
  int index;
  final int order;
  final WoParagraph paragraph;
  final WoParagraphLayout layout;
  final String text;
  final List<_Line> lines = <_Line>[];
  List<({int start, int end})>? _ranges;

  int get length => text.length;

  // Where the page number fields are in the text.
  late final List<WoField> _fields = <WoField>[
    for (final WoField f in paragraph.fields)
      if (f.isPageNumber && !f.inInstruction && f.end - f.begin > 1) f,
  ];

  // [offset], or the start of the field it is inside of.
  int fieldStart(int offset) {
    for (final WoField f in _fields) {
      if (f.begin < offset && offset < f.end) return f.begin;
    }
    return offset;
  }

  // [offset], or the end of the field it is inside of.
  int fieldEnd(int offset) {
    for (final WoField f in _fields) {
      if (f.begin < offset && offset < f.end) return f.end;
    }
    return offset;
  }

  void add(_Line line) {
    lines.add(line);
    _ranges = null;
  }

  int indexOf(WoPlacedLine placed) {
    for (int i = 0; i < lines.length; i++) {
      if (identical(lines[i].placed, placed)) return i;
    }
    return 0;
  }

  // The offsets of line [i]: from its first character to after its last
  // (a line, column or page break at its end is not included). The last
  // line laid out so far reaches to the end of the text if it is the last
  // line of the paragraph.
  ({int start, int end}) rangeOf(int i) {
    List<({int start, int end})>? ranges = _ranges;
    if (ranges == null) {
      ranges = <({int start, int end})>[];
      int next = 0;
      for (int k = 0; k < lines.length; k++) {
        final WoLayoutLine line = lines[k].placed.line;
        final int start = next;
        int end = next;
        for (final WoLayoutBox box in line.boxes) {
          if (box.length > 0 && box.start + box.length > end) end = box.start + box.length;
        }
        if (line.end == 'paragraph' && text.length > end) end = text.length;
        ranges.add((start: start, end: end));
        next = line.end == 'break' || line.end == 'page' || line.end == 'column' ? end + 1 : end;
        if (next > text.length) next = text.length;
      }
      _ranges = ranges;
    }
    return ranges[i];
  }

  // The line [offset] is on: the last line starting at or before it, or
  // with [upstream] the line that ends there.
  int lineOf(int offset, {bool upstream = false}) {
    int result = 0;
    for (int i = 0; i < lines.length; i++) {
      final ({int start, int end}) r = rangeOf(i);
      if (r.start > offset) break;
      result = i;
      if (upstream && r.end == offset) break;
    }
    return result;
  }
}

enum _CharClass { word, space, other }

_CharClass _classOf(int unit) {
  if (unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0C || unit == 0x0E || unit == 0xA0 || unit == 0x3000) {
    return _CharClass.space;
  }
  if (unit >= 0x30 && unit <= 0x39 || unit >= 0x41 && unit <= 0x5A || unit >= 0x61 && unit <= 0x7A || unit == 0x5F) {
    return _CharClass.word;
  }
  if (unit < 0x80) return _CharClass.other;
  // letters of other scripts, also the halves of surrogate pairs; general
  // punctuation and symbols are not
  if (unit >= 0x2000 && unit <= 0x2BFF || unit >= 0x3000 && unit <= 0x303F || unit == 0xFFFC || unit == 0xAD) {
    return _CharClass.other;
  }
  if (unit == 0xAB || unit == 0xBB || unit == 0xBF || unit == 0xA1 || unit == 0xB7 || unit == 0xD7 || unit == 0xF7) {
    return _CharClass.other;
  }
  return _CharClass.word;
}

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;
