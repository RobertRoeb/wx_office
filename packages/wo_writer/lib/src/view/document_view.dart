// The document area of the main window: the pages of the document.

import 'dart:async';
import 'dart:math';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../commands/editor_state.dart';
import '../commands/text_edits.dart';
import '../window/clipboard_data.dart';
import 'formatting_marks.dart';
import 'page_painter.dart';
import 'pictures.dart';
import 'selection_handle.dart';

// A picture on a page, in twips from its top left corner.
typedef _ShownPicture = ({
  WoParagraph paragraph,
  WoLayoutBox box,
  int x,
  int y,
  int width,
  int height,
  bool behindText,
});

/// The text a comment is about, for [WxDocumentView.showComments].
typedef WoCommentMark = ({WoTextPoint start, WoTextPoint end, bool isSelected});

/// Shows the pages of a document, one below the other, and draws every
/// word at the position the layout engine (`wo_layout`) computed in twips.
///
/// Twips become pixels only here: a pixel is 15 twips at 100 % (96 pixels
/// per inch, as Word), times the zoom. Only the pages in view are drawn.
///
/// ```dart
/// final view = WxDocumentView(frame, onPagesChanged: () => showPage(view.currentPage, view.pageCount));
/// view.setDocument(document);
/// view.setZoom(150);
/// ```
///
/// The document is laid out with a [WoLayoutJob] in slices of a few
/// milliseconds: the first pages appear at once, the rest follows from a
/// timer, so that long documents do not block the window. [pageCount]
/// grows until [isLayoutDone].
///
/// Text is drawn with the bundled font the layout measured with (e.g.
/// Carlito for Calibri, see [WxBundledResources]), loaded when a document
/// needs it; hyphenation patterns are loaded the same way and the document
/// is laid out again when they arrive.
///
/// Caret and selection (see [WoTextMap] of `wo_layout`): a click places
/// the caret, dragging or Shift+click selects, a double click selects a
/// word. Keys (the view has the focus after a click), with Shift they
/// extend the selection:
///
/// | Key | Moves the caret |
/// | --- | --- |
/// | Left, Right | a character |
/// | Ctrl+Left/Right, Option+Left/Right (macOS) | a word |
/// | Up, Down | a line, keeping the column |
/// | Ctrl+Up/Down, Option+Up/Down (macOS) | a paragraph |
/// | Home, End, Cmd+Left/Right (macOS) | to the start or end of the line |
/// | Ctrl+Home/End, Cmd+Home/End, Cmd+Up/Down (macOS) | to the start or end of the document |
/// | Page Up, Page Down | by the height of the view |
///
/// With a finger (wxDart Web) a tap places the caret, moving scrolls, and a
/// press of a second selects the word; when the finger is lifted it asks for
/// the context menu, as a click with the right button does. Selected text then
/// has a handle at each end ([touchHandles]), which a finger drags to select
/// more or less, also past the other one; near the edges the view scrolls. A long press in the selection shows the menu for it.
///
/// The caret blinks while the view has the focus; the selection is blue
/// then, grey without the focus.
///
/// Headers and footers: a double click in the space above or below the text
/// begins editing them, one in the text or Esc ends it. Meanwhile the body
/// text is drawn paler, and the caret, the selection and the commands are in
/// the header or footer of one page ([story]); a click into that of another
/// page goes there.
///
/// Footnotes and endnotes: a click into their text edits it, one into the body
/// text goes back there; the caret goes from note to note over all pages. A
/// double click on a reference goes to its note, one on the number of the note
/// to the reference; Esc goes there, too.
///
/// Text boxes: a click into the text of a shape edits it, one beside it or Esc
/// goes back to the text around it, in the body, a header or a footer. Text that
/// does not fit into the shape is shown while it is edited.
///
/// Tables: Tab and Shift+Tab go to the next and the previous cell (after the
/// last one a row is added), Ctrl+Tab types a tab. A selection from one cell
/// to another one selects the block of cells between them. Dragging the
/// border on the right of a cell changes the widths of the columns beside
/// it, at the right edge that of the table.
///
/// Decorations: underlines of all kinds (`words` leaves out spaces),
/// strikethrough, highlight and shading of text, shading and borders of
/// paragraphs, tab leaders, table cell backgrounds and borders.
///
/// Pictures, shapes and text boxes are shown; other drawings (charts,
/// SmartArt), and images of formats the ports do not know (EMF, WMF, TIFF),
/// appear as grey placeholders of their size. A click on a picture selects it.
///
class WxDocumentView extends WxScrolledWindow implements WxTextInputClient {
  /// Creates the view, empty until [setDocument]. [onPagesChanged] is
  /// called when [currentPage], [pageCount] or [isLayoutDone] may have
  /// changed; [onResized] when the size of the view has changed.
  /// [onCommand] executes the command with the given id, for the keys
  /// that edit (Backspace, Delete, Enter). [onSelectionChanged] is called
  /// when the caret or the selection may have changed. [onContextMenu]
  /// shows the context menu at a position in the view. [onDragData] gives the
  /// selected text for drag and drop.
  WxDocumentView(WxWindow parent, {this.onPagesChanged, this.onResized, this.onCommand, this.onSelectionChanged, this.onContextMenu, this.onDragData})
      // wxWANTS_CHARS: Tab is a character here, not the way to the next control
      : super(parent, -1, style: wxBORDER_NONE | wxWANTS_CHARS) {
    setBackgroundColour(WxColour(0xe8, 0xe8, 0xe8));
    setScrollRate(_scrollStep, _scrollStep);
    bindPaintEvent(_onPaint);
    bindSizeEvent(_onSize);
    bindScrollWinEvent(_onScroll);
    bindKeyDownEvent(_onKeyDown);
    bindCharEvent(_onChar);
    bindLeftDownEvent(_onLeftDown);
    bindLeftUpEvent(_onLeftUp);
    bindLeftDClickEvent(_onLeftDClick);
    bindRightDownEvent(_onRightDown);
    bindRightUpEvent(_onRightUp);
    bindMotionEvent(_onMotion);
    bindSetFocusEvent(_onSetFocus);
    bindKillFocusEvent(_onKillFocus);
    setDropTarget(_target);
    bindDropDragOverEvent(_onDropDragOver, -1);
    bindDropLeaveEvent((_) => _endDrop(), -1);
    bindDropDropEvent(_onDropDrop, -1);
    bindDropDataEvent(_onDropData, -1);
    setCursor(WxCursor(wxCURSOR_IBEAM));
    // typed text, input methods and on-screen keyboards
    setTextInputClient(this);
    // Fingers scroll natively and send only taps and long presses. (In
    // wxDart Flutter this would switch off the mouse events.)
    if (wxUsesHTML()) enableTouchEvents(wxTOUCH_PRESS_GESTURES);
  }

  /// Called when [currentPage], [pageCount] or [isLayoutDone] may have
  /// changed.
  final void Function()? onPagesChanged;

  /// Called when the size of the view has changed.
  final void Function()? onResized;

  /// Executes a command by its id, with parameters as in
  /// `WoCommandRegistry.executeById` (for the editing keys and typed text).
  final void Function(String id, [Map<String, Object?> params])? onCommand;

  /// Called when the caret or the selection may have changed (also after
  /// an edit and when the view gets the focus).
  final void Function()? onSelectionChanged;

  /// Shows the context menu at the position in the view.
  final void Function(WxPoint position)? onContextMenu;

  /// The selected text to be dragged, null if there is none.
  final WxDataObject? Function()? onDragData;

  // Twips per pixel at 100 %.
  static const double _twipsPerPixel = 15;
  // Space around and between the pages, in pixels.
  static const int _gap = 20;
  static const int _scrollStep = 20;
  // Milliseconds of layout per slice.
  static const int _sliceMilliseconds = 12;
  // Milliseconds of layout at once after an edit.
  static const int _editSliceMilliseconds = 300;

  /// The document shown, null before [setDocument].
  WoDocument? get document => _document;
  WoDocument? _document;
  WoLayoutJob? _job;
  Timer? _timer;
  // The top of every page laid out so far, in pixels in the virtual area.
  final List<int> _pageTops = <int>[];
  int _widestPage = 0;
  int _height = 0;
  double _zoom = 1;
  int _currentPage = 1;
  // Pages whose fonts have been asked for.
  int _fontsChecked = 0;

  WoPictureCache? _pictures;

  // Fonts by face, size, bold and italic, and their ascent in pixels.
  final Map<(String, double, double, bool, bool), (WxFont, double)> _fonts =
      <(String, double, double, bool, bool), (WxFont, double)>{};

  // Caret and selection: the selection goes from _anchor to _caret.
  WoTextMap? _map;
  WoTextPosition? _caret;
  WoTextPosition? _anchor;
  // the x of the caret (twips on the page) when moving up and down began
  int? _goalX;
  bool _focused = false;
  bool _caretOn = true;
  bool _dragging = false;
  // Drag and drop of the selected text: where the button went down in the
  // selection, until the mouse has moved far enough to drag; then the drag
  // from this view, and the place in this view where it was dropped.
  WxPoint? _textDragFrom;
  ({WxDropSource source, WxDataObject data})? _drag;
  WoTextPosition? _draggedTo;
  // What is dropped on the view, and the place it would be dropped.
  final WoTextReceiver _received = WoTextReceiver(formats: WoTextFormats.dropped);
  late final WxDropTarget _target = WxDropTarget(_received.data);
  WoTextPosition? _dropTarget;
  // scrolls while the mouse is held near the upper or lower edge
  Timer? _dropScroll;
  final Stopwatch _sinceDropScroll = Stopwatch()..start();
  int _dropScrollBy = 0;
  // pixels the mouse must move before the drag begins
  static const int _dragThreshold = 4;
  // the provisional text of an input method, shown at the caret, and the
  // cursor in it
  String _composition = '';
  int _compositionCursor = 0;
  Timer? _blink;
  static const Duration _blinkTime = Duration(milliseconds: 530);

  /// The pages laid out so far (all of them once [isLayoutDone]), empty
  /// before [setDocument].
  List<WoPage> get pages => _job?.pages ?? const <WoPage>[];

  /// The layout of the document, whose paragraphs another layout may use
  /// again, and the hyphenation it was made with.
  WoLayoutJob? get layoutJob => _job;

  /// See [layoutJob].
  WoHyphenation? get hyphenation => _hyphenation;
  WoHyphenation? _hyphenation;

  /// The number of pages laid out so far.
  int get pageCount => pages.length;

  /// Whether the whole document has been laid out.
  bool get isLayoutDone => _job?.isDone ?? true;

  // Who waits for the layout to be done, see [finishedPages].
  Completer<List<WoPage>?>? _finished;

  /// All pages of the document, once the layout is done: at once, or when
  /// the layout that runs now has ended (with the edits made until then).
  /// Null if another document is shown before that. The list and its
  /// pages do not change any more; later edits make new ones.
  Future<List<WoPage>?> finishedPages() {
    if (isLayoutDone) return Future<List<WoPage>?>.value(pages);
    return (_finished ??= Completer<List<WoPage>?>()).future;
  }

  void _completeFinished(List<WoPage>? pages) {
    final Completer<List<WoPage>?>? finished = _finished;
    _finished = null;
    finished?.complete(pages);
  }

  /// The page in the middle of the view, from 1.
  int get currentPage => _currentPage;

  /// The zoom in percent.
  int get zoom => (_zoom * 100).round();

  // The header or footer that is edited: its part, and the page (index) it is
  // edited on, or on which it is looked for first. While its page is not laid
  // out yet, [_map] is null.
  String? _storyPart;
  int _storyPage = 0;
  // the kind of notes whose text is edited, null in other text
  WoNoteKind? _noteKind;
  // whether the text of a text box is edited (one in the body text, or with
  // [_storyPart] in that header or footer), and on which page
  bool _inBox = false;
  int _boxPage = 0;
  // the selection in the body text meanwhile
  (WoTextPosition, WoTextPosition)? _bodySelection;
  // where the user has asked for a header or footer with the mouse
  ({int page, bool footer})? _headerAsked;

  /// The header or footer that is edited, and the index of the page on which
  /// it is; null while the body text is edited.
  ({int page, bool footer, String part})? get story {
    final WoTextMap? map = _map;
    final String? part = _storyPart;
    if (map == null || part == null || map.story == null || map.storyPage >= pages.length) return null;
    return (page: map.storyPage, footer: pages[map.storyPage].header?.part != part, part: part);
  }

  /// The index of the page whose header or footer the commands take: that
  /// with the double click, that of the caret if it is in view, or the
  /// current one. The `insert.header_footer` command takes it from here.
  int get headerPage {
    final int? asked = _headerAsked?.page ?? story?.page;
    if (asked != null) return asked;
    final WoTextPosition? caret = _caret;
    final int? page = caret == null ? null : _map?.caretRect(caret)?.page;
    if (page != null && page < _pageTops.length) {
      final int top = getViewStartPixels().y;
      if (_pageTops[page] < top + getClientSize().y && _pageTops[page] + _pixels(pages[page].height) > top) return page;
    }
    return (_currentPage - 1).clamp(0, pages.isEmpty ? 0 : pages.length - 1);
  }

  /// Edits the header or the footer of the page with the index [page], which
  /// must have one: the caret goes to its start, or to [at].
  void editHeaderFooter(int page, {required bool footer, WoTextPosition? at}) {
    if (page >= pages.length) return;
    final WoPlacedContent? content = footer ? pages[page].footer : pages[page].header;
    if (content == null) return;
    _keepBodySelection();
    _inBox = false;
    _noteKind = null;
    _storyPart = content.part;
    _storyPage = page;
    final WoTextMap map = WoTextMap.story(pages, page, content);
    _map = map;
    _caret = at != null && map.contains(at.paragraph) ? map.clamp(at) : map.start;
    _anchor = _caret;
    _goalX = null;
    _caretMoved();
  }

  /// Whether the caret is in the text of a text box.
  bool get isInTextBox => _inBox;

  /// Back from a text box to the text around it: the caret goes behind the
  /// shape. Nothing happens in other text.
  void leaveTextBox() {
    if (!_inBox) return;
    _inBox = false;
    _map = null;
    final WoTextPosition? behind = _behindBox();
    _caret = behind ?? _bodySelection?.$1;
    _anchor = behind ?? _bodySelection?.$2;
    if (_storyPart == null) _bodySelection = null;
    _goalX = null;
    final WoLayoutJob? job = _job;
    if (job != null) _updateMap(job);
    _caretMoved(scroll: false);
  }

  // The place behind the shape of the text box with the caret.
  WoTextPosition? _behindBox() {
    final WoDocument? document = _document;
    final WoTextPosition? caret = _caret;
    final WoTextBox? box = document == null || caret == null ? null : document.textBoxOf(caret.paragraph);
    final WoTextPoint? shape = box == null ? null : document!.shapeOf(box);
    return shape == null ? null : WoTextPosition(shape.paragraph, shape.offset + 1);
  }

  // What the text around the text boxes is on page [index]: the body text, or
  // the header or footer that is edited.
  Iterable<WoPlacedContent> _aroundBoxes(int index) => <WoPlacedContent>[
        if (index >= 0 && index < pages.length)
          if (_storyPart == null)
            pages[index]
          else
            for (final WoPlacedContent? c in <WoPlacedContent?>[pages[index].header, pages[index].footer])
              if (c?.part == _storyPart) c!,
      ];

  // The text box at [point], the uppermost one. The text that is in front of one
  // wins.
  ({int page, WoPlacedTextBox box})? _boxAt(WxPoint point) {
    final (int index, int x, int y)? at = _pagePoint(point);
    if (at == null) return null;
    WoPlacedTextBox? found;
    for (final WoPlacedContent content in _aroundBoxes(at.$1)) {
      for (final WoPlacedTextBox box in content.textBoxes()) {
        if (!box.contains(at.$2, at.$3)) continue;
        if (box.shape.behindText && !(identical(_map?.box, box)) && _isLineAt(content, at.$2, at.$3)) continue;
        found = box;
      }
    }
    return found == null ? null : (page: at.$1, box: found);
  }

