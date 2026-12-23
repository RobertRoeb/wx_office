// Footnotes at the bottom of the pages.
//
// All rules here are measured in PDFs of Word:
// - A line with references needs the start of every note it refers to on its
//   page (before Word 2013: of the first one). Notes take the space that is
//   left; the last one is split if it needs more. After a split note no more
//   text goes on the page, but for lines that have to stay with the one
//   that has the reference.
// - On the next pages the rest of the notes comes first, then the text; if
//   it fills the page, there is no text on it.
// - Pages with columns: since Word 2013 all notes of the page stand in one
//   block across it, in the columns of the first section of the page, as
//   high as needed; the columns of text above it have the same end. Before
//   that every column has its own notes at its bottom, like a page.
// - Widow control and keep lines count in notes, the space after a note has
//   to fit (before Word 2013 not). Keep with next does not count: what Word
//   2013 and later do with it is hardly intended (text and note end up on
//   pages of their own).

part of 'page_layout.dart';

// A note, and how far it has been placed.
class _Note {
  _Note(this.blocks, this.height);

  final List<_CellBlock> blocks;
  final int height;
  _CellAt at = _CellAt.start;
}

// The footnotes of the current page and what is left for the next ones.
class _PageNotes {
  _PageNotes(this.document, this._layoutOf);

  final WoDocument document;
  final WoParagraphLayout Function(WoParagraph paragraph, int width, Map<int, String> marks) _layoutOf;

  // The height of the separator and the notes on the page.
  int height = 0;

  // The footnotes counted on the page, for numbers that start again on
  // every page.
  int counted = 0;

  final List<_Note> pending = <_Note>[];

  // Where the notes stand: the columns of the page, or the current column.
  List<_Column> columns = const <_Column>[];

  // In several columns: the notes on the page, as they start on it.
  List<_Note> _onPage = <_Note>[];

  // The notes of the columns before on the page, if each has its own.
  WoPlacedContent _earlier = WoPlacedContent._();
  final WoPlacedContent _content = WoPlacedContent._();
  bool _beneathText = false;

  // Notes with the same text area measured already.
  final Map<(String, int, String), _Note> _measured = <(String, int, String), _Note>{};

  late final bool _allStart = document.formats.compatibilityMode >= 15;

  // The blocks of [note] in a text area of [width], with its number.
  _Note measure(WoNote note, int width, String mark) {
    final _TableLayouter layouter = _layouter(mark);
    final List<_CellBlock> blocks = <_CellBlock>[];
    final int height = layouter._measureBlocks(note.blocks, width, blocks, nested: false);
    return _Note(blocks, height);
  }

  _TableLayouter _layouter(String mark) => _TableLayouter(
      document, (WoParagraph paragraph, int width) => _layoutOf(paragraph, width, _ownMarks(paragraph, mark)),
      forNotes: true);

  late final _TableLayouter _cutter = _layouter('');

  _Note? _noteOf(WoNoteReference reference, int width, String mark) {
    final (String, int, String) key = (reference.id, width, mark);
    final _Note? known = _measured[key];
    if (known != null) return _Note(known.blocks, known.height);
    final WoNote? note = document.note(WoNoteKind.footnote, reference.id);
    if (note == null) return null;
    final _Note result = measure(note, width, mark);
    if (result.blocks.isEmpty) return null;
    _measured[key] = result;
    return _Note(result.blocks, result.height);
  }

  late final WoNote? _separatorNote = document.noteSeparator(WoNoteKind.footnote);
  final Map<int, _Note> _separators = <int, _Note>{};
  _Note? _separator(int width) {
    final WoNote? note = _separatorNote;
    return note == null ? null : _separators[width] ??= measure(note, width, '');
  }

  // The height of the separator, if the page does not have it yet.
  int _separatorHeight(int width) => height > 0 ? 0 : _separator(width)?.height ?? 0;

  int get _width => columns.first.width;

