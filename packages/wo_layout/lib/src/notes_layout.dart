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

  // What the notes of [references] add to the page: as a whole, and at
  // least. If the page has a note that goes on on the next one, there is no
  // place for more.
  ({int full, int least}) needed(List<WoNoteReference> references, int width) {
    final List<_Note> notes = <_Note>[for (final WoNoteReference r in references) ?_noteOf(r, width, r.noteMark)];
    if (notes.isEmpty) return (full: 0, least: 0);
    if (pending.isNotEmpty) return (full: _unlimited, least: _unlimited);
    final int separator = _separatorHeight(width);
    int full = separator;
    int least = separator;
    for (int i = 0; i < notes.length; i++) {
      full += notes[i].height;
      if (!_allStart && i == notes.length - 1) full -= notes[i].blocks.last.after;
      if (_allStart) least += i + 1 < notes.length ? notes[i].height : _cutter._leastOf(notes[i].blocks.first);
      if (!_allStart && i == 0) least += _cutter._leastOf(notes[i].blocks.first);
    }
    return (full: full, least: least);
  }

  // Puts the notes of [references] on the page, as far as they fit into
  // [available].
  void add(List<(WoNoteReference, String)> references, int left, int width, int available) {
    for (final (WoNoteReference reference, String mark) in references) {
      final _Note? note = _noteOf(reference, width, mark);
      if (note == null) continue;
      if (reference.settings.position == 'beneathText') _beneathText = true;
      if (pending.isEmpty && _place(note, left, width, available)) continue;
      pending.add(note);
    }
  }

  // Starts a page with what is left of the notes of the pages before.
  void startPage(int left, int width, int available) {
    height = 0;
    counted = 0;
    _content.lines.clear();
    _content.cells.clear();
    while (pending.isNotEmpty && _place(pending.first, left, width, available, fresh: true)) {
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
    page._footnotes = _content._moved(_beneathText ? min(textEnd, bottom) : bottom);
  }

  // The same for a page that gets no more text.
  void close(WoPage page, int textEnd) {
    show(page, textEnd);
    height = 0;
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