  // A click at [point] edits the text of the text box there, or goes back to the
  // text around it. Whether there is one.
  bool _enterBoxAt(WxPoint point) {
    final ({int page, WoPlacedTextBox box})? at = _boxAt(point);
    if (at == null) {
      leaveTextBox();
      return false;
    }
    final WoTextMap? now = _map;
    if (_inBox && now != null && now.storyPage == at.page && identical(now.box?.text, at.box.text)) return true;
    final WoTextMap map = WoTextMap.textBox(pages, at.page, at.box);
    if (map.start == null) return false;
    _keepBodySelection();
    _noteKind = null;
    _inBox = true;
    _boxPage = at.page;
    _map = map;
    _caret = map.start;
    _anchor = _caret;
    _goalX = null;
    return true;
  }

  /// Back from a header or footer to the body text, where the selection was,
  /// from a note behind its reference, from a text box behind its shape, or to
  /// [at].
  void editBody({WoTextPosition? at}) {
    if (_inBox && _storyPart == null && at == null) {
      leaveTextBox();
      return;
    }
    if (_storyPart == null && _noteKind == null && !_inBox) return;
    _inBox = false;
    if (_noteKind != null && at == null) {
      final WoTextPosition? caret = _caret;
      final WoNote? note = caret == null ? null : _document?.noteOf(caret.paragraph);
      final WoNoteReference? reference = note == null ? null : _document?.referenceTo(note);
      if (reference != null) {
        final WoTextPosition behind = WoTextPosition(reference.paragraph, reference.offset + 1);
        _bodySelection = (behind, behind);
      }
    }
    _noteKind = null;
    _storyPart = null;
    _map = null;
    _caret = at ?? _bodySelection?.$1;
    _anchor = at ?? _bodySelection?.$2;
    _bodySelection = null;
    _goalX = null;
    final WoLayoutJob? job = _job;
    if (job != null) _updateMap(job);
    _caretMoved(scroll: at == null);
  }

  /// Edits the text of the note that [reference] refers to: the caret goes to
  /// its start.
  void editNote(WoNoteReference reference) {
    final WoParagraph? first = _document?.note(reference.kind, reference.id)?.paragraphs.firstOrNull;
    if (first == null || !_enter(reference.kind)) return;
    final int start = RegExp('^$woObjectCharacter ?').matchAsPrefix(first.text)?.end ?? 0;
    _caret = WoTextPosition(first, start);
    _anchor = _caret;
    _goalX = null;
    _scrollWhenLaidOut = !(_map?.contains(first) ?? false);
    _caretMoved();
  }

  // Edits the notes of [kind], or with null the body text; the caret goes to
  // the start. False if there is no text of that kind.
  bool _enter(WoNoteKind? kind) {
    final WoLayoutJob? job = _job;
    if (job == null) return false;
    if (kind == _noteKind && _storyPart == null) return true;
    final WoTextMap map = kind == null ? WoTextMap(job.pages) : WoTextMap.notes(job.pages, kind);
    if (map.start == null) return false;
    _keepBodySelection();
    if (kind == null) _bodySelection = null;
    _storyPart = null;
    _noteKind = kind;
    _map = map;
    _caret = map.start;
    _anchor = _caret;
    _goalX = null;
    return true;
  }

  // The kind of notes at [point], null in the body text.
  WoNoteKind? _notesAt(WxPoint point) {
    final (int index, int x, int y)? at = _pagePoint(point);
    if (at == null) return null;
    final WoPage page = pages[at.$1];
    int? topOf(WoPlacedContent? content) =>
        content == null || content.lines.isEmpty ? null : content.lines.map((WoPlacedLine l) => l.y).reduce(min);
    final int? footnotes = topOf(page.footnotes);
    if (footnotes != null && at.$3 >= footnotes) return WoNoteKind.footnote;
    final int? endnotes = topOf(page.endnotes);
    if (endnotes != null && at.$3 >= endnotes) return WoNoteKind.endnote;
    return null;
  }

  // A click at [point] edits the text there: notes or the body text (not while
  // a header or footer is edited).
  void _enterAt(WxPoint point) {
    if (_storyPart == null) _enter(_notesAt(point));
  }

  // Whether the character at [offset] of [paragraph] is drawn at [point].
  bool _isCharacterAt(WoParagraph paragraph, int offset, WxPoint point) {
    final (int index, int x, int y)? at = _textPoint(point);
    final WoCaretRect? a = _map?.caretRect(WoTextPosition(paragraph, offset));
    final WoCaretRect? b = _map?.caretRect(WoTextPosition(paragraph, offset + 1, upstream: true));
    if (at == null || a == null || b == null || a.page != at.$1 || a.page != b.page) return false;
    // (a mark is small: a little beside it counts, too)
    return at.$2 >= a.x - 30 && at.$2 <= b.x + 30 && at.$3 >= min(a.y, b.y) - 60 && at.$3 <= a.y + a.height + 60;
  }

  // A double click on the reference to a note goes to the note, one on its
  // number there to the reference. False if there is none at [point].
  bool _followNote(WoTextPosition hit, WxPoint point) {
    final WoDocument? document = _document;
    if (document == null || _storyPart != null) return false;
    if (_noteKind == null) {
      for (final WoNoteReference r in document.noteReferencesOf(hit.paragraph)) {
        if (!_isCharacterAt(hit.paragraph, r.offset, point)) continue;
        editNote(r);
        return true;
      }
      return false;
    }
    if (document.noteOf(hit.paragraph)?.paragraphs.firstOrNull != hit.paragraph) return false;
    if (!hit.paragraph.text.startsWith(woObjectCharacter) || !_isCharacterAt(hit.paragraph, 0, point)) return false;
    editBody();
    return true;
  }

  /// Goes from the text to the next note behind the caret (or the first one),
  /// and from a note back to its reference. False without notes.
  bool goToNotes() {
    if (_noteKind != null) {
      editBody();
      return true;
    }
    final List<WoNoteReference> all = _document?.noteReferences ?? const <WoNoteReference>[];
    if (all.isEmpty) return false;
    editBody();
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    // (one directly before the caret is meant, too)
    editNote(all.firstWhere(
        (WoNoteReference r) => map != null && caret != null && map.compare(WoTextPosition(r.paragraph, r.offset + 1), caret) >= 0,
        orElse: () => all.first));
    return true;
  }

  /// Whether the caret is in a footnote or endnote.
  bool get isInNote => _noteKind != null;

  /// The paragraphs of all notes of the kind that is edited, empty in other
  /// text.
  List<WoParagraph> get noteParagraphs => _noteKind == null ? const <WoParagraph>[] : _map?.paragraphs ?? const <WoParagraph>[];

  void _keepBodySelection() {
    if (_storyPart != null || _noteKind != null || _inBox) return;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    _bodySelection = caret == null || anchor == null ? null : (caret, anchor);
  }

  // What is edited on page [index]: the body text, the notes, or the header or
  // footer; null on pages without that.
  WoPlacedContent? _editedOn(int index) {
    if (_storyPart == null && _noteKind == null && !_inBox) return pages[index];
    return _map?.contentOn(index);
  }

  // Whether [point] is in the space of the header (false) or footer (true) of
  // a page, null in the text and beside the pages.
  ({int page, bool footer})? _headerAt(WxPoint point) {
    final (int index, int x, int y)? at = _pagePoint(point);
    if (at == null) return null;
    final WoPage page = pages[at.$1];
    if (at.$2 < 0 || at.$2 > page.width || at.$3 < 0 || at.$3 > page.height) return null;
    if (at.$3 < page.marginTop) return (page: at.$1, footer: false);
    if (at.$3 > page.height - page.marginBottom) return (page: at.$1, footer: true);
    return null;
  }

  // While a header or footer is edited, the mouse is for it and the other
  // ones: goes to that at [point]. False in the body text, and where there is
  // none.
  bool _goToHeaderAt(WxPoint point) {
    final ({int page, bool footer})? zone = _headerAt(point);
    if (zone == null) return false;
    final ({int page, bool footer, String part})? now = story;
    if (now != null && now.page == zone.page && now.footer == zone.footer) return true;
    final WoPlacedContent? content = zone.footer ? pages[zone.page].footer : pages[zone.page].header;
    if (content == null) return false;
    editHeaderFooter(zone.page, footer: zone.footer);
    return true;
  }

  /// The caret, null before the first page is laid out.
  WoTextPosition? get caret => _caret;

  /// The other end of the selection (equal to [caret] without one).
  WoTextPosition? get anchor => _anchor;

  /// Whether text is selected.
  bool get hasSelection => _caret != null && _anchor != null && _caret != _anchor;

  /// Where text is being dropped (the commands `edit.drop_text` and
  /// `edit.drop_data` take it from here), null when nothing is dragged.
  WoTextPosition? get dropTarget => _dropTarget;

  /// What was dropped from another window or program (the `edit.drop_data`
  /// command takes it from here).
  WoTextReceiver get dropped => _received;

  /// The column widths of the table around `at` that the user has dragged a
  /// border to (the `table.column_widths` command takes them from here).
  ({WoTextPoint at, List<int> widths})? get columnWidths => _columnWidths;

  /// Selects [selection] and scrolls the caret into view.
  void select(WoTextSelection selection) {
    if (_noteKind != null && _document?.noteOf(selection.caret.paragraph) == null) editBody();
    final bool inBox = _document?.textBoxOf(selection.caret.paragraph) != null;
    final bool isOther = (inBox || _inBox) && !(_map?.contains(selection.caret.paragraph) ?? false);
    if (isOther && !_inBox) _keepBodySelection();
    _anchor = WoTextPosition(selection.anchor.paragraph, selection.anchor.offset);
    _caret = WoTextPosition(selection.caret.paragraph, selection.caret.offset);
    if (isOther) {
      // into a text box, or out of it
      _inBox = inBox;
      if (!inBox && _storyPart == null) _bodySelection = null;
      _map = null;
      final WoLayoutJob? job = _job;
      if (job != null) _updateMap(job);
    }
    _goalX = null;
    // text not laid out yet is shown when it is
    _scrollWhenLaidOut = !(_map?.contains(selection.caret.paragraph) ?? false);
    _caretMoved();
  }

  bool _scrollWhenLaidOut = false;

  /// Selects the whole document (the text laid out so far while the
  /// layout runs), or the header, footer or note of the caret.
  void selectAll() {
    final WoTextMap? map = _map;
    if (map == null || map.start == null) return;
    final WoTextPosition? caret = _caret;
    final List<WoParagraph>? note =
        _noteKind == null || caret == null ? null : _document?.noteOf(caret.paragraph)?.paragraphs.toList();
    if (note != null && note.isNotEmpty) {
      // (without its number)
      final int start = RegExp('^$woObjectCharacter ?').matchAsPrefix(note.first.text)?.end ?? 0;
      _anchor = WoTextPosition(note.first, start);
      _caret = WoTextPosition(note.last, note.last.text.length);
    } else {
      _anchor = map.start;
      _caret = map.end;
    }
    _goalX = null;
    _caretMoved(scroll: false);
  }

  // The table cells selected as a block (the ends of the selection are in
  // different cells of a table), null otherwise; kept for the selection
  // they belong to.
  Set<WoTableCell>? get _selectedCells {
    final WoDocument? document = _document;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (document == null || caret == null || anchor == null || caret.paragraph == anchor.paragraph) return null;
    final (WoParagraph, WoParagraph) ends = (anchor.paragraph, caret.paragraph);
    if (ends != _cellsFor) {
      _cellsFor = ends;
      final WoCellRange? range = document.cellRange(ends.$1, ends.$2);
      _cells = range == null || range.isSingleCell ? null : range.allCells.toSet();
    }
    return _cells;
  }

  (WoParagraph, WoParagraph)? _cellsFor;
  Set<WoTableCell>? _cells;

  // Whether Tab changes the level of a list, as in Word: at the start of an
  // item, or with several paragraphs selected.
  bool _tabChangesLevel() {
    final WoDocument? document = _document;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (document == null || caret == null || anchor == null) return false;
    if (document.formats.listOf(anchor.paragraph) == null) return false;
    return anchor.paragraph != caret.paragraph || (anchor.offset == 0 && caret.offset == 0);
  }