  // What the notes of [references] add to the page: as a whole, and at
  // least, with all those of [before]. If the page has a note that goes on
  // on the next one, there is no place for more.
  ({int full, int least}) needed(List<WoNoteReference> references, {List<WoNoteReference> before = const <WoNoteReference>[]}) {
    final int width = _width;
    List<_Note> notesOf(List<WoNoteReference> references) =>
        <_Note>[for (final WoNoteReference r in references) ?_noteOf(r, width, r.noteMark)];
    final List<_Note> notes = notesOf(references);
    final List<_Note> first = notesOf(before);
    if (notes.isEmpty && first.isEmpty) return (full: 0, least: 0);
    if (pending.isNotEmpty) return (full: _unlimited, least: _unlimited);
    final int separator = _separatorHeight(width);
    if (columns.length > 1) {
      final List<_Note> all = <_Note>[..._onPage, ...first, ...notes];
      final int top = _separator(width)?.height ?? 0;
      return (full: top + _balanced(all) - height, least: top + _balanced(all, start: true) - height);
    }
    int full = separator;
    int least = separator;
    for (final _Note note in first) {
      full += note.height;
      least += note.height;
    }
    for (int i = 0; i < notes.length; i++) {
      full += notes[i].height;
      if (!_allStart && i == notes.length - 1) full -= notes[i].blocks.last.after;
      if (_allStart) least += i + 1 < notes.length ? notes[i].height : _cutter._leastOf(notes[i].blocks.first);
      if (!_allStart && i == 0) least += _cutter._leastOf(notes[i].blocks.first);
    }
    return (full: full, least: least);
  }

  // Puts [notes] into the columns, each up to [limit]. Returns how high the
  // columns are, how many notes are complete, and where the next one goes
  // on (null: it does not begin).
  ({int height, int done, _CellAt? at}) _fill(List<_Note> notes, int limit, {WoPlacedContent? into, bool force = false}) {
    int column = 0;
    int y = 0;
    int height = 0;
    for (int i = 0; i < notes.length; i++) {
      _CellAt at = notes[i].at;
      bool begun = false;
      while (true) {
        final bool forced = force && column == 0 && y == 0;
        final _CellCut cut = _cutter._cutBlocks(notes[i].blocks, at, limit - y, fresh: forced, force: forced);
        if (!cut.part.isEmpty) {
          into?._addPart(cut.part, columns[column].x, y);
          begun = true;
        }
        y += cut.part.height;
        height = max(height, y);
        at = cut.at;
        if (cut.done) break;
        if (++column == columns.length) return (height: height, done: i, at: begun ? at : null);
        y = 0;
      }
    }
    return (height: height, done: notes.length, at: null);
  }

  // The least height of the columns for all of [notes], or with [start] for
  // all but the last one and the start of that.
  int _balanced(List<_Note> notes, {bool start = false}) {
    int low = 0;
    int high = notes.fold(0, (int sum, _Note n) => sum + n.height);
    while (high - low > 1) {
      final int middle = (low + high) ~/ 2;
      final ({int height, int done, _CellAt? at}) r = _fill(notes, middle);
      if (r.done == notes.length || start && r.done == notes.length - 1 && r.at != null) {
        high = middle;
      } else {
        low = middle;
      }
    }
    return high;
  }

  // The same as [_place] for several columns: arranges all notes anew.
  void _arrange(List<_Note> notes, int available, {bool fresh = false}) {
    _onPage = notes;
    _content.lines.clear();
    _content.cells.clear();
    height = 0;
    if (notes.isEmpty) return;
    final _Note? line = _separator(_width);
    final int top = line?.height ?? 0;
    final int space = max(0, available - top);
    final WoPlacedContent content = WoPlacedContent._();
    final ({int height, int done, _CellAt? at}) r = _fill(notes, min(space, _balanced(notes)), into: content, force: fresh);
    for (int i = r.done; i < notes.length; i++) {
      final _Note rest = _Note(notes[i].blocks, notes[i].height)..at = notes[i].at;
      if (i == r.done && r.at != null) rest.at = r.at!;
      pending.add(rest);
    }
    if (content.lines.isEmpty && content.cells.isEmpty) return;
    if (line != null) {
      _content._addPart(_cutter._cutBlocks(line.blocks, _CellAt.start, _unlimited).part, columns.first.x, 0);
    }
    _content._append(content._moved(top));
    height = top + r.height;
  }

  // Puts the notes of [references] on the page, as far as they fit into
  // [available].
  void add(List<(WoNoteReference, String)> references, int available) {
    final int width = _width;
    if (columns.length > 1) {
      if (pending.isNotEmpty) {
        pending.addAll(<_Note>[for (final (WoNoteReference r, String mark) in references) ?_noteOf(r, width, mark)]);
      } else {
        _arrange(<_Note>[
          ..._onPage,
          for (final (WoNoteReference r, String mark) in references) ?_noteOf(r, width, mark),
          // (the notes there keep their space)
        ], max(available, height));
      }
      return;
    }
    for (final (WoNoteReference reference, String mark) in references) {
      final _Note? note = _noteOf(reference, width, mark);
      if (note == null) continue;
      if (reference.settings.position == 'beneathText') _beneathText = true;
      if (pending.isEmpty && _place(note, columns.first.x, width, available)) continue;
      pending.add(note);
    }
  }