  /// The selection and the text it is in, for the editing commands; null
  /// while the caret is in text that is not laid out yet.
  WoViewSelection? get selection {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null) return null;
    if (!map.contains(caret.paragraph) || !map.contains(anchor.paragraph)) return null;
    return (map: map, anchor: anchor, caret: caret);
  }

  /// The caret and the other end of the selection, also in text that is not
  /// laid out yet; null without a document.
  WoTextSelection? get place {
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null) return null;
    return (
      anchor: (paragraph: anchor.paragraph, offset: anchor.offset),
      caret: (paragraph: caret.paragraph, offset: caret.offset),
    );
  }

  /// The document has been changed (an edit, undo or redo): lays it out
  /// again and puts the selection at [selection]. The pages are laid out
  /// at once for a moment (the whole of a short document), so that the
  /// view does not jump; the rest follows as after [setDocument].
  ///
  /// If the selection is in a header or footer, that is edited from now on, on
  /// the page with the index [page] or the nearest one that shows it.
  ///
  /// Only the changed paragraphs are laid out again: the layouts of the
  /// others are taken over (see `WoLayoutJob`); the pages are made anew.
  ///
  /// Without [scroll] the view stays where it is (a program has made the change).
  void showChange(WoTextSelection selection, {int? page, bool scroll = true}) {
    final WoDocument? document = _document;
    final String? part = document?.partOf(selection.caret.paragraph);
    final WoNoteKind? kind = document?.noteOf(selection.caret.paragraph)?.kind;
    final int? shown = _map == null || _caret == null ? null : _map!.caretRect(_caret!)?.page;
    final bool inBox = document?.textBoxOf(selection.caret.paragraph) != null;
    if (inBox && !_inBox) _boxPage = page ?? shown ?? _boxPage;
    if (kind != null) {
      _keepBodySelection();
      _storyPart = null;
      _noteKind = kind;
    } else if (document != null && part != document.mainPart) {
      _keepBodySelection();
      _storyPage = page ?? (_storyPart == null ? headerPage : _storyPage);
      _storyPart = part;
      _noteKind = null;
    } else {
      _storyPart = null;
      _noteKind = null;
      _bodySelection = null;
    }
    _inBox = inBox;
    _caret = WoTextPosition(selection.caret.paragraph, selection.caret.offset);
    _anchor = WoTextPosition(selection.anchor.paragraph, selection.anchor.offset);
    _goalX = null;
    _layoutDocument(firstSlice: _editSliceMilliseconds, reuse: true);
    _caretMoved(scroll: scroll);
  }

  /// Lays out [document] and shows it from its first page, with the caret
  /// at its start.
  void setDocument(WoDocument document) {
    _completeFinished(null);
    _document = document;
    late final WoPictureCache pictures;
    pictures = WoPictureCache(document, () {
      if (identical(_pictures, pictures)) refresh();
    });
    _pictures = pictures;
    _storyPart = null;
    _noteKind = null;
    _inBox = false;
    _bodySelection = null;
    _caret = null;
    _anchor = null;
    _goalX = null;
    _layoutDocument();
    scroll(0, 0);
    _updateCurrentPage();
    refresh();
  }

  /// Sets the zoom to [percent]; the text at the top of the view stays
  /// there.
  void setZoom(int percent) {
    final double zoom = percent / 100;
    if (zoom == _zoom) return;
    // the page at the top of the view and the position on it in twips
    final int top = getViewStartPixels().y;
    final int index = _pageAt(top);
    final double offset = index < 0 ? 0 : (top - _pageTops[index]) / _zoom;
    // Not painted before it is at its new place: Native paints while scrolling,
    // so the page would be seen enlarged at the old place first, and jump.
    freeze();
    _zoom = zoom;
    _fonts.clear();
    _updatePositions(0);
    _updateVirtualSize();
    final WxSize client = getClientSize();
    final int x = ((getVirtualSize().x - client.x) / 2).round();
    final int y = index < 0 ? 0 : (_pageTops[index] + offset * _zoom).round();
    scroll(x > 0 ? (x / _scrollStep).round() : 0, (y / _scrollStep).round());
    _updateCurrentPage();
    thaw();
    refresh();
  }

  /// The zoom in percent at which the widest page fills the width of the
  /// view ([WoZoomFit.width]) or the current page fits into the view as a
  /// whole ([WoZoomFit.page]); the current zoom for [WoZoomFit.none] or
  /// without pages.
  int fitZoom(WoZoomFit fit) {
    if (fit == WoZoomFit.none || pages.isEmpty) return zoom;
    final WxSize client = getClientSize();
    int widest = 0;
    for (final WoPage page in pages) {
      if (page.width > widest) widest = page.width;
    }
    // 2 pixels for the shadow
    final double width = (client.x - 2 * _gap - 2) * _twipsPerPixel * 100 / widest;
    if (fit == WoZoomFit.width) return width.floor();
    final WoPage page = pages[(_currentPage - 1).clamp(0, pages.length - 1)];
    final double height = (client.y - 2 * _gap - 2) * _twipsPerPixel * 100 / page.height;
    return (width < height ? width : height).floor();
  }

  /// Puts the caret at the start of the text of page [number] (from 1; the
  /// last one laid out if there are not so many) and scrolls the page to the
  /// top of the view.
  void goToPage(int number) {
    if (pages.isEmpty) return;
    editBody();
    final int index = (number - 1).clamp(0, pages.length - 1);
    final WoTextPosition? start = _map?.positionAt(index, 0, 0);
    if (start != null) {
      _caret = start;
      _anchor = start;
      _goalX = null;
      _caretMoved(scroll: false);
    }
    showPage(index + 1);
  }

  /// Shows the tracked changes of the document, or the text as if all of them
  /// had been accepted.
  void showRevisions({bool show = true}) {
    if (show == _showRevisions) return;
    _showRevisions = show;
    if (_document == null) return;
    _layoutDocument(firstSlice: _editSliceMilliseconds);
    _caretMoved();
    refresh();
  }

  bool _showRevisions = true;

  /// Marks places in the text: those of each paragraph in [matches] (what a
  /// search has found), none with null. Paragraphs that are changed lose
  /// their marks.
  void showMatches(Map<WoParagraph, List<({int start, int end})>>? matches) {
    if (identical(matches, _matches)) return;
    _matches = matches;
    refresh();
  }

  Map<WoParagraph, List<({int start, int end})>>? _matches;

  /// Scrolls so that page [number] (from 1) starts at the top of the view.
  void showPage(int number) {
    if (pages.isEmpty) return;
    final int index = (number - 1).clamp(0, pages.length - 1);
    _scrollToY(_pageTops[index] - _gap);
  }

  // Lays out the document (again, e.g. when hyphenation patterns have
  // arrived): the first slice now, the rest from a timer.
  void _layoutDocument({int firstSlice = _sliceMilliseconds, bool reuse = false}) {
    _timer?.cancel();
    _timer = null;
    final WoDocument? document = _document;
    if (document == null) return;
    final WoHyphenation? hyphenation = WoHyphenation.of(document,
        (String language) => WxBundledResources.hyphenatorFor(language, () => _onPatternsLoaded(document)));
    _hyphenation = hyphenation;
    final WoLayoutJob job = WoLayoutJob(document, hyphenation: hyphenation, reuse: reuse ? _job : null, showRevisions: _showRevisions);
    _job = job;
    _map = null;
    _pageTops.clear();
    _widestPage = 0;
    _height = 0;
    _fontsChecked = 0;
    _layoutSlice(job, milliseconds: firstSlice);
  }

  // Lays out for a few milliseconds, shows the new pages and goes on
  // from a timer until the job is done.
  void _layoutSlice(WoLayoutJob job, {int milliseconds = _sliceMilliseconds}) {
    if (job != _job) return;
    final Stopwatch watch = Stopwatch()..start();
    final int before = _pageTops.length;
    final bool hadCaret = _caret != null;
    while (!job.step(1) && watch.elapsedMilliseconds < milliseconds) {}
    _updateMap(job);
    // The last page may still grow: it is positioned again next time.
    final int complete = job.isDone ? job.pages.length : job.pages.length - 1;
    _updatePositions(before > 0 ? before - 1 : 0);
    _updateVirtualSize();
    if (_scrollWhenLaidOut && _caret != null && (_map?.contains(_caret!.paragraph) ?? false)) {
      _scrollWhenLaidOut = false;
      _scrollToCaret();
      refresh();
      onSelectionChanged?.call();
    } else if (!hadCaret && _caret != null) {
      // The start of a new document, where the caret is put, may be laid out
      // only in a later slice: tell the formatting there.
      onSelectionChanged?.call();
    }
    _loadFonts(job.pages, complete);
    _updateCurrentPage(notify: false);
    onPagesChanged?.call();
    // only the pages in view need painting
    final int start = getViewStartPixels().y;
    final int end = start + getClientSize().y;
    final int first = before > 0 ? before - 1 : 0;
    if (first < _pageTops.length && _pageTops[first] <= end) refresh();
    if (!job.isDone) {
      // (not Duration.zero: in wxDart Flutter on macOS mouse clicks would
      // only arrive when the layout is done)
      _timer = Timer(const Duration(milliseconds: 1), () => _layoutSlice(job));
    } else {
      refresh(); // the number of pages in headers and footers
      _completeFinished(job.pages);
    }
  }

  // The tops of the pages from [from] on, the widest page and the height
  // of the virtual area, at the current zoom.
  void _updatePositions(int from) {
    final List<WoPage> pages = this.pages;
    if (from > _pageTops.length) from = _pageTops.length;
    _pageTops.length = from;
    int y = from == 0 ? _gap : _pageTops[from - 1] + _pixels(pages[from - 1].height).ceil() + _gap;
    if (from == 0) _widestPage = 0;
    for (int i = from; i < pages.length; i++) {
      final WoPage page = pages[i];
      _pageTops.add(y);
      y += _pixels(page.height).ceil() + _gap;
      final int width = _pixels(page.width).ceil();
      if (width > _widestPage) _widestPage = width;
    }
    _height = y;
  }

  void _onPatternsLoaded(WoDocument document) {
    if (document != _document) return;
    _layoutDocument();
    refresh();
  }

  // Loads the bundled fonts of the pages before [complete] not checked
  // yet; once they have arrived, the fonts and ascents measured with the
  // fallback are dropped.
  void _loadFonts(List<WoPage> pages, int complete) {
    final Set<String> files = <String>{};
    final int from = _fontsChecked;
    // the last page may still grow: checked again next time
    _fontsChecked = complete > from ? complete : from;
    for (int i = from; i < pages.length; i++) {
      final WoPage page = pages[i];
      for (final WoPlacedLine placed
          in page.contents.expand((WoPlacedContent c) => c.withShapeTexts).expand((WoPlacedContent c) => c.lines)) {
        for (final WoLayoutBox box in <WoLayoutBox>[...placed.line.boxes, ?placed.line.trackedMark]) {
          if (box.kind != WoBoxKind.text && box.kind != WoBoxKind.hyphen) continue;
          final String? file = WxBundledResources.fontFile(box.metrics.family,
              bold: box.format.bold || box.metrics.bold, italic: box.format.italic || box.metrics.italic);
          if (file != null && !WxBundledResources.isFontLoaded(file)) files.add(file);
        }
      }
    }
    if (files.isEmpty) return;
    final Future<void> loading = Future.wait(files.map(WxBundledResources.loadFont)).then((List<bool> loaded) {
      if (!loaded.contains(true)) return;
      _fonts.clear();
      refresh();
    });
    _fontsLoading = Future.wait(<Future<void>>[_fontsLoading, loading]);
  }

  // Complete once the fonts asked for have arrived.
  Future<void> _fontsLoading = Future<void>.value();

  /// A picture of the page with the [index] as it is printed, without caret,
  /// selection and margin marks: at [zoom] 1 with 96 pixels per inch. Waits
  /// until the layout is done and fonts and images are loaded; null if there
  /// is no such page (any more).
  Future<WxBitmap?> pagePicture(int index, {double zoom = 1}) async {
    if (await finishedPages() == null || index < 0 || index >= pages.length) return null;
    await _fontsLoading;
    // the images are decoded when they are first drawn
    if (index < pages.length) _drawPicture(pages[index], zoom);
    await _pictures?.loaded();
    return index < pages.length ? _drawPicture(pages[index], zoom) : null;
  }

  WxBitmap _drawPicture(WoPage page, double zoom) {
    // (the lengths and fonts of the view are for its own zoom)
    final double before = _zoom;
    _zoom = zoom;
    try {
      final int width = _pixels(page.width).round();
      final int height = _pixels(page.height).round();
      final WxMemoryDC dc = WxMemoryDC(width, height);
      final WxGraphicsContext gc = WxGraphicsContext.fromMemoryDC(dc);
      gc.setPen(wxTRANSPARENT_PEN);
      gc.setBrush(wxWHITE_BRUSH);
      gc.drawRectangle(0, 0, width.toDouble(), height.toDouble());
      _ScreenPainter(this, dc, gc, plain: true).drawPage(page, 0, 0);
      gc.flush();
      return dc.getBitmap();
    } finally {
      _zoom = before;
    }
  }

  double _pixels(int twips) => twips * _zoom / _twipsPerPixel;

  // The index of the page at [y] in the virtual area (or the last one
  // above it), -1 without pages.
  int _pageAt(int y) {
    int index = -1;
    for (int i = 0; i < _pageTops.length && _pageTops[i] <= y; i++) {
      index = i;
    }
    return index < 0 && _pageTops.isNotEmpty ? 0 : index;
  }

  // The page in the middle of the view; with [notify] tells
  // [onPagesChanged] if it has changed.
  void _updateCurrentPage({bool notify = true}) {
    final int middle = getViewStartPixels().y + getClientSize().y ~/ 2;
    final int page = _pageAt(middle) + 1;
    final int current = page < 1 ? 1 : page;
    if (current == _currentPage) return;
    _currentPage = current;
    if (notify) onPagesChanged?.call();
  }

  void _onScroll(WxScrollWinEvent event) {
    event.skip();
    _updateCurrentPage();
  }

  // Scrolls vertically to [y] pixels in the virtual area (within it).
  void _scrollToY(int y) {
    final int max = getVirtualSize().y - getClientSize().y;
    final int target = y > max ? max : y;
    scroll(getViewStartPixels().x ~/ _scrollStep, (target < 0 ? 0 : target) ~/ _scrollStep);
    _updateCurrentPage();
    refresh();
  }

  // ---- caret and selection

  // The map of the pages laid out so far; the caret goes to the start of
  // the document when its first text is there, and stays where it was
  // when the document is laid out again.
  void _updateMap(WoLayoutJob job) {
    if (_inBox) {
      if (_updateBoxMap(job)) return;
      // it is not shown any more
      final WoTextPosition? behind = _behindBox();
      _inBox = false;
      _map = null;
      _caret = behind ?? (_storyPart == null ? _bodySelection?.$1 : null);
      _anchor = behind ?? (_storyPart == null ? _bodySelection?.$2 : null);
      if (_storyPart == null) _bodySelection = null;
    }
    if (_storyPart != null || _noteKind != null) {
      if (_noteKind != null ? _updateNotesMap(job) : _updateStoryMap(job)) return;
      // no page shows it any more
      _storyPart = null;
      _noteKind = null;
      _map = null;
      _caret = _bodySelection?.$1;
      _anchor = _bodySelection?.$2;
      _bodySelection = null;
    }
    WoTextMap? map = _map;
    if (map == null) {
      map = WoTextMap(job.pages);
      _map = map;
    } else {
      map.update();
    }
    final WoTextPosition? start = map.start;
    if (start == null) return;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null) {
      _caret = start;
      _anchor = start;
      return;
    }
    // positions in text not laid out again yet wait for it
    if (map.contains(caret.paragraph)) _caret = map.clamp(caret);
    if (map.contains(anchor.paragraph)) _anchor = map.clamp(anchor);
    if (job.isDone && !(map.contains(caret.paragraph) && map.contains(anchor.paragraph))) {
      _caret = start;
      _anchor = start;
    }
  }

  // The map of the text box with the caret, on its page or the nearest one that
  // shows it. False if there is none in the text.
  bool _updateBoxMap(WoLayoutJob job) {
    final WoDocument? document = _document;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    final WoTextBox? box = document == null || caret == null ? null : document.textBoxOf(caret.paragraph);
    final WoTextPoint? shape = box == null ? null : document!.shapeOf(box);
    if (box == null || shape == null || caret == null || anchor == null) return false;
    WoTextMap? map = _map;
    if (map?.box == null ||
        !identical(map!.pages, job.pages) ||
        map.storyPage >= job.pages.length ||
        job.pages[map.storyPage].isChanging ||
        !map.contains(caret.paragraph)) {
      map = _map = null;
      // the nearest pages first
      for (int by = 0; map == null && by < job.pages.length + _boxPage + 1; by++) {
        for (final int page in <int>{_boxPage - by, _boxPage + by}) {
          if (map != null || page < 0 || page >= job.pages.length || job.pages[page].isChanging) continue;
          for (final WoPlacedContent content in _aroundBoxes(page)) {
            for (final WoPlacedTextBox placed in content.textBoxes(of: shape.paragraph)) {
              if (!placed.text.text.isTextOf(box)) continue;
              map = _map = WoTextMap.textBox(job.pages, page, placed);
              _boxPage = page;
            }
          }
        }
      }
      // (it may come)
      if (map == null) return !job.isDone;
    }
    if (!map.contains(caret.paragraph)) return false;
    _caret = map.clamp(caret);
    _anchor = map.contains(anchor.paragraph) ? map.clamp(anchor) : _caret;
    return true;
  }

  // The map of the notes that are edited. False if the one with the caret is
  // not in the document any more.
  bool _updateNotesMap(WoLayoutJob job) {
    WoTextMap? map = _map;
    if (map == null || map.notes != _noteKind || !identical(map.pages, job.pages)) {
      map = _map = WoTextMap.notes(job.pages, _noteKind!);
    } else {
      map.update();
    }
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null) return false;
    // (it may come)
    if (!map.contains(caret.paragraph) || !map.contains(anchor.paragraph)) return !job.isDone;
    _caret = map.clamp(caret);
    _anchor = map.clamp(anchor);
    return true;
  }

  // The map of the header or footer that is edited, on its page or the
  // nearest one that shows it. False if there is none in the document.
  bool _updateStoryMap(WoLayoutJob job) {
    WoPlacedContent? on(int page) {
      if (page < 0 || page >= job.pages.length) return null;
      for (final WoPlacedContent? c in <WoPlacedContent?>[job.pages[page].header, job.pages[page].footer]) {
        if (c?.part == _storyPart) return c;
      }
      return null;
    }

    int page = _storyPage;
    WoPlacedContent? content = on(page);
    if (content == null) {
      if (!job.isDone) {
        // it may come
        _map = null;
        return true;
      }
      for (int by = 1; content == null && by < job.pages.length + _storyPage; by++) {
        for (final int p in <int>[_storyPage - by, _storyPage + by]) {
          content ??= on(p);
          if (content != null) {
            page = p;
            break;
          }
        }
      }
      if (content == null) return false;
      _storyPage = page;
    }
    WoTextMap? map = _map;
    if (map == null || map.storyPage != page || !identical(map.story, content) || !identical(map.pages, job.pages)) {
      map = WoTextMap.story(job.pages, page, content);
      _map = map;
    }
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null || !map.contains(caret.paragraph) || !map.contains(anchor.paragraph)) {
      _caret = map.start;
      _anchor = map.start;
    } else {
      _caret = map.clamp(caret);
      _anchor = map.clamp(anchor);
    }
    return true;
  }

  // The caret has moved (or the selection changed): it is shown at once
  // and blinks again from there; with [scroll] it is scrolled into view.
  void _caretMoved({bool scroll = true}) {
    _caretOn = true;
    _restartBlink();
    if (scroll) _scrollToCaret();
    refresh();
    // the windows of an input method follow the caret
    updateTextInputState();
    onSelectionChanged?.call();
  }

  void _restartBlink() {
    _blink?.cancel();
    _blink = null;
    if (!_focused) return;
    _blink = Timer.periodic(_blinkTime, (Timer timer) {
      _caretOn = !_caretOn;
      refresh();
    });
  }

  @override
  void dispose() {
    _handlePlacing?.cancel();
    _handleScroll?.cancel();
    _timer?.cancel();
    _blink?.cancel();
    _dropScroll?.cancel();
    super.dispose();
  }

  void _onSetFocus(WxFocusEvent event) {
    _focused = true;
    _caretMoved(scroll: false);
    event.skip();
  }

  void _onKillFocus(WxFocusEvent event) {
    _focused = false;
    _dragging = false;
    _cancelTextDrag();
    _endPictureDrag();
    _endColumnDrag();
    _blink?.cancel();
    _blink = null;
    refresh();
    event.skip();
  }

  // The caret in pixels in the virtual area: x, top and height; null if
  // it is not on a page laid out.
  (double, double, double)? _caretPixels() => _caret == null ? null : _pixelsOf(_caret!);

  // The same for a caret at [position].
  (double, double, double)? _pixelsOf(WoTextPosition position) {
    final WoTextMap? map = _map;
    if (map == null) return null;
    final WoCaretRect? rect = map.caretRect(position);
    if (rect == null || rect.page >= _pageTops.length) return null;
    final WoPage page = pages[rect.page];
    final ({int x, int y, int height}) shown = _shownCaret(map, rect);
    return (
      _pageLeft(page) + _pixels(shown.x),
      _pageTops[rect.page] + _pixels(shown.y),
      _pixels(shown.height),
    );
  }

  // Where the caret is seen on the page: in text that is turned, the room that it
  // takes from top to bottom.
  static ({int x, int y, int height}) _shownCaret(WoTextMap map, WoCaretRect rect) {
    final WoPlacedTextBox? box = map.box;
    if (box == null || box.rotation == 0) return (x: rect.x, y: rect.y, height: rect.height);
    final ({int x, int y}) a = box.toPage(rect.x, rect.y);
    final ({int x, int y}) b = box.toPage(rect.x, rect.y + rect.height);
    return (x: min(a.x, b.x), y: min(a.y, b.y), height: max((a.y - b.y).abs(), 1));
  }

  // Scrolls so that the caret is in view, with a little room around it.
  void _scrollToCaret() {
    final (double, double, double)? c = _caretPixels();
    if (c == null) return;
    final WxPoint start = getViewStartPixels();
    final WxSize client = getClientSize();
    int x = start.x;
    int y = start.y;
    const int room = 2 * _scrollStep;
    if (c.$2 < y) y = (c.$2 - room).floor();
    if (c.$2 + c.$3 > y + client.y) y = (c.$2 + c.$3 - client.y + room).ceil();
    if (c.$1 < x) x = (c.$1 - room).floor();
    if (c.$1 > x + client.x) x = (c.$1 - client.x + room).ceil();
    if (x == start.x && y == start.y) return;
    final int maxY = getVirtualSize().y - client.y;
    final int maxX = getVirtualSize().x - client.x;
    x = x.clamp(0, maxX < 0 ? 0 : maxX);
    y = y.clamp(0, maxY < 0 ? 0 : maxY);
    scroll((x / _scrollStep).round(), (y / _scrollStep).round());
    _updateCurrentPage();
  }

  // The text position at [point] (pixels in the window), null without
  // text.
  WoTextPosition? _positionAt(WxPoint point) {
    final (int index, int x, int y)? at = _textPoint(point);
    return at == null ? null : _map?.positionAt(at.$1, at.$2, at.$3);
  }

  // The same as [_pagePoint], but in a text box that is turned the place in its
  // text as it is before that.
  (int, int, int)? _textPoint(WxPoint point) {
    final (int index, int x, int y)? at = _pagePoint(point);
    final WoPlacedTextBox? box = _map?.box;
    if (at == null || box == null) return at;
    final ({int x, int y}) inText = box.toText(at.$2, at.$3);
    return (at.$1, inText.x, inText.y);
  }

  // The page at [point] (pixels in the window), or the nearest one, and the
  // place on it in twips.
  (int, int, int)? _pagePoint(WxPoint point) {
    if (_pageTops.isEmpty) return null;
    final WxPoint start = getViewStartPixels();
    final int x = point.x + start.x;
    final int y = point.y + start.y;
    // the page at y, or the nearest one in the gap above it
    int index = _pageAt(y);
    if (index < 0) return null;
    if (index + 1 < _pageTops.length && y > _pageTops[index] + _pixels(pages[index].height) + _gap / 2) index++;
    final WoPage page = pages[index];
    final int tx = ((x - _pageLeft(page)) * _twipsPerPixel / _zoom).round();
    final int ty = ((y - _pageTops[index]) * _twipsPerPixel / _zoom).round();
    return (index, tx, ty);
  }

  // ---- column widths by dragging the borders between table cells

  // The border being dragged: that on the right of the column, on a page,
  // where it was and where it is.
  ({int page, WoCellRange range, WoTextPoint at, int x})? _columnDrag;
  int _columnDragX = 0;
  // where on the border the button went down (twips)
  int _columnDragFrom = 0;
  ({WoTextPoint at, List<int> widths})? _columnWidths;
  int _cursor = wxCURSOR_IBEAM;
  // columns do not get narrower than this by dragging (twips)
  static const int _narrowColumn = 300;

  // The cell whose right border is at [point].
  ({int page, WoPlacedCell cell, int x})? _borderAt(WxPoint point) {
    final (int index, int x, int y)? at = _textPoint(point);
    if (at == null) return null;
    final int near = (3 * _twipsPerPixel / _zoom).round();
    for (final WoPlacedCell cell in _editedOn(at.$1)?.cells.reversed ?? const <WoPlacedCell>[]) {
      if (at.$3 < cell.y || at.$3 >= cell.y + cell.height) continue;
      if ((at.$2 - cell.x - cell.width).abs() <= near) return (page: at.$1, cell: cell, x: at.$2);
      // inside a cell of a nested table: not a border of the outer one
      if (at.$2 > cell.x + near && at.$2 < cell.x + cell.width) return null;
    }
    return null;
  }

  bool _startColumnDrag(WxPoint point) {
    final ({int page, WoPlacedCell cell, int x})? border = _borderAt(point);
    if (border == null) return false;
    final WoParagraph? paragraph = border.cell.cell.paragraphs.firstOrNull;
    final WoCellRange? range = paragraph == null ? null : _document?.cellRange(paragraph);
    if (paragraph == null || range == null) return false;
    _columnDrag =
        (page: border.page, range: range, at: (paragraph: paragraph, offset: 0), x: border.cell.x + border.cell.width);
    _columnDragX = _columnDrag!.x;
    _columnDragFrom = border.x;
    _capture();
    refresh();
    return true;
  }

  // The widths with the border where it is now: the column before it and the
  // one after it change, at the right edge the table.
  List<int> _draggedWidths(({int page, WoCellRange range, WoTextPoint at, int x}) drag, int by) {
    final List<int> widths = drag.range.columnWidths.toList();
    final int column = drag.range.lastColumn;
    int least(int width) => width < _narrowColumn ? width : _narrowColumn;
    int d = by;
    if (widths[column] + d < least(widths[column])) d = least(widths[column]) - widths[column];
    if (column + 1 < widths.length) {
      final int next = widths[column + 1];
      if (next - d < least(next)) d = next - least(next);
      widths[column + 1] -= d;
    } else {
      final int most = pages[drag.page].width - drag.x;
      if (d > most) d = most < 0 ? 0 : most;
    }
    widths[column] += d;
    return widths;
  }

  void _onColumnDragMotion(WxMouseEvent event) {
    final ({int page, WoCellRange range, WoTextPoint at, int x}) drag = _columnDrag!;
    if (!event.leftIsDown()) {
      _endColumnDrag();
      return;
    }
    final (int, int, int)? at = _textPoint(event.getPosition());
    if (at == null) return;
    final int column = drag.range.lastColumn;
    final int by = _draggedWidths(drag, at.$2 - _columnDragFrom)[column] - drag.range.columnWidths[column];
    if (drag.x + by == _columnDragX) return;
    _columnDragX = drag.x + by;
    refresh();
  }

  void _onColumnDragUp() {
    final ({int page, WoCellRange range, WoTextPoint at, int x}) drag = _columnDrag!;
    final int by = _columnDragX - drag.x;
    _endColumnDrag();
    if (by == 0) return;
    _columnWidths = (at: drag.at, widths: _draggedWidths(drag, by));
    onCommand?.call('table.column_widths');
    _columnWidths = null;
  }

  void _endColumnDrag() {
    if (_columnDrag == null) return;
    _columnDrag = null;
    if (hasCapture()) releaseMouse();
    refresh();
  }

  // The cursor over the borders between columns, and over links while Ctrl
  // (Cmd) is down ([link]).
  void _updateCursor(WxPoint point, {required bool link}) {
    int cursor = _borderAt(point) != null ? wxCURSOR_SIZEWE : wxCURSOR_IBEAM;
    if (link && cursor == wxCURSOR_IBEAM) {
      final WoTextPosition? at = _positionAt(point);
      if (at != null && _document?.linkAt((paragraph: at.paragraph, offset: at.offset)) != null) cursor = wxCURSOR_HAND;
    }
    final (int across, int down)? handle = cursor == wxCURSOR_IBEAM ? _handleAt(point) : null;
    if (handle != null) {
      cursor = switch (handle) {
        (0, _) => wxCURSOR_SIZENS,
        (_, 0) => wxCURSOR_SIZEWE,
        (final int across, final int down) => across == down ? wxCURSOR_SIZENWSE : wxCURSOR_SIZENESW,
      };
    }
    if (cursor == wxCURSOR_IBEAM) {
      // over a picture that a drag moves
      final WoTextPosition? at = _pictureAt(point);
      if (at != null && (_document?.objectAt(at.paragraph, at.offset)?.isFloating ?? false)) cursor = wxCURSOR_SIZING;
    }
    if (cursor == _cursor) return;
    _cursor = cursor;
    setCursor(WxCursor(cursor));
  }

  // The release of the button before may have been lost (e.g. to another
  // window): wxWidgets does not allow capturing the mouse twice.
  void _capture() {
    if (!hasCapture()) captureMouse();
  }

  void _onLeftDown(WxMouseEvent event) {
    setFocus();
    _focused = true;
    // a click ends a composition of an input method
    if (_composition.isNotEmpty) resetTextInput();
    if (!event.shiftDown() && _startColumnDrag(event.getPosition())) {
      event.skip();
      return;
    }
    final bool inBox = event.shiftDown() ? _inBox : _enterBoxAt(event.getPosition());
    if (!inBox) {
      if (_storyPart != null && !_goToHeaderAt(event.getPosition())) {
        event.skip();
        return;
      }
      if (!event.shiftDown()) _enterAt(event.getPosition());
    }
    final WoTextPosition? hit = _positionAt(event.getPosition());
    if (hit != null && event.cmdDown() && !event.shiftDown() && _openLink(hit)) {
      event.skip();
      return;
    }
    // a handle of the selected picture
    final (int across, int down)? handle = event.shiftDown() ? null : _handleAt(event.getPosition());
    if (handle != null && _beginPictureDrag(event.getPosition(), handle.$1, handle.$2)) {
      _capture();
      event.skip();
      return;
    }
    // a press in the selection may begin dragging it (drag and drop; not of
    // table cells)
    if (hit != null && !event.shiftDown() && _selectedCells == null && _inSelection(hit)) {
      _textDragFrom = event.getPosition();
      _capture();
      event.skip();
      return;
    }
    // a click selects a picture, and the press may begin dragging it
    if (!event.shiftDown() && _selectPicture(event.getPosition())) {
      _textDragFrom = event.getPosition();
      _capture();
      event.skip();
      return;
    }
    if (hit != null) {
      _caret = hit;
      if (!event.shiftDown() || _anchor == null) _anchor = hit;
      _goalX = null;
      _dragging = true;
      _capture();
      _caretMoved(scroll: false);
    }
    event.skip();
  }

  // Ctrl+click (Cmd+click) on a link: goes to its target in the document, or
  // opens its address. False if there is no link.
  bool _openLink(WoTextPosition position) {
    if (followLink(position)) return true;
    if (_document?.linkAt((paragraph: position.paragraph, offset: position.offset)) == null) return false;
    _caret = position;
    _anchor = position;
    _goalX = null;
    _caretMoved(scroll: false);
    onCommand?.call('link.open');
    return true;
  }

  /// Goes to the target of the link at [position] if it is in the document
  /// (e.g. in a table of contents); false if there is none.
  bool followLink(WoTextPosition position) {
    final WoTextPoint? target =
        _document?.linkTargetAt((paragraph: position.paragraph, offset: position.offset));
    if (target == null) return false;
    editBody();
    _caret = WoTextPosition(target.paragraph, target.offset);
    _anchor = _caret;
    _goalX = null;
    _caretMoved();
    return true;
  }

  // Whether [position] is in the selection (not at its ends; with
  // [character] whether the character after it is).
  bool _inSelection(WoTextPosition position, {bool character = false}) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null || caret == anchor) return false;
    final Set<WoTableCell>? cells = _selectedCells;
    if (cells != null) return cells.contains(_document?.cellOf(position.paragraph));
    final bool forward = map.compare(anchor, caret) <= 0;
    final WoTextPosition start = forward ? anchor : caret;
    final WoTextPosition end = forward ? caret : anchor;
    return map.compare(start, position) < (character ? 1 : 0) && map.compare(position, end) < 0;
  }

  void _cancelTextDrag() {
    if (_textDragFrom == null) return;
    _textDragFrom = null;
    if (hasCapture()) releaseMouse();
  }

  // ---- moving floating pictures and resizing pictures with the mouse

  // The picture that is dragged: its box when the drag began, and where the
  // button went down on the page (twips); the edges that are dragged: -1 for
  // the left or upper one, 1 for the right or lower one, both 0 if the
  // picture is moved.
  ({int page, int left, int top, int width, int height, int x, int y, int across, int down})? _pictureDrag;
  WxPoint _pictureDragPoint = WxPoint(0, 0);

  // Half the size of the handles of a picture in pixels, and how near a click
  // must be; the smallest size of a picture (twips).
  static const int _handle = 4;
  static const int _handleReach = 6;
  static const int _smallPicture = 120;

  // Begins moving the picture at [point], if it is the one that is selected
  // and floats.
  bool _startPictureDrag(WxPoint point) {
    final WoTextPosition? selected = selectedPicture;
    if (selected == null || _pictureAt(point) != selected) return false;
    if (!(_document!.objectAt(selected.paragraph, selected.offset)?.isFloating ?? false)) return false;
    return _beginPictureDrag(point, 0, 0);
  }

  bool _beginPictureDrag(WxPoint point, int across, int down) {
    final WoTextPosition? selected = selectedPicture;
    final ({int page, int x, int y, int width, int height})? shown = shownPicture;
    if (selected == null || shown == null || !_document!.canPlacePicture(selected.paragraph, selected.offset)) return false;
    final (int x, int y) at = _pointOnPage(point, shown.page);
    _pictureDrag = (
      page: shown.page, left: shown.x, top: shown.y, width: shown.width, height: shown.height, //
      x: at.$1, y: at.$2, across: across, down: down,
    );
    _pictureDragPoint = point;
    return true;
  }

  // [point] in twips from the corner of page [index], also outside of it.
  (int, int) _pointOnPage(WxPoint point, int index) {
    final WxPoint start = getViewStartPixels();
    return (
      ((point.x + start.x - _pageLeft(pages[index])) * _twipsPerPixel / _zoom).round(),
      ((point.y + start.y - _pageTops[index]) * _twipsPerPixel / _zoom).round(),
    );
  }

  // The handle of the selected picture at [point]: the edges it drags.
  (int across, int down)? _handleAt(WxPoint point) {
    final ({int page, int x, int y, int width, int height})? shown = shownPicture;
    final WoTextPosition? selected = selectedPicture;
    if (shown == null || selected == null) return null;
    final WxPoint start = getViewStartPixels();
    final double x = point.x + start.x - _pageLeft(pages[shown.page]) - _pixels(shown.x);
    final double y = point.y + start.y - _pageTops[shown.page] - _pixels(shown.y);
    for (final (int across, int down, double hx, double hy) in _handles(_pixels(shown.width), _pixels(shown.height))) {
      if ((x - hx).abs() <= _handleReach && (y - hy).abs() <= _handleReach) {
        return _document!.canPlacePicture(selected.paragraph, selected.offset) ? (across, down) : null;
      }
    }
    return null;
  }

  // The handles of a picture of [width] x [height] pixels, from its corner; of
  // a small one only the lower right corner, so that it can still be moved.
  static List<(int, int, double, double)> _handles(double width, double height) {
    const int room = 5 * _handleReach;
    return <(int, int, double, double)>[
      (1, 1, width, height),
      if (width >= room && height >= room) ...<(int, int, double, double)>[
        (-1, -1, 0, 0),
        (1, -1, width, 0),
        (-1, 1, 0, height),
      ],
      if (width >= 2 * room) ...<(int, int, double, double)>[(0, -1, width / 2, 0), (0, 1, width / 2, height)],
      if (height >= 2 * room) ...<(int, int, double, double)>[(-1, 0, 0, height / 2), (1, 0, width, height / 2)],
    ];
  }

  // Where the picture would be: moved to the page under the mouse, as a whole,
  // or with its new size.
  ({int page, int x, int y, int width, int height})? get _pictureDragPlace {
    final ({int page, int left, int top, int width, int height, int x, int y, int across, int down})? drag = _pictureDrag;
    if (drag == null || drag.page >= pages.length) return null;
    if (drag.across == 0 && drag.down == 0) {
      final (int index, int x, int y)? at = _pagePoint(_pictureDragPoint);
      if (at == null) return null;
      final WoPage page = pages[at.$1];
      return (
        page: at.$1,
        x: max(0, min(at.$2 - drag.x + drag.left, page.width - drag.width)),
        y: max(0, min(at.$3 - drag.y + drag.top, page.height - drag.height)),
        width: drag.width,
        height: drag.height,
      );
    }
    final WoPage page = pages[drag.page];
    final (int x, int y) at = _pointOnPage(_pictureDragPoint, drag.page);
    // not beyond the edges of the page (a picture that is there already may
    // get smaller)
    final int mostWidth = drag.across < 0 ? drag.left + drag.width : max(drag.width, page.width - drag.left);
    final int mostHeight = drag.down < 0 ? drag.top + drag.height : max(drag.height, page.height - drag.top);
    int width = drag.width;
    int height = drag.height;
    if (drag.across != 0 && drag.down != 0) {
      // a corner: the picture keeps its proportions
      final double wider = (drag.width + drag.across * (at.$1 - drag.x)) / drag.width;
      final double higher = (drag.height + drag.down * (at.$2 - drag.y)) / drag.height;
      final double least = _smallPicture / min(drag.width, drag.height);
      final double scale =
          max(min(1.0, least), min(max(wider, higher), min(mostWidth / drag.width, mostHeight / drag.height)));
      width = (drag.width * scale).round();
      height = (drag.height * scale).round();
    } else if (drag.across != 0) {
      width = max(min(drag.width, _smallPicture), min(mostWidth, drag.width + drag.across * (at.$1 - drag.x)));
    } else {
      height = max(min(drag.height, _smallPicture), min(mostHeight, drag.height + drag.down * (at.$2 - drag.y)));
    }
    return (
      page: drag.page,
      x: drag.across < 0 ? drag.left + drag.width - width : drag.left,
      y: drag.down < 0 ? drag.top + drag.height - height : drag.top,
      width: width,
      height: height,
    );
  }

  void _onPictureDragMotion(WxMouseEvent event) {
    if (!event.leftIsDown()) {
      _endPictureDrag();
      return;
    }
    _pictureDragPoint = event.getPosition();
    final int top = getViewStartPixels().y;
    if (_pictureDragPoint.y < 0) _scrollToY(top - _scrollStep);
    if (_pictureDragPoint.y > getClientSize().y) _scrollToY(top + _scrollStep);
    refresh();
  }

  void _onPictureDragUp(WxPoint point) {
    _pictureDragPoint = point;
    final ({int page, int x, int y, int width, int height})? to = _pictureDragPlace;
    final ({int page, int left, int top, int width, int height, int x, int y, int across, int down})? drag = _pictureDrag;
    _endPictureDrag();
    if (to == null || drag == null) return;
    if (to == (page: drag.page, x: drag.left, y: drag.top, width: drag.width, height: drag.height)) return;
    if (drag.across == 0 && drag.down == 0) {
      onCommand?.call('picture.move', <String, Object?>{'x': to.x / 20, 'y': to.y / 20, 'page': to.page + 1});
      return;
    }
    final WoTextPosition? selected = selectedPicture;
    final bool floats =
        selected != null && (_document?.objectAt(selected.paragraph, selected.offset)?.isFloating ?? false);
    onCommand?.call('picture.resize', <String, Object?>{
      'width': to.width / 20,
      'height': to.height / 20,
      // the edges that were not dragged stay where they are
      if (floats && to.x != drag.left) 'x': to.x / 20,
      if (floats && to.y != drag.top) 'y': to.y / 20,
    });
  }

  void _endPictureDrag() {
    if (_pictureDrag == null) return;
    _pictureDrag = null;
    if (hasCapture()) releaseMouse();
    refresh();
  }

  void _drawPictureDrag(WxGraphicsContext gc, int index, double left, double top) {
    final ({int page, int x, int y, int width, int height})? to = _pictureDragPlace;
    if (to == null || to.page != index) return;
    gc.setPen(WxPen(WxColour(0x2b, 0x7c, 0xd3), width: 1));
    gc.setBrush(WxBrush(WxColour(0x5b, 0xa7, 0xf5, alpha: 0x40)));
    gc.drawRectangle((left + _pixels(to.x)).roundToDouble(), (top + _pixels(to.y)).roundToDouble(),
        _pixels(to.width), _pixels(to.height));
    gc.setPen(wxTRANSPARENT_PEN);
  }

  /// The floating objects on the page with the index [page] that are, as the
  /// one at [picture], behind or in front of the text, in the order in which
  /// they are drawn.
  List<WoPlacedFloat> floatsBeside(WoTextPosition picture, int page) {
    final WoPlacedContent? content = page < pages.length ? _editedOn(page) : null;
    final WoFloating? floating = _document?.objectAt(picture.paragraph, picture.offset)?.floating;
    if (content == null || floating == null) return <WoPlacedFloat>[];
    return woFloatsInOrder(content, behindText: floating.behindText);
  }

  /// Where the picture that is selected alone is shown: the index of the page
  /// and its box there in twips. Null if there is none or it is not laid out.
  ({int page, int x, int y, int width, int height})? get shownPicture {
    final WoTextPosition? at = selectedPicture;
    final int page = at == null ? -1 : _map?.caretRect(at)?.page ?? -1;
    if (page < 0) return null;
    for (final _ShownPicture p in _picturesOn(page)) {
      if (p.paragraph == at!.paragraph && p.box.start == at.offset) {
        return (page: page, x: p.x, y: p.y, width: p.width, height: p.height);
      }
    }
    return null;
  }

  /// The place in the text that the floating picture at [picture] is to be
  /// attached to, to be shown at [x], [y] (twips) of the page with the index
  /// [page]: the start of the paragraph beside it, so that the text from there
  /// on goes around it. Null if it is to stay where it is, or cannot be on that page
  /// (from a table cell, header or note).
  WoTextPoint? anchorFor(WoTextPosition picture, int page, int x, int y) {
    if (_storyPart != null || _noteKind != null || _inBox || _document?.cellOf(picture.paragraph) != null) return null;
    if (page >= pages.length) return null;
    final List<WoPlacedLine> lines = <WoPlacedLine>[
      for (final WoPlacedLine l in pages[page].lines)
        if (!l.clipped && !l.repeated && _document?.cellOf(l.paragraph) == null) l,
    ];
    if (lines.isEmpty) return null;
    int startOf(WoPlacedLine l) => l.line.boxes.isEmpty ? 0 : max(0, l.line.boxes.first.start);
    List<WoPlacedLine> places =
        lines.where((WoPlacedLine l) => identical(l.line, l.layout.lines.first) && startOf(l) == 0).toList();
    // a page in the middle of a paragraph
    if (places.isEmpty) places = <WoPlacedLine>[lines.first];
    // those of the column
    final List<WoPlacedLine> column =
        places.where((WoPlacedLine l) => x >= l.x && x < l.x + l.layout.width).toList();
    if (column.isNotEmpty) places = column;
    WoPlacedLine best = places.first;
    for (final WoPlacedLine l in places) {
      if (l.y <= y) best = l;
    }
    if (best.paragraph == picture.paragraph && _map?.caretRect(picture)?.page == page) return null;
    return (paragraph: best.paragraph, offset: startOf(best));
  }

  void _onTextDragMotion(WxMouseEvent event) {
    final WxPoint from = _textDragFrom!;
    final WxPoint point = event.getPosition();
    if (event.leftIsDown() &&
        (point.x - from.x).abs() < _dragThreshold &&
        (point.y - from.y).abs() < _dragThreshold) {
      return;
    }
    if (event.leftIsDown() && _startPictureDrag(from)) {
      _textDragFrom = null; // (the mouse stays captured)
      _onPictureDragMotion(event);
      return;
    }
    _cancelTextDrag();
    if (event.leftIsDown()) _startDrag();
  }

  // Drags the selected text, to a place in this view or elsewhere. In wxDart
  // Native the drag is over when doDragDrop returns, in the other ports it
  // only begins there.
  void _startDrag() {
    final WxDataObject? data = onDragData?.call();
    if (data == null) return;
    final WxDropSource source = WxDropSource(data, this);
    _drag = (source: source, data: data);
    _draggedTo = null;
    source.doDragDrop(flags: wxDRAG_DEFAULT_MOVE, onDone: _onDragDone);
  }

  // Only text dropped in this view is moved. In other windows and programs
  // it is copied: what they report is no proof that they have kept it.
  void _onDragDone(int result) {
    final WoTextPosition? to = _draggedTo;
    _drag = null;
    _draggedTo = null;
    _endDrop();
    if (to == null || (result != wxDRAG_RESULT_COPY && result != wxDRAG_RESULT_MOVE) || _inSelection(to)) return;
    _dropTarget = to;
    onCommand?.call('edit.drop_text', <String, Object?>{'mode': result == wxDRAG_RESULT_COPY ? 'copy' : 'move'});
    _dropTarget = null;
  }

  // ---- drops from this view, other windows and programs

  void _onDropDragOver(WxDropEvent event) {
    final WxPoint point = event.getPosition();
    final int height = getClientSize().y;
    _dropScrollBy = point.y < _dropScrollZone
        ? -_scrollStep
        : point.y >= height - _dropScrollZone
            ? _scrollStep
            : 0;
    if (_dropScrollBy == 0) {
      _dropScroll?.cancel();
      _dropScroll = null;
    } else {
      // no timer runs during a drag from wxDart Native, but the event is sent
      // again and again
      _scrollForDrop();
      _dropScroll ??= Timer.periodic(_dropScrollTime, (_) => _scrollForDrop());
    }
    final WoTextPosition? hit = _positionAt(point);
    if (hit == null) {
      event.setResult(wxDRAG_RESULT_NONE);
    } else if (_drag == null) {
      // the other window or program keeps its text
      event.setResult(wxDRAG_RESULT_COPY);
    }
    if (hit != _dropTarget) {
      _dropTarget = hit;
      refresh();
    }
  }

  // Height of the zones at the upper and lower edge where a drag scrolls, in
  // pixels, and the time between two steps.
  static const int _dropScrollZone = 24;
  static const Duration _dropScrollTime = Duration(milliseconds: 50);

  void _scrollForDrop() {
    if (_sinceDropScroll.elapsed < _dropScrollTime) return;
    _sinceDropScroll.reset();
    _scrollToY(getViewStartPixels().y + _dropScrollBy);
  }

  void _endDrop() {
    _dropScroll?.cancel();
    _dropScroll = null;
    if (_dropTarget == null) return;
    _dropTarget = null;
    refresh();
  }

  void _onDropDrop(WxDropEvent event) {
    if (_positionAt(event.getPosition()) == null) event.veto();
  }

  void _onDropData(WxDropEvent event) {
    final WoTextPosition? hit = _positionAt(event.getPosition());
    _endDrop();
    if (_drag != null) {
      // _onDragDone knows whether it is to be moved or copied
      _draggedTo = hit;
      return;
    }
    event.setResult(wxDRAG_RESULT_COPY);
    if (hit == null || !_target.getData()) return;
    _dropTarget = hit;
    onCommand?.call('edit.drop_data');
    _dropTarget = null;
  }

  void _onMotion(WxMouseEvent event) {
    if (_textDragFrom != null) {
      _onTextDragMotion(event);
      return;
    }
    if (_pictureDrag != null) {
      _onPictureDragMotion(event);
      return;
    }
    if (_columnDrag != null) {
      _onColumnDragMotion(event);
      return;
    }
    if (!_dragging) {
      _updateCursor(event.getPosition(), link: event.cmdDown());
      event.skip();
      return;
    }
    if (!event.leftIsDown()) {
      _endDrag();
      return;
    }
    // above or below the view: scroll there
    final WxPoint point = event.getPosition();
    final int height = getClientSize().y;
    if (point.y < 0 || point.y > height) {
      final int top = getViewStartPixels().y;
      _scrollToY(point.y < 0 ? top - _scrollStep : top + _scrollStep);
    }
    final WoTextPosition? hit = _positionAt(point);
    if (hit != null && (hit != _caret || hit.upstream != _caret?.upstream)) {
      _caret = hit;
      _caretMoved(scroll: false);
    }
  }

  void _onLeftUp(WxMouseEvent event) {
    if (_pictureDrag != null) {
      _onPictureDragUp(event.getPosition());
      event.skip();
      return;
    }
    if (_textDragFrom != null) {
      // a click in the selection without dragging puts the caret there
      _cancelTextDrag();
      final WoTextPosition? hit = _positionAt(event.getPosition());
      if (hit != null && !_selectPicture(event.getPosition())) {
        _caret = hit;
        _anchor = hit;
        _goalX = null;
        _caretMoved(scroll: false);
      }
      event.skip();
      return;
    }
    if (_columnDrag != null) {
      _onColumnDragUp();
      event.skip();
      return;
    }
    // the last motion before the release may not have been sent
    if (_dragging) {
      final WoTextPosition? hit = _positionAt(event.getPosition());
      if (hit != null && (hit != _caret || hit.upstream != _caret?.upstream)) {
        _caret = hit;
        _caretMoved(scroll: false);
      }
    }
    _endDrag();
    event.skip();
  }

  void _endDrag() {
    if (!_dragging) return;
    _dragging = false;
    if (hasCapture()) releaseMouse();
  }

  void _onLeftDClick(WxMouseEvent event) {
    final ({int page, bool footer})? zone = _headerAt(event.getPosition());
    if (_inBox && _boxAt(event.getPosition()) != null) {
      // (the first click has gone into it)
    } else if (zone != null) {
      final ({int page, bool footer, String part})? now = story;
      if (now == null || now.page != zone.page || now.footer != zone.footer) {
        _endDrag();
        _headerAsked = zone;
        onCommand?.call('insert.header_footer', <String, Object?>{'part': zone.footer ? 'footer' : 'header'});
        _headerAsked = null;
        if (story != null) _enterBoxAt(event.getPosition());
        final WoTextPosition? hit = story == null ? null : _positionAt(event.getPosition());
        if (hit != null) {
          _caret = hit;
          _anchor = hit;
          _caretMoved(scroll: false);
        }
        return;
      }
    } else if (_storyPart != null) {
      _endDrag();
      final (int index, int x, int y)? at = _pagePoint(event.getPosition());
      editBody();
      final WoTextPosition? hit = at == null ? null : _map?.positionAt(at.$1, at.$2, at.$3);
      if (hit != null) {
        _caret = hit;
        _anchor = hit;
        _caretMoved(scroll: false);
      }
      return;
    }
    final WoTextMap? map = _map;
    final WoTextPosition? hit = _positionAt(event.getPosition());
    if (map == null || hit == null) {
      event.skip();
      return;
    }
    // the drag of the first click ends here
    _endDrag();
    if (_followNote(hit, event.getPosition())) return;
    if (_selectPicture(event.getPosition())) {
      _cancelTextDrag();
      onCommand?.call('picture.edit');
      return;
    }
    _selectWord(map, hit);
  }

  void _selectWord(WoTextMap map, WoTextPosition hit) {
    final ({WoTextPosition start, WoTextPosition end}) word = map.wordAt(hit);
    _anchor = word.start;
    _caret = word.end;
    _goalX = null;
    _caretMoved(scroll: false);
  }

  // Right click or long press: the context menu. Outside of the selection a
  // click places the caret, as in Word; a long press selects the word, so
  // that there is something to copy.
  void _onRightUp(WxMouseEvent event) {
    final bool touch = wxTheApp.isTouch();
    // (with a finger the word was selected when the press became a long one)
    if (!_pressed) _selectForMenu(event);
    _pressed = false;
    // below the finger, so that the selected word stays visible
    final WxPoint point = event.getPosition();
    onContextMenu?.call(touch ? WxPoint(point.x, point.y + 24) : point);
  }

  // Whether a long press has selected what the context menu is for.
  bool _pressed = false;

  void _onRightDown(WxMouseEvent event) {
    _pressed = wxTheApp.isTouch();
    if (_pressed) _selectForMenu(event);
    event.skip();
  }

  void _selectForMenu(WxMouseEvent event) {
    final bool inBox = _enterBoxAt(event.getPosition());
    if (!inBox) _enterAt(event.getPosition());
    final bool inText = inBox || _storyPart == null || _goToHeaderAt(event.getPosition());
    final WoTextMap? map = _map;
    final WoTextPosition? hit = inText ? _positionAt(event.getPosition()) : null;
    final bool touch = wxTheApp.isTouch();
    // (on a phone the focus would open the on-screen keyboard)
    if (!touch) setFocus();
    // (the nearest place in the text may be behind the picture)
    final WoTextPosition? picture = hit == null ? null : _pictureAt(event.getPosition());
    if (map != null && hit != null && !_inSelection(picture ?? hit, character: picture != null)) {
      if (picture != null) {
        _selectPicture(event.getPosition());
      } else if (touch) {
        _selectWord(map, hit);
      } else {
        _caret = hit;
        _anchor = hit;
        _goalX = null;
        _caretMoved(scroll: false);
      }
    }
  }

  // ---- the handles of the selection, for fingers

  /// Whether selected text has handles in touch mode. Only in wxDart Web: the
  /// other ports do not tell a finger that scrolls from one that drags yet.
  bool touchHandles = wxUsesHTML();

  // The size of the handles in pixels, and of the room around them in which a
  // finger takes them: away from the text and towards it.
  static const double _handleRadius = 9;
  static const double _handleRoom = 36;
  static const double _handleRoomInside = 8;

  WxSelectionHandle? _startHandle;
  WxSelectionHandle? _endHandle;
  Timer? _handlePlacing;

  /// The windows over the two handles that are shown, the one at the start of the
  /// selection first; empty without handles.
  List<WxSelectionHandle> get selectionHandles => <WxSelectionHandle>[
        for (final WxSelectionHandle? handle in <WxSelectionHandle?>[_startHandle, _endHandle])
          if (handle != null && handle.isShown()) handle,
      ];

  // While a handle is dragged: where the finger is, and how far from it the
  // middle of the line is that it drags the end of the selection in.
  WxPoint? _handleFinger;
  WxPoint _handleOffset = WxPoint(0, 0);
  Timer? _handleScroll;
  WxPoint _handleScrollBy = WxPoint(0, 0);

  // The ends of the selection if it has handles; a picture has its own.
  ({WoTextPosition start, WoTextPosition end})? get _handleEnds {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (!touchHandles || !wxTheApp.isTouch() || map == null || caret == null || anchor == null) return null;
    if (map.compare(anchor, caret) == 0 || _matchSelected || selectedPicture != null) return null;
    return map.compare(anchor, caret) < 0 ? (start: anchor, end: caret) : (start: caret, end: anchor);
  }

  // Draws the handles, in the virtual area, and has the windows over them
  // follow.
  void _drawHandles(WxGraphicsContext gc) {
    final ({WoTextPosition start, WoTextPosition end})? ends = _handleEnds;
    final (double, double, double)? start = ends == null ? null : _pixelsOf(ends.start);
    final (double, double, double)? end = ends == null ? null : _pixelsOf(ends.end);
    gc.setPen(wxTRANSPARENT_PEN);
    gc.setBrush(WxBrush(WxColour(0x2b, 0x7c, 0xd3)));
    const double r = _handleRadius;
    for (final bool atStart in const <bool>[true, false]) {
      final (double, double, double)? at = atStart ? start : end;
      if (at == null) continue;
      // a drop that points to the end of the text
      final double left = atStart ? at.$1 - 2 * r : at.$1;
      final double top = at.$2 + at.$3;
      gc.drawEllipse(left, top, 2 * r, 2 * r);
      gc.drawRectangle(atStart ? at.$1 - r : at.$1, top, r, r);
    }
    if (_handleFinger != null || (ends == null && _startHandle == null)) return;
    // (windows are not moved while the view is painted)
    _handlePlacing ??= Timer(Duration.zero, () {
      _handlePlacing = null;
      _placeHandles(start, end);
    });
  }

  void _placeHandles((double, double, double)? start, (double, double, double)? end) {
    if (_handleFinger != null) return;
    _startHandle ??= WxSelectionHandle(this,
        onBegin: (WxPoint point) => _beginHandleDrag(point, atStart: true), onMove: _dragHandle, onEnd: _endHandleDrag);
    _endHandle ??= WxSelectionHandle(this,
        onBegin: (WxPoint point) => _beginHandleDrag(point, atStart: false), onMove: _dragHandle, onEnd: _endHandleDrag);
    // the two do not cover each other below a short word
    final bool near = start != null && end != null && start.$2 + start.$3 == end.$2 + end.$3;
    final double inside = near ? min(_handleRoomInside, (end.$1 - start.$1) / 2) : _handleRoomInside;
    _placeHandle(_startHandle!, start, _handleRoom, inside);
    _placeHandle(_endHandle!, end, inside, _handleRoom);
  }

  void _placeHandle(WxSelectionHandle handle, (double, double, double)? at, double left, double right) {
    if (at == null) {
      if (handle.isShown()) handle.hide();
      return;
    }
    // (within the virtual area, which would grow otherwise)
    final WxSize area = getVirtualSize();
    final int x1 = max(0, (at.$1 - left).round());
    final int x2 = min(area.x, (at.$1 + right).round());
    final int y1 = (at.$2 + at.$3).round();
    final int y2 = min(area.y, y1 + _handleRoom.round());
    final WxPoint view = getViewStartPixels();
    handle.setPositionAndSize(x1 - view.x, y1 - view.y, max(1, x2 - x1), max(1, y2 - y1));
    if (!handle.isShown()) handle.show();
  }

  void _beginHandleDrag(WxPoint point, {required bool atStart}) {
    final ({WoTextPosition start, WoTextPosition end})? ends = _handleEnds;
    final (double, double, double)? at = ends == null ? null : _pixelsOf(atStart ? ends.start : ends.end);
    if (ends == null || at == null) return;
    // the end that is dragged is the caret
    _caret = atStart ? ends.start : ends.end;
    _anchor = atStart ? ends.end : ends.start;
    _goalX = null;
    final WxPoint view = getViewStartPixels();
    _handleOffset =
        WxPoint((at.$1 - view.x - point.x).round(), (at.$2 + at.$3 / 2 - view.y - point.y).round());
    _handleFinger = point;
  }

  void _dragHandle(WxPoint point) {
    if (_handleFinger == null) return;
    _handleFinger = point;
    final WxSize client = getClientSize();
    int step(int at, int size) => at < _dropScrollZone
        ? -_scrollStep
        : at >= size - _dropScrollZone
            ? _scrollStep
            : 0;
    _handleScrollBy = WxPoint(step(point.x, client.x), step(point.y, client.y));
    if (_handleScrollBy.x == 0 && _handleScrollBy.y == 0) {
      _handleScroll?.cancel();
      _handleScroll = null;
    } else {
      _handleScroll ??= Timer.periodic(_dropScrollTime, (_) {
        _scrollBy(_handleScrollBy);
        _selectToHandle();
      });
    }
    _selectToHandle();
  }

  void _scrollBy(WxPoint by) {
    final WxPoint start = getViewStartPixels();
    final WxSize area = getVirtualSize();
    final WxSize client = getClientSize();
    final int x = (start.x + by.x).clamp(0, max(0, area.x - client.x));
    final int y = (start.y + by.y).clamp(0, max(0, area.y - client.y));
    if (x == start.x && y == start.y) return;
    scroll((x / _scrollStep).round(), (y / _scrollStep).round());
    _updateCurrentPage();
    refresh();
  }

  // Moves the end of the selection that is dragged to the finger; at least one
  // character stays selected.
  void _selectToHandle() {
    final WoTextMap? map = _map;
    final WoTextPosition? anchor = _anchor;
    final WxPoint? finger = _handleFinger;
    if (map == null || anchor == null || finger == null) return;
    final WoTextPosition? hit = _positionAt(WxPoint(finger.x + _handleOffset.x, finger.y + _handleOffset.y));
    if (hit == null || map.compare(hit, anchor) == 0) return;
    if (hit == _caret && hit.upstream == _caret?.upstream) return;
    _caret = hit;
    _caretMoved(scroll: false);
  }

  void _endHandleDrag() {
    _handleScroll?.cancel();
    _handleScroll = null;
    _handleFinger = null;
    // the windows go to the new places
    refresh();
  }

  void _onKeyDown(WxKeyEvent event) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    if (map == null || caret == null || !map.contains(caret.paragraph)) {
      _scrollKeys(event);
      return;
    }
    final bool shift = event.shiftDown();
    // Cmd on macOS (meta), Ctrl elsewhere; a word: Option on macOS, Ctrl
    // elsewhere. Decided by the keys, which also works in a browser.
    final bool meta = event.metaDown();
    final bool word = !meta && (event.altDown() || event.controlDown());
    final WoTextPosition? anchor = _anchor;
    final bool selected = anchor != null && anchor != caret;
    // without Shift, Left and Right first collapse a selection
    WoTextPosition selectionStart() => anchor == null || map.compare(caret, anchor) <= 0 ? caret : anchor;
    WoTextPosition selectionEnd() => anchor == null || map.compare(caret, anchor) >= 0 ? caret : anchor;
    WoTextPosition? target;
    bool vertical = false;
    switch (event.getKeyCode()) {
      case WXK_LEFT:
        if (meta) {
          target = map.lineStart(caret);
        } else if (selected && !shift && !word) {
          target = selectionStart();
        } else {
          target = word ? map.previousWordStart(caret) : map.previousCharacter(caret);
        }
      case WXK_RIGHT:
        if (meta) {
          target = map.lineEnd(caret);
        } else if (selected && !shift && !word) {
          target = selectionEnd();
        } else if (word) {
          target = event.altDown() ? map.nextWordEnd(caret) : map.nextWordStart(caret);
        } else {
          target = map.nextCharacter(caret);
        }
      case WXK_UP:
        if (meta) {
          target = map.start;
        } else if (word) {
          target = map.paragraphStart(caret);
        } else {
          vertical = true;
          target = map.lineAbove(caret, _goal(map, caret)) ?? map.lineStart(caret);
        }
      case WXK_DOWN:
        if (meta) {
          target = map.end;
        } else if (word) {
          target = map.nextParagraphStart(caret);
        } else {
          vertical = true;
          target = map.lineBelow(caret, _goal(map, caret)) ?? map.lineEnd(caret);
        }
      case WXK_HOME:
        target = event.cmdDown() ? map.start : map.lineStart(caret);
      case WXK_END:
        target = event.cmdDown() ? map.end : map.lineEnd(caret);
      case WXK_ESCAPE when _pictureDrag != null:
        _endPictureDrag();
        return;
      case WXK_ESCAPE when _inBox:
        leaveTextBox();
        return;
      case WXK_ESCAPE when _storyPart != null || _noteKind != null:
        editBody();
        return;
      case WXK_PAGEUP || WXK_PAGEDOWN when _storyPart != null || _noteKind != null || _inBox:
        _scrollKeys(event);
        return;
      case WXK_PAGEUP || WXK_PAGEDOWN:
        vertical = true;
        target = _pageMove(map, caret, event.getKeyCode() == WXK_PAGEDOWN);
      case WXK_BACK:
        onCommand?.call(word ? 'edit.delete_word_backward' : 'edit.delete_backward');
        return;
      case WXK_DELETE || WXK_NUMPAD_DELETE:
        onCommand?.call(word ? 'edit.delete_word_forward' : 'edit.delete_forward');
        return;
      case WXK_RETURN || WXK_NUMPAD_ENTER:
        if (shift && event.cmdDown()) {
          // a column break, as in Word
          onCommand?.call('insert.break', <String, Object?>{'kind': 'column'});
        } else if (shift) {
          // a line break, as in Word
          onCommand?.call('edit.insert_text', <String, Object?>{'text': '\n'});
        } else if (event.cmdDown()) {
          // a page break (Ctrl+Enter, Cmd+Enter on macOS), as in Word
          onCommand?.call('insert.break', <String, Object?>{'kind': 'page'});
        } else {
          onCommand?.call('edit.new_paragraph');
        }
        return;
      case WXK_TAB when !event.cmdDown() && !event.altDown():
        // in a table the next cell (Shift+Tab: the one before; Ctrl+Tab: a tab
        // character), in a list the level, else a tab character
        if (_document?.cellOf(caret.paragraph) != null) {
          if (event.controlDown()) {
            onCommand?.call('edit.insert_text', <String, Object?>{'text': '\t'});
          } else {
            onCommand?.call(shift ? 'table.previous_cell' : 'table.next_cell');
          }
          return;
        }
        if (_tabChangesLevel()) {
          onCommand?.call(shift ? 'para.decrease_indent' : 'para.increase_indent');
          return;
        }
        onCommand?.call('edit.insert_text', <String, Object?>{'text': '\t'});
        return;
      default:
        event.skip();
        return;
    }
    if (target == null) return;
    if (!vertical) _goalX = null;
    _caret = target;
    if (!shift) _anchor = target;
    _caretMoved();
  }

  // The x where moving up and down began.
  int _goal(WoTextMap map, WoTextPosition caret) => _goalX ??= map.caretRect(caret)?.x ?? 0;

  // Page Up/Down: the view scrolls by its height, the caret goes to the
  // same place in the view.
  WoTextPosition? _pageMove(WoTextMap map, WoTextPosition caret, bool down) {
    final (double, double, double)? c = _caretPixels();
    if (c == null) return null;
    final int goal = _goal(map, caret);
    final int top = getViewStartPixels().y;
    final int height = getClientSize().y;
    final int by = down ? height - _scrollStep : -(height - _scrollStep);
    _scrollToY(top + by);
    final int moved = getViewStartPixels().y - top;
    // at the top or bottom of the document: to its start or end
    if (moved == 0) return down ? map.end : map.start;
    final int y = (c.$2 + c.$3 / 2).round() + moved;
    int index = _pageAt(y);
    if (index < 0) return null;
    if (index + 1 < _pageTops.length && y > _pageTops[index] + _pixels(pages[index].height)) index++;
    final int ty = ((y - _pageTops[index]) * _twipsPerPixel / _zoom).round();
    final WoTextPosition? target = map.positionAt(index, goal, ty);
    return target?.withUpstream(false);
  }

  // The keys without text to move in: they scroll.
  void _scrollKeys(WxKeyEvent event) {
    final int top = getViewStartPixels().y;
    final int height = getClientSize().y;
    switch (event.getKeyCode()) {
      case WXK_PAGEDOWN:
        _scrollToY(top + height - _scrollStep);
      case WXK_PAGEUP:
        _scrollToY(top - height + _scrollStep);
      case WXK_DOWN:
        _scrollToY(top + _scrollStep);
      case WXK_UP:
        _scrollToY(top - _scrollStep);
      case WXK_HOME:
        _scrollToY(0);
      case WXK_END:
        _scrollToY(getVirtualSize().y);
      default:
        event.skip();
    }
  }

  void _updateVirtualSize() {
    final WxSize client = getClientSize();
    final int width = _widestPage + 2 * _gap;
    setVirtualSize(WxSize(width > client.x ? width : client.x, _height > client.y ? _height : client.y));
  }

  // The height of the view after the last size event.
  int _clientHeight = 0;

  void _onSize(WxSizeEvent event) {
    _updateVirtualSize();
    // smaller now, e.g. by the on-screen keyboard: keep the caret visible
    final int height = getClientSize().y;
    final int before = _clientHeight;
    _clientHeight = height;
    if (_focused && height > 0 && height < before) {
      final (double, double, double)? c = _caretPixels();
      final int top = getViewStartPixels().y;
      if (c != null && c.$2 >= top && c.$2 < top + before && c.$2 + c.$3 > top + height) _scrollToCaret();
    }
    _updateCurrentPage();
    onResized?.call();
    refresh();
    event.skip();
  }

  // Left edge of [page]: centred in the window, or at the gap if the
  // window is narrower than the page.
  double _pageLeft(WoPage page) {
    final int width = getVirtualSize().x;
    final double left = (width - _pixels(page.width)) / 2;
    return left > _gap ? left.floorToDouble() : _gap.toDouble();
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final List<WoPage> pages = this.pages;
    if (pages.isEmpty) return;
    doPrepareDC(dc);
    final WxGraphicsContext gc = WxGraphicsContext.fromDC(dc);
    _pictures?.beginPaint();
    final WxPoint start = getViewStartPixels();
    final WxSize client = getClientSize();
    for (int i = 0; i < _pageTops.length && i < pages.length; i++) {
      final WoPage page = pages[i];
      final double top = _pageTops[i].toDouble();
      final double height = _pixels(page.height);
      if (top > start.y + client.y || top + height < start.y) continue;
      _drawPage(dc, gc, i, page, _pageLeft(page), top);
    }
    _drawHandles(gc);
  }

  void _drawPage(WxPaintDC dc, WxGraphicsContext gc, int index, WoPage page, double left, double top) {
    final double width = _pixels(page.width);
    final double height = _pixels(page.height);
    // shadow, then the white sheet with a thin border
    gc.setPen(wxTRANSPARENT_PEN);
    gc.setBrush(WxBrush(WxColour(0xc8, 0xc8, 0xc8)));
    gc.drawRectangle(left + 2, top + 2, width, height);
    gc.setPen(WxPen(WxColour(0xb4, 0xb4, 0xb4)));
    gc.setBrush(wxWHITE_BRUSH);
    gc.drawRectangle(left, top, width, height);
    gc.setPen(wxTRANSPARENT_PEN);
    if (_marginMarks) _drawMarginMarks(gc, page, left, top);
    // only what is in the view, with a little more for rounding
    final double viewTop = getViewStartPixels().y.toDouble();
    final (double, double) visible = (viewTop - 8, viewTop + getClientSize().y + 8);
    _ScreenPainter(this, dc, gc, visible: visible).drawPage(page, left, top,
        edited: _editedOn(index) ?? WoPlacedContent.empty,
        editedBox: _inBox && _map?.storyPage == index ? _map?.box : null,
        drawBehindText: (double left, double top) => _drawSelection(gc, index, left, top));
    _drawTurned(gc, index, left, top, () {
      _drawSelectedPictures(gc, index, left, top);
      if (_pictureDrag != null) _drawPictureDrag(gc, index, left, top);
    });
    if (_storyPart != null) _drawHeaderMarks(dc, gc, page, left, top);
    _drawTurned(gc, index, left, top, () {
      _drawCaret(gc, index, left, top);
      _drawComposition(dc, gc, index, left, top);
    });
    final ({int page, WoCellRange range, WoTextPoint at, int x})? drag = _columnDrag;
    if (drag != null && drag.page == index) {
      _fill(gc, WxColour(0x60, 0x60, 0x60), (left + _pixels(_columnDragX)).roundToDouble(), top, 1, height);
    }
  }

  // Calls [draw], turned as the text of the text box that is edited on page
  // [index].
  void _drawTurned(WxGraphicsContext gc, int index, double left, double top, void Function() draw) {
    final WoPlacedTextBox? box = _map?.storyPage == index ? _map?.box : null;
    if (box == null || box.rotation == 0) {
      draw();
      return;
    }
    final double x = left + box.x * _zoom / _twipsPerPixel, y = top + box.y * _zoom / _twipsPerPixel;
    gc.pushState();
    gc.translate(x, y);
    gc.rotate(box.rotation * pi / 180);
    gc.translate(-x, -y);
    draw();
    gc.popState();
  }

  /// Shows or hides the marks at the corners of the text area (shown at
  /// first).
  void showMarginMarks({required bool show}) {
    if (show == _marginMarks) return;
    _marginMarks = show;
    refresh();
  }

  bool _marginMarks = true;

  /// Shows or hides the formatting marks: signs for spaces, tabs, breaks and
  /// the ends of paragraphs (hidden at first). Only on the screen, not in the
  /// PDF; the layout stays the same.
  void showFormattingMarks({required bool show}) {
    if (show == _formattingMarks) return;
    _formattingMarks = show;
    refresh();
  }

  bool _formattingMarks = false;

  // Two thin grey lines at each corner of the text area, outside of it in
  // the margins, as in LibreOffice. Only on the screen, not in the PDF.
  void _drawMarginMarks(WxGraphicsContext gc, WoPage page, double left, double top) {
    const int length = 340; // 6 mm
    final WxColour colour = WxColour(0xc0, 0xc0, 0xc0);
    for (final bool right in <bool>[false, true]) {
      for (final bool bottom in <bool>[false, true]) {
        final int marginX = right ? page.marginRight : page.marginLeft;
        final int marginY = bottom ? page.marginBottom : page.marginTop;
        // the pixel next to the text area
        final double x = (left + _pixels(right ? page.width - marginX : marginX)).roundToDouble() - (right ? 0 : 1);
        final double y = (top + _pixels(bottom ? page.height - marginY : marginY)).roundToDouble() - (bottom ? 0 : 1);
        final double w = _pixels(min(length, marginX)).roundToDouble();
        final double h = _pixels(min(length, marginY)).roundToDouble();
        if (w > 1) _fill(gc, colour, right ? x : x - w + 1, y, w, 1);
        if (h > 1) _fill(gc, colour, x, bottom ? y : y - h + 1, 1, h);
      }
    }
  }

  // While a header or footer is edited: dashed lines between them and the
  // text, with labels at the left edge of the page, as in Word.
  void _drawHeaderMarks(WxPaintDC dc, WxGraphicsContext gc, WoPage page, double left, double top) {
    final WxColour colour = WxColour(0x5b, 0x7d, 0xb1);
    final double width = _pixels(page.width);
    final WxFont font = wxInterfaceFont(11);
    dc.setFont(font);
    final bool several = pages.last.sectionNumber > 1;
    for (final bool footer in <bool>[false, true]) {
      final double y = (top + _pixels(footer ? page.height - page.marginBottom : page.marginTop)).roundToDouble();
      for (double x = 0; x < width; x += 8) {
        _fill(gc, colour, left + x, y, min(5, width - x), 1);
      }
      String label = woTr(switch (page.headerType) {
        'first' => footer ? woTrMark('First page footer') : woTrMark('First page header'),
        'even' => footer ? woTrMark('Even page footer') : woTrMark('Even page header'),
        _ => footer ? woTrMark('Footer') : woTrMark('Header'),
      });
      if (several) {
        label = woTr('{header} – section {number}',
            args: <String, String>{'header': label, 'number': '${page.sectionNumber}'});
      }
      final WxSize extent = dc.getTextExtent(label);
      final double height = extent.y + 4;
      final double labelTop = footer ? y - height : y + 1;
      _fill(gc, WxColour(0xe4, 0xec, 0xf7), left + 1, labelTop, extent.x + 12, height);
      gc.setFont(font, colour);
      gc.drawText(label, left + 7, labelTop + 2);
    }
  }

  // The places of [showMatches] on page [index], yellow behind the text.
  /// Marks the text that comments are about, null for none.
  void showComments(List<WoCommentMark>? marks) {
    if (marks == null && _comments == null) return;
    _comments = marks;
    refresh();
  }

  List<WoCommentMark>? _comments;

  // The text with comments on page [index]: yellow, the one of the comment
  // that is selected stronger.
  void _drawComments(WxGraphicsContext gc, int index, double left, double top) {
    final List<WoCommentMark>? comments = _comments;
    final WoTextMap? map = _map;
    if (comments == null || map == null || _noteKind != null || _storyPart != null || _inBox) return;
    for (final bool selected in <bool>[false, true]) {
      for (final WoCommentMark mark in comments) {
        if (mark.isSelected != selected || !map.contains(mark.start.paragraph) || !map.contains(mark.end.paragraph)) continue;
        final WoTextPosition start = map.clamp(WoTextPosition(mark.start.paragraph, mark.start.offset));
        final WoTextPosition end = map.clamp(WoTextPosition(mark.end.paragraph, mark.end.offset));
        _fillRects(gc, selected ? WxColour(0xff, 0xd9, 0x66) : WxColour(0xff, 0xf2, 0xcc),
            map.selectionRects(start, end, index), left, top);
      }
    }
  }

  void _drawMatches(WxGraphicsContext gc, int index, double left, double top) {
    final Map<WoParagraph, List<({int start, int end})>>? matches = _matches;
    final WoTextMap? map = _map;
    if (matches == null || matches.isEmpty || map == null) return;
    final Set<WoParagraph> done = <WoParagraph>{};
    for (final WoPlacedLine line in _editedOn(index)?.lines ?? const <WoPlacedLine>[]) {
      if (!done.add(line.paragraph)) continue;
      for (final ({int start, int end}) m in matches[line.paragraph] ?? const <({int start, int end})>[]) {
        _fillRects(
            gc,
            WxColour(0xff, 0xec, 0x8c),
            map.selectionRects(WoTextPosition(line.paragraph, m.start), WoTextPosition(line.paragraph, m.end), index),
            left,
            top);
      }
    }
  }

  // Whether the selection is one of the places of [showMatches].
  bool get _matchSelected {
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null || caret.paragraph != anchor.paragraph) return false;
    final int start = min(caret.offset, anchor.offset);
    final int end = max(caret.offset, anchor.offset);
    return _matches?[caret.paragraph]?.any((({int start, int end}) m) => m.start == start && m.end == end) ?? false;
  }

  // The selection on page [index]: light blue behind the text, grey when
  // the view does not have the focus; orange for a place of [showMatches].
  void _drawSelection(WxGraphicsContext gc, int index, double left, double top) {
    _drawComments(gc, index, left, top);
    _drawMatches(gc, index, left, top);
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null || caret == anchor) return;
    final WxColour colour = _matchSelected
        ? WxColour(0xff, 0xa9, 0x40)
        : _focused || _handleEnds != null // (on a phone without the focus, which opens the keyboard)
            ? WxColour(0xb3, 0xd7, 0xff)
            : WxColour(0xd9, 0xd9, 0xd9);
    final Set<WoTableCell>? cells = _selectedCells;
    final Iterable<WoSelectionRect> rects = cells == null
        ? map.selectionRects(anchor, caret, index)
        : <WoSelectionRect>[
            for (final WoPlacedCell c in _editedOn(index)?.cells ?? const <WoPlacedCell>[])
              if (cells.contains(c.cell)) (x: c.x, y: c.y, width: c.width, height: c.height),
          ];
    _fillRects(gc, colour, rects, left, top);
  }

  // The selection over the pictures, which hide the one behind the text.
  void _drawSelectedPictures(WxGraphicsContext gc, int index, double left, double top) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null || caret == anchor) return;
    for (final _ShownPicture p in _picturesOn(index)) {
      final WoTextPosition start = WoTextPosition(p.paragraph, p.box.start);
      final WoTextPosition end = WoTextPosition(p.paragraph, p.box.start + 1);
      final Set<WoTableCell>? cells = _selectedCells;
      final bool forward = map.compare(anchor, caret) <= 0;
      final bool selected = cells != null
          ? cells.contains(_document?.cellOf(p.paragraph))
          : map.compare(forward ? anchor : caret, start) <= 0 && map.compare(end, forward ? caret : anchor) <= 0;
      if (!selected) continue;
      final double x = (left + _pixels(p.x)).roundToDouble();
      final double y = (top + _pixels(p.y)).roundToDouble();
      final double width = _pixels(p.width);
      final double height = _pixels(p.height);
      gc.setPen(WxPen(_focused ? WxColour(0x2b, 0x7c, 0xd3) : WxColour(0x90, 0x90, 0x90), width: 2));
      gc.setBrush(WxBrush(_focused ? WxColour(0x5b, 0xa7, 0xf5, alpha: 0x50) : WxColour(0xa0, 0xa0, 0xa0, alpha: 0x50)));
      gc.drawRectangle(x, y, width, height);
      if (selectedPicture == start && (_document?.canPlacePicture(p.paragraph, p.box.start) ?? false)) {
        gc.setBrush(wxWHITE_BRUSH);
        gc.setPen(WxPen(_focused ? WxColour(0x2b, 0x7c, 0xd3) : WxColour(0x90, 0x90, 0x90), width: 1));
        for (final (int _, int _, double hx, double hy) in _handles(width, height)) {
          gc.drawRectangle((x + hx).roundToDouble() - _handle, (y + hy).roundToDouble() - _handle, 2.0 * _handle, 2.0 * _handle);
        }
      }
      gc.setPen(wxTRANSPARENT_PEN);
    }
  }

  // The pictures of page [index] in the text that is edited, with their
  // place on the page, in the order in which they are drawn: those behind
  // the text, those in it and those in front of it.
  Iterable<_ShownPicture> _picturesOn(int index) sync* {
    final WoPlacedContent? content = _editedOn(index);
    if (content == null) return;
    Iterable<_ShownPicture> floating({required bool behindText}) => content.floats.isEmpty
        ? const <_ShownPicture>[]
        : <_ShownPicture>[
            for (final WoPlacedFloat f in woFloatsInOrder(content, behindText: behindText))
              if (f.object.picture != null)
                (paragraph: f.paragraph, box: f.box, x: f.x, y: f.y, width: f.width, height: f.height, behindText: behindText),
          ];
    yield* floating(behindText: true);
    for (final WoPlacedLine placed in content.lines) {
      if (placed.clipped) continue;
      for (final WoLayoutBox box in placed.line.boxes) {
        if (box.object?.picture == null || box.objectHeight <= 0) continue;
        yield (
          paragraph: placed.paragraph,
          box: box,
          x: placed.x + box.x,
          y: placed.y + placed.line.baseline - box.baselineShift - box.objectHeight,
          width: box.width,
          height: box.objectHeight,
          behindText: false,
        );
      }
    }
    yield* floating(behindText: false);
  }

  /// To be called before the view is destroyed: images still being decoded
  /// are not drawn any more.
  void dropPictures() => _pictures = null;

  /// The place of the picture that is selected alone, null if there is none.
  WoTextPosition? get selectedPicture {
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (_document == null || caret == null || anchor == null || caret.paragraph != anchor.paragraph) return null;
    if ((caret.offset - anchor.offset).abs() != 1) return null;
    final WoTextPosition start = caret.offset < anchor.offset ? caret : anchor;
    return _document!.pictureAt(start.paragraph, start.offset) == null ? null : start;
  }

  /// The image of the picture that is selected alone, if it is shown whole
  /// and upright, else null.
  WxBitmap? get selectedBitmap {
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (caret == null || anchor == null || caret.paragraph != anchor.paragraph) return null;
    if ((caret.offset - anchor.offset).abs() != 1) return null;
    // the end of the picture may be the start of the next line or page
    final WoTextPosition start = caret.offset < anchor.offset ? caret : anchor;
    final int page = _map?.caretRect(start)?.page ?? -1;
    if (page < 0) return null;
    for (final _ShownPicture p in _picturesOn(page)) {
      if (p.paragraph != start.paragraph || p.box.start != start.offset) continue;
      final WoPicture picture = p.box.object!.picture!;
      return picture.isPlain ? _pictures?.bitmapOf(picture.part) : null;
    }
    return null;
  }

  // Selects the picture at [point] (as Word does); false if there is none.
  bool _selectPicture(WxPoint point) {
    final WoTextPosition? at = _pictureAt(point);
    if (at == null) return false;
    _anchor = at;
    _caret = WoTextPosition(at.paragraph, at.offset + 1);
    _goalX = null;
    _caretMoved(scroll: false);
    return true;
  }

  // The place in the text of the picture at [point], null if there is none.
  WoTextPosition? _pictureAt(WxPoint point) {
    final (int index, int x, int y)? at = _textPoint(point);
    if (at == null) return null;
    // the one on top
    WoTextPosition? found;
    for (final _ShownPicture p in _picturesOn(at.$1)) {
      if (at.$2 < p.x || at.$2 >= p.x + p.width || at.$3 < p.y || at.$3 >= p.y + p.height) continue;
      if (p.behindText && _isOnLine(at.$1, at.$2, at.$3)) continue;
      found = WoTextPosition(p.paragraph, p.box.start);
    }
    return found;
  }

  // Whether there is a line of text at a point of page [index]: a click
  // there does not mean the picture behind it.
  bool _isOnLine(int index, int x, int y) {
    final WoPlacedContent? content = _editedOn(index);
    return content != null && _isLineAt(content, x, y);
  }

  static bool _isLineAt(WoPlacedContent content, int x, int y) => content.lines
      .any((WoPlacedLine l) => y >= l.y && y < l.y + l.line.height && x >= l.x && x < l.x + l.layout.width);

  void _fillRects(WxGraphicsContext gc, WxColour colour, Iterable<WoSelectionRect> rects, double left, double top) {
    for (final WoSelectionRect r in rects) {
      // whole pixels, so that the rectangles of neighbouring lines meet
      final double x1 = (left + _pixels(r.x)).roundToDouble();
      final double x2 = (left + _pixels(r.x + r.width)).roundToDouble();
      final double y1 = (top + _pixels(r.y)).roundToDouble();
      final double y2 = (top + _pixels(r.y + r.height)).roundToDouble();
      _fill(gc, colour, x1, y1, x2 - x1 < 1 ? 1 : x2 - x1, y2 - y1);
    }
  }

  // The caret on page [index]: a line one pixel wide (more when zoomed),
  // while the view has the focus and the caret is in its on phase.
  void _drawCaret(WxGraphicsContext gc, int index, double left, double top) {
    _drawDropTarget(gc, index, left, top);
    if (!_focused || !_caretOn) return;
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    if (map == null || caret == null) return;
    final WoCaretRect? rect = map.caretRect(caret);
    if (rect == null || rect.page != index) return;
    final double width = _zoom >= 2 ? _zoom.floorToDouble() : 1;
    final double x = (left + _pixels(rect.x)).roundToDouble();
    _fill(gc, wxBLACK, x - (width / 2).floorToDouble(), top + _pixels(rect.y), width, _pixels(rect.height));
  }

  // Where dragged text would be dropped: a caret in grey, always shown.
  void _drawDropTarget(WxGraphicsContext gc, int index, double left, double top) {
    final WoTextMap? map = _map;
    final WoTextPosition? target = _dropTarget;
    if (map == null || target == null) return;
    final WoCaretRect? rect = map.caretRect(target);
    if (rect == null || rect.page != index) return;
    final double width = _zoom >= 2 ? _zoom.floorToDouble() * 2 : 2;
    final double x = (left + _pixels(rect.x)).roundToDouble();
    _fill(gc, WxColour(0x60, 0x60, 0x60), x - (width / 2).floorToDouble(), top + _pixels(rect.y), width, _pixels(rect.height));
  }

  // The provisional text of an input method at the caret, on a white
  // background over the text after it, underlined (it is not part of the
  // layout until it is confirmed). Drawn in a sans serif font of the
  // height of the line, not in the font of the text.
  void _drawComposition(WxPaintDC dc, WxGraphicsContext gc, int index, double left, double top) {
    if (_composition.isEmpty) return;
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    if (map == null || caret == null) return;
    final WoCaretRect? rect = map.caretRect(caret);
    if (rect == null || rect.page != index) return;
    final double height = _pixels(rect.height);
    final WxFont font = WxFont(max(6, height * 0.6), family: wxFONTFAMILY_SWISS);
    dc.setFont(font);
    final WxSize extent = dc.getTextExtent(_composition);
    final double x = left + _pixels(rect.x);
    final double y = top + _pixels(rect.y);
    final double textTop = y + (height - extent.y) / 2;
    _fill(gc, wxWHITE, x, y, extent.x + 2, height);
    gc.setFont(font, wxBLACK);
    gc.drawText(_composition, x + 1, textTop);
    _fill(gc, wxBLACK, x + 1, textTop + extent.y, extent.x.toDouble(), 1);
    // the cursor of the input method within the provisional text
    if (_focused) {
      final double cursorX = x + 1 + dc.getTextExtent(_composition.substring(0, _compositionCursor.clamp(0, _composition.length))).x;
      _fill(gc, wxBLACK, cursorX.roundToDouble(), y, 1, height);
    }
  }

  // ---- Text input (WxTextInputClient) ----
  //
  // The text of the input method is the paragraph of the caret: positions
  // are offsets in its text, as in WoTextPosition. Confirmed text arrives
  // as char events (_onChar).

  void _onChar(WxKeyEvent event) {
    final int c = event.getUnicodeKey();
    // shortcuts (Cmd, Ctrl) are not text; Ctrl+Alt is AltGr on Windows
    if (c < 32 || c == 127 || event.metaDown() || (event.controlDown() && !event.altDown())) {
      event.skip();
      return;
    }
    onCommand?.call('edit.insert_text', <String, Object?>{'text': String.fromCharCode(c)});
  }

  @override
  void setComposition(String text, int cursor) {
    _composition = text;
    _compositionCursor = cursor;
    refresh();
  }

  @override
  void endComposition() {
    if (_composition.isEmpty) return;
    _composition = '';
    _compositionCursor = 0;
    refresh();
  }

  @override
  void replaceText(int start, int length, String text) {
    final WoTextPosition? caret = _caret;
    if (caret == null) return;
    final int textLength = caret.paragraph.text.length;
    final int from = start.clamp(0, textLength);
    final int to = (start + length).clamp(from, textLength);
    _anchor = WoTextPosition(caret.paragraph, from);
    _caret = WoTextPosition(caret.paragraph, to);
    onCommand?.call('edit.insert_text', <String, Object?>{'text': text});
  }

  @override
  int getTextLength() => _caret?.paragraph.text.length ?? 0;

  @override
  String getTextInRange(int start, int length) {
    final String text = _caret?.paragraph.text ?? '';
    final int from = start.clamp(0, text.length);
    return text.substring(from, (start + length).clamp(from, text.length));
  }

  @override
  (int, int) getTextSelection() {
    final WoTextPosition? caret = _caret;
    if (caret == null) return (0, 0);
    final WoTextPosition? anchor = _anchor;
    // a selection that goes beyond the paragraph counts as the caret alone
    final int start = anchor != null && anchor.paragraph == caret.paragraph ? anchor.offset : caret.offset;
    return (start, caret.offset);
  }

  @override
  WxRect getTextRect(int start, int length) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    if (map == null || caret == null) return WxRect(0, 0, 1, 1);
    final int textLength = caret.paragraph.text.length;
    final WoCaretRect? from = map.caretRect(WoTextPosition(caret.paragraph, start.clamp(0, textLength)));
    if (from == null || from.page >= _pageTops.length) return WxRect(0, 0, 1, 1);
    final WoCaretRect? to = length > 0
        ? map.caretRect(WoTextPosition(caret.paragraph, (start + length).clamp(0, textLength), upstream: true))
        : null;
    final WoPage page = pages[from.page];
    final WxPoint view = getViewStartPixels();
    final ({int x, int y, int height}) shown = _shownCaret(map, from);
    final double x = _pageLeft(page) + _pixels(shown.x) - view.x;
    final double y = _pageTops[from.page] + _pixels(shown.y) - view.y;
    // the width up to the end on the same line, else the caret alone
    final double width = to != null && to.page == from.page && to.y == from.y ? _pixels(to.x - from.x) : 1;
    return WxRect(x.floor(), y.floor(), max(1, width.ceil()), max(1, _pixels(from.height).ceil()));
  }

  // ---- drawing the text

  void _fill(WxGraphicsContext gc, WxColour colour, double x, double y, double width, double height) {
    gc.setBrush(WxBrush(colour));
    gc.drawRectangle(x, y, width, height);
  }

  // Draws a text box with its left end at [x]. The ports draw a whole word
  // with the font's kerning and ligatures; where the layout does not do the
  // same (see [_drawnAsLaidOut]), the characters are drawn one by one at
  // the positions of the layout, so that the text looks the same in all
  // ports and never runs into the next word.
  void _drawBox(WxDC dc, WxGraphicsContext gc, WoLayoutBox box, double x, double baseline, WxColour colour) {
    final WoRunFormat format = box.format;
    // The size in pixels: half points * 10 twips / 15 twips per pixel
    // (text drawn with a graphics context is not enlarged on touch
    // devices, unlike the text of controls).
    final double size = box.fontSize * 10 * _zoom / _twipsPerPixel;
    WoFontMetrics face = box.metrics;
    bool italic = format.italic;
    if (identical(face, woFallbackMetrics(bold: format.bold))) {
      // upright as in the PDF; emoji in colour, from the system
      italic = false;
      if (box.text.runes.any((int c) => c >= 0x1F300)) face = woFontMetrics('Arial', bold: format.bold)!;
    }
    final (WxFont font, double ascent) = _font(dc, face, size, format.bold, italic);
    gc.setFont(font, colour);
    // drawText takes the top of the text; the layout gives the baseline.
    final double top = baseline - ascent;
    final String text = box.text;
    if (_drawnAsLaidOut(box)) {
      gc.drawText(text, x, top);
      return;
    }
    // one by one: the advance (and kerning) of each character as in the
    // layout, scaled with w:w, plus the character spacing
    final WoFontMetrics m = box.metrics;
    int units = 0;
    int index = 0;
    int previous = -1;
    final List<int> runes = m.composed(text).runes.toList();
    for (int i = 0; i < runes.length; i++) {
      final int rune = runes[i];
      final int first = i;
      // combining accents are drawn together with their letter
      while (i + 1 < runes.length && woIsCombiningMark(runes[i + 1])) {
        i++;
      }
      if (format.kerning && previous >= 0) units += m.kerningOf(previous, rune);
      int twips = m.unitsToTwips(units, box.fontSize);
      if (format.scale != 100) twips = (twips * format.scale + 50) ~/ 100;
      twips += format.characterSpacing * index;
      gc.drawText(String.fromCharCodes(runes, first, i + 1), x + _pixels(twips), top);
      units += m.advanceOf(rune);
      previous = rune;
      index++;
    }
  }

  // Whether the ports draw the text of [box] as the layout placed it.
  // They kern (browsers, Flutter and Core Text do by default), the layout
  // kerns only where the run asks for it (`w:kern`): a word whose kerning
  // adds up to half a pixel or more is drawn one character at a time.
  // Ligatures (fi, ff, …) change a width by a fraction of a pixel and are
  // left to the port. Character spacing and scaling (`w:spacing`, `w:w`)
  // cannot be drawn with drawText. Decided from the text and the font's
  // metrics alone, so that all ports decide alike (the extents a port
  // measures are whole pixels, too coarse to tell).
  bool _drawnAsLaidOut(WoLayoutBox box) {
    final WoRunFormat format = box.format;
    if (format.characterSpacing != 0 || format.scale != 100) return false;
    if (format.kerning) return true;
    final WoFontMetrics m = box.metrics;
    int kerning = 0;
    int previous = -1;
    for (final int rune in m.composed(box.text).runes) {
      if (previous >= 0) kerning += m.kerningOf(previous, rune);
      previous = rune;
    }
    return _pixels(m.unitsToTwips(kerning.abs(), box.fontSize)) < 0.5;
  }

  // The font to draw with: the font the layout measured with (e.g.
  // Carlito for Calibri), the generic family as fallback.
  (WxFont, double) _font(WxDC dc, WoFontMetrics metrics, double size, bool bold, bool italic) {
    // Native: a point is 1/72 inch and a font of [size] pixels needs fewer
    // points on Linux (96 dpi) and Windows, where the resolution is that of
    // the monitor: 96 dpi times its scaling (125 %, 150 %, ...). A memory DC
    // has 96 dpi there. Everywhere else a point is a pixel.
    double dpiScale = 1;
    if (wxUsesNative() && (wxIsLinux() || wxIsMSW())) {
      if (wxIsMSW() && dc is! WxMemoryDC) dpiScale = getDPIScaleFactor();
      size *= 72 / (96 * dpiScale);
    }
    // (the ascent is in pixels, so it depends on the resolution, too)
    final (String, double, double, bool, bool) key =
        (metrics.family, size, dpiScale, bold || metrics.bold, italic || metrics.italic);
    final (WxFont, double)? cached = _fonts[key];
    if (cached != null) return cached;
    final String family = metrics.family.toLowerCase();
    final int generic = family.contains('mono')
        ? wxFONTFAMILY_TELETYPE
        : (family.contains('serif') && !family.contains('sans')) || family == 'caladea'
            ? wxFONTFAMILY_ROMAN
            : wxFONTFAMILY_SWISS;
    // In wxDart Web and Flutter (and on macOS) the point size of a font is
    // its size in pixels.
    final WxFont font = WxFont(size,
        family: generic,
        style: key.$5 ? wxFONTSTYLE_ITALIC : wxFONTSTYLE_NORMAL,
        weight: key.$4 ? wxFONTWEIGHT_BOLD : wxFONTWEIGHT_NORMAL,
        faceName: metrics.family);
    dc.setFont(font);
    final WxTextExtent extent = dc.getTextExtentEx('Hg');
    // the height includes the external leading in wxWidgets on macOS
    // (wxDart Native); text is drawn with its ascent below the given top
    final (WxFont, double) result =
        (font, (extent.height - extent.descent - extent.externalLeading).toDouble());
    _fonts[key] = result;
    return result;
  }
}

// Draws the text of the pages with the fonts of the view.
class _ScreenPainter extends WxPagePainter {
  _ScreenPainter(this._view, this._dc, WxGraphicsContext gc, {this.plain = false, super.visible})
      : super(gc, unitsPerTwip: _view._zoom / WxDocumentView._twipsPerPixel);

  final WxDocumentView _view;
  final WxDC _dc;

  /// Whether nothing is paler, whatever is edited: a picture of the page.
  final bool plain;

  @override
  WxGraphicsBitmap? imageOf(WoPicture picture, double width, double height) {
    final double scale = plain ? 1 : _view.getContentScaleFactor();
    final WxSize size = WxSize((width * scale).ceil(), (height * scale).ceil());
    if (!plain) return _view._pictures?.graphicsBitmapFor(picture, size, gc);
    // (not kept: it belongs to the graphics context of this picture)
    final WxBitmap? bitmap = _view._pictures?.bitmapFor(picture, size);
    return bitmap == null ? null : gc.createBitmap(bitmap);
  }

  @override
  bool get paleHeaders => !plain && _view._storyPart == null;

  @override
  bool get paleBody => !plain && _view._storyPart != null;

  @override
  void drawText(WoLayoutBox box, double x, double baseline) =>
      _view._drawBox(_dc, gc, box, x, baseline, textColour(box.format));

  @override
  void drawMarks(WoPlacedLine placed, double left, double top) {
    final WoDocument? document = _view._document;
    if (plain || !_view._formattingMarks || document == null) return;
    woDrawFormattingMarks(this, document, placed, left, top,
        (String text, double size, double x, double baseline, WxColour colour) {
      final (WxFont font, double ascent) = _view._font(_dc, woFontMetrics('Arial')!, size, false, false);
      gc.setFont(font, colour);
      gc.drawText(text, x, baseline - ascent);
    });
  }
}