  // Starts a page with what is left of the notes of the pages before.
  void startPage(List<_Column> columns, int available) {
    counted = 0;
    _earlier = WoPlacedContent._();
    _start(columns, available);
  }

  // Starts the next column, if each has its own notes.
  void startColumn(WoPage page, _Column column, int textEnd, int available) {
    if (height > 0) {
      show(page, textEnd);
      _earlier = page._footnotes!;
    }
    _start(<_Column>[column], available);
  }

  void _start(List<_Column> columns, int available) {
    this.columns = columns;
    height = 0;
    _onPage = <_Note>[];
    _content.lines.clear();
    _content.cells.clear();
    if (columns.length > 1) {
      final List<_Note> notes = List<_Note>.of(pending);
      pending.clear();
      _arrange(notes, available, fresh: true);
      return;
    }
    while (pending.isNotEmpty && _place(pending.first, columns.first.x, _width, available, fresh: true)) {
      pending.removeAt(0);
    }
  }

  // Places what fits of [note]; returns whether that was all of it.
  bool _place(_Note note, int left, int width, int available, {bool fresh = false}) {
    final int separator = _separatorHeight(width);
    final bool atTop = fresh && height == 0;
    final _CellCut cut =
        _cutter._cutBlocks(note.blocks, note.at, available - height - separator, fresh: atTop, force: atTop);
    if (cut.part.isEmpty) return cut.done;
    if (height == 0) {
      final _Note? line = _separator(width);
      if (line != null) {
        _content._addPart(_cutter._cutBlocks(line.blocks, _CellAt.start, _unlimited).part, left, 0);
        height = line.height;
      }
    }
    _content._addPart(cut.part, left, height);
    height = min(available, height + cut.part.height);
    note.at = cut.at;
    return cut.done;
  }

  // Shows the notes on [page]; [textEnd] is the end of its text.
  void show(WoPage page, int textEnd) {
    if (height == 0) return;
    final int bottom = page.height - page.marginBottom - height;
    page._footnotes = WoPlacedContent._()
      .._append(_earlier)
      .._append(_content._moved(_beneathText && columns.length == 1 ? min(textEnd, bottom) : bottom));
  }

  // The same for a page that gets no more text.
  void close(WoPage page, int textEnd) {
    show(page, textEnd);
    height = 0;
  }

  // The state, to come back to it with [restore].
  void Function(WoPage page) save() {
    List<_Note> copy(List<_Note> notes) =>
        <_Note>[for (final _Note n in notes) _Note(n.blocks, n.height)..at = n.at];
    final int height = this.height;
    final int counted = this.counted;
    final List<_Note> pending = copy(this.pending);
    final List<_Note> onPage = copy(_onPage);
    final List<_Column> columns = this.columns;
    final WoPlacedContent content = WoPlacedContent._().._append(_content);
    final WoPlacedContent earlier = _earlier;
    final bool beneathText = _beneathText;
    return (WoPage page) {
      this.height = height;
      this.counted = counted;
      this.pending
        ..clear()
        ..addAll(copy(pending));
      _onPage = copy(onPage);
      this.columns = columns;
      _content.lines.clear();
      _content.cells.clear();
      _content._append(content);
      _earlier = earlier;
      _beneathText = beneathText;
      page._footnotes = earlier.lines.isEmpty ? null : earlier;
    };
  }

  // The position is that of the section.
  void startSection(WoSectionProperties section) =>
      _beneathText = section.noteSettings(WoNoteKind.footnote).position == 'beneathText';
}

// The marks for a paragraph of a note that shows [mark] as its number.
Map<int, String> _ownMarks(WoParagraph paragraph, String mark) {
  final Map<int, String> result = <int, String>{};
  int offset = 0;
  for (final WoRun run in paragraph.runs) {
    final String text = run.text;
    if (text.contains(woObjectCharacter)) {
      final List<WoObject> objects = run.objects;
      int k = 0;
      for (int i = 0; i < text.length; i++) {
        if (text[i] != woObjectCharacter) continue;
        final String? kind = k < objects.length ? objects[k++].kind : null;
        if (kind == 'footnoteRef' || kind == 'endnoteRef') result[offset + i] = mark;
      }
    }
    offset += text.length;
  }
  return result;
}
