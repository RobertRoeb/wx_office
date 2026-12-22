// The document area of the main window: the pages of the document.

import 'dart:async';
import 'dart:math';

import 'package:wo_docx/wo_docx.dart';
import 'package:wo_fonts/wo_fonts.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../commands/editor_state.dart';
import '../commands/text_edits.dart';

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
/// press of a second selects the word and asks for the context menu, as a
/// click with the right button does. Nothing changes before the finger is
/// lifted or the second is over.
///
/// The caret blinks while the view has the focus; the selection is blue
/// then, grey without the focus.
///
/// Decorations: underlines of all kinds (`words` leaves out spaces),
/// strikethrough, highlight and shading of text, paragraph shading, tab
/// leaders, table cell backgrounds and borders; drawings appear as grey
/// placeholders of their size.
///
/// Open: images themselves, floating drawings, list labels (not in the
/// layout yet), paragraph borders.
class WxDocumentView extends WxScrolledWindow implements WxTextInputClient {
  /// Creates the view, empty until [setDocument]. [onPagesChanged] is
  /// called when [currentPage], [pageCount] or [isLayoutDone] may have
  /// changed; [onResized] when the size of the view has changed.
  /// [onCommand] executes the command with the given id, for the keys
  /// that edit (Backspace, Delete, Enter). [onSelectionChanged] is called
  /// when the caret or the selection may have changed. [onContextMenu]
  /// shows the context menu at a position in the view.
  WxDocumentView(WxWindow parent, {this.onPagesChanged, this.onResized, this.onCommand, this.onSelectionChanged, this.onContextMenu})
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
    bindRightUpEvent(_onRightUp);
    bindMotionEvent(_onMotion);
    bindSetFocusEvent(_onSetFocus);
    bindKillFocusEvent(_onKillFocus);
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

  // Twips per pixel at 100 %.
  static const double _twipsPerPixel = 15;
  // Space around and between the pages, in pixels.
  static const int _gap = 20;
  static const int _scrollStep = 20;
  // Milliseconds of layout per slice.
  static const int _sliceMilliseconds = 12;
  // Milliseconds of layout at once after an edit.
  static const int _editSliceMilliseconds = 300;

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

  // Fonts by face, size, bold and italic, and their ascent in pixels.
  final Map<(String, double, bool, bool), (WxFont, double)> _fonts = <(String, double, bool, bool), (WxFont, double)>{};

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
  // selection, whether the mouse has moved far enough to drag, and the
  // place it would be dropped.
  WxPoint? _textDragFrom;
  bool _textDragging = false;
  WoTextPosition? _dropTarget;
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

  /// The number of pages laid out so far.
  int get pageCount => pages.length;

  /// Whether the whole document has been laid out.
  bool get isLayoutDone => _job?.isDone ?? true;

  /// The page in the middle of the view, from 1.
  int get currentPage => _currentPage;

  /// The zoom in percent.
  int get zoom => (_zoom * 100).round();

  /// The caret, null before the first page is laid out.
  WoTextPosition? get caret => _caret;

  /// The other end of the selection (equal to [caret] without one).
  WoTextPosition? get anchor => _anchor;

  /// Whether text is selected.
  bool get hasSelection => _caret != null && _anchor != null && _caret != _anchor;

  /// Where the selected text is being dropped (the `edit.drop_text`
  /// command takes it from here), null when no text is dragged.
  WoTextPosition? get dropTarget => _dropTarget;

  /// Selects the whole document (the text laid out so far while the
  /// layout runs).
  void selectAll() {
    final WoTextMap? map = _map;
    if (map == null || map.start == null) return;
    _anchor = map.start;
    _caret = map.end;
    _goalX = null;
    _caretMoved(scroll: false);
  }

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

  /// The document has been changed (an edit, undo or redo): lays it out
  /// again and puts the selection at [selection]. The pages are laid out
  /// at once for a moment (the whole of a short document), so that the
  /// view does not jump; the rest follows as after [setDocument].
  ///
  /// Only the changed paragraphs are laid out again: the layouts of the
  /// others are taken over (see `WoLayoutJob`); the pages are made anew.
  void showChange(WoTextSelection selection) {
    _caret = WoTextPosition(selection.caret.paragraph, selection.caret.offset);
    _anchor = WoTextPosition(selection.anchor.paragraph, selection.anchor.offset);
    _goalX = null;
    _layoutDocument(firstSlice: _editSliceMilliseconds, reuse: true);
    _caretMoved();
  }

  /// Lays out [document] and shows it from its first page, with the caret
  /// at its start.
  void setDocument(WoDocument document) {
    _document = document;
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
    _zoom = zoom;
    _fonts.clear();
    _updatePositions(0);
    _updateVirtualSize();
    final WxSize client = getClientSize();
    final int x = ((getVirtualSize().x - client.x) / 2).round();
    final int y = index < 0 ? 0 : (_pageTops[index] + offset * _zoom).round();
    scroll(x > 0 ? (x / _scrollStep).round() : 0, (y / _scrollStep).round());
    _updateCurrentPage();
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
    final WoLayoutJob job = WoLayoutJob(document, hyphenation: hyphenation, reuse: reuse ? _job : null);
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
    while (!job.step(1) && watch.elapsedMilliseconds < milliseconds) {}
    _updateMap(job);
    // The last page may still grow: it is positioned again next time.
    final int complete = job.isDone ? job.pages.length : job.pages.length - 1;
    _updatePositions(before > 0 ? before - 1 : 0);
    _updateVirtualSize();
    _loadFonts(job.pages, complete);
    _updateCurrentPage(notify: false);
    onPagesChanged?.call();
    // only the pages in view need painting
    final int start = getViewStartPixels().y;
    final int end = start + getClientSize().y;
    final int first = before > 0 ? before - 1 : 0;
    if (first < _pageTops.length && _pageTops[first] <= end) refresh();
    if (!job.isDone) {
      _timer = Timer(Duration.zero, () => _layoutSlice(job));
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
      for (final WoPlacedLine placed in page.lines) {
        for (final WoLayoutBox box in placed.line.boxes) {
          if (box.kind != WoBoxKind.text && box.kind != WoBoxKind.hyphen) continue;
          final String? file = WxBundledResources.fontFile(box.metrics.family,
              bold: box.format.bold || box.metrics.bold, italic: box.format.italic || box.metrics.italic);
          if (file != null && !WxBundledResources.isFontLoaded(file)) files.add(file);
        }
      }
    }
    if (files.isEmpty) return;
    Future.wait(files.map(WxBundledResources.loadFont)).then((List<bool> loaded) {
      if (!loaded.contains(true)) return;
      _fonts.clear();
      refresh();
    });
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

  void _onSetFocus(WxFocusEvent event) {
    _focused = true;
    _caretMoved(scroll: false);
    event.skip();
  }

  void _onKillFocus(WxFocusEvent event) {
    _focused = false;
    _dragging = false;
    _cancelTextDrag();
    _blink?.cancel();
    _blink = null;
    refresh();
    event.skip();
  }

  // The caret in pixels in the virtual area: x, top and height; null if
  // it is not on a page laid out.
  (double, double, double)? _caretPixels() {
    final WoTextPosition? caret = _caret;
    final WoTextMap? map = _map;
    if (caret == null || map == null) return null;
    final WoCaretRect? rect = map.caretRect(caret);
    if (rect == null || rect.page >= _pageTops.length) return null;
    final WoPage page = pages[rect.page];
    return (
      _pageLeft(page) + _pixels(rect.x),
      _pageTops[rect.page] + _pixels(rect.y),
      _pixels(rect.height),
    );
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
    final WoTextMap? map = _map;
    if (map == null || _pageTops.isEmpty) return null;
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
    return map.positionAt(index, tx, ty);
  }

  void _onLeftDown(WxMouseEvent event) {
    setFocus();
    _focused = true;
    // a click ends a composition of an input method
    if (_composition.isNotEmpty) resetTextInput();
    final WoTextPosition? hit = _positionAt(event.getPosition());
    // a press in the selection may begin dragging it (drag and drop)
    if (hit != null && !event.shiftDown() && _inSelection(hit)) {
      _textDragFrom = event.getPosition();
      _textDragging = false;
      captureMouse();
      event.skip();
      return;
    }
    if (hit != null) {
      _caret = hit;
      if (!event.shiftDown() || _anchor == null) _anchor = hit;
      _goalX = null;
      _dragging = true;
      captureMouse();
      _caretMoved(scroll: false);
    }
    event.skip();
  }

  // Whether [position] is in the selection (not at its ends).
  bool _inSelection(WoTextPosition position) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null || caret == anchor) return false;
    final bool forward = map.compare(anchor, caret) <= 0;
    final WoTextPosition start = forward ? anchor : caret;
    final WoTextPosition end = forward ? caret : anchor;
    return map.compare(start, position) < 0 && map.compare(position, end) < 0;
  }

  void _cancelTextDrag() {
    if (_textDragFrom == null) return;
    _textDragFrom = null;
    _textDragging = false;
    _dropTarget = null;
    if (hasCapture()) releaseMouse();
    setCursor(WxCursor(wxCURSOR_IBEAM));
    refresh();
  }

  void _onTextDragMotion(WxMouseEvent event) {
    final WxPoint from = _textDragFrom!;
    final WxPoint point = event.getPosition();
    if (!event.leftIsDown()) {
      _cancelTextDrag();
      return;
    }
    if (!_textDragging) {
      if ((point.x - from.x).abs() < _dragThreshold && (point.y - from.y).abs() < _dragThreshold) return;
      _textDragging = true;
      setCursor(WxCursor(wxCURSOR_ARROW));
    }
    final int height = getClientSize().y;
    if (point.y < 0 || point.y > height) {
      final int top = getViewStartPixels().y;
      _scrollToY(point.y < 0 ? top - _scrollStep : top + _scrollStep);
    }
    final WoTextPosition? hit = _positionAt(point);
    if (hit != _dropTarget) {
      _dropTarget = hit;
      refresh();
    }
  }

  void _onTextDragUp(WxMouseEvent event) {
    final bool dragged = _textDragging;
    final WoTextPosition? hit = _positionAt(event.getPosition());
    _textDragFrom = null;
    _textDragging = false;
    if (hasCapture()) releaseMouse();
    setCursor(WxCursor(wxCURSOR_IBEAM));
    if (!dragged) {
      // a click in the selection without dragging puts the caret there
      _dropTarget = null;
      if (hit != null) {
        _caret = hit;
        _anchor = hit;
        _goalX = null;
        _caretMoved(scroll: false);
      }
      return;
    }
    _dropTarget = hit;
    if (hit != null && !_inSelection(hit)) {
      // copies with Alt (Option on the Mac) or Ctrl, as Word
      final bool copy = event.altDown() || event.controlDown();
      onCommand?.call('edit.drop_text', <String, Object?>{'mode': copy ? 'copy' : 'move'});
    }
    _dropTarget = null;
    refresh();
  }

  void _onMotion(WxMouseEvent event) {
    if (_textDragFrom != null) {
      _onTextDragMotion(event);
      return;
    }
    if (!_dragging) {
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
    if (_textDragFrom != null) {
      _onTextDragUp(event);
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
    final WoTextMap? map = _map;
    final WoTextPosition? hit = _positionAt(event.getPosition());
    if (map == null || hit == null) {
      event.skip();
      return;
    }
    // the drag of the first click ends here
    _endDrag();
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
    final WoTextMap? map = _map;
    final WoTextPosition? hit = _positionAt(event.getPosition());
    final bool touch = wxTheApp.isTouch();
    // (on a phone the focus would open the on-screen keyboard)
    if (!touch) setFocus();
    if (map != null && hit != null && !_inSelection(hit)) {
      if (touch) {
        _selectWord(map, hit);
      } else {
        _caret = hit;
        _anchor = hit;
        _goalX = null;
        _caretMoved(scroll: false);
      }
    }
    // below the finger, so that the selected word stays visible
    final WxPoint point = event.getPosition();
    onContextMenu?.call(touch ? WxPoint(point.x, point.y + 24) : point);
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
        if (shift) {
          // a line break, as in Word
          onCommand?.call('edit.insert_text', <String, Object?>{'text': '\n'});
        } else if (event.cmdDown()) {
          // a page break (Ctrl+Enter, Cmd+Enter on macOS), as in Word
          onCommand?.call('edit.insert_text', <String, Object?>{'text': '\f'});
        } else {
          onCommand?.call('edit.new_paragraph');
        }
        return;
      case WXK_TAB when !event.cmdDown() && !event.altDown():
        // in a list the level (Shift+Tab: back), else a tab character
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
    final WxPoint start = getViewStartPixels();
    final WxSize client = getClientSize();
    for (int i = 0; i < _pageTops.length && i < pages.length; i++) {
      final WoPage page = pages[i];
      final double top = _pageTops[i].toDouble();
      final double height = _pixels(page.height);
      if (top > start.y + client.y || top + height < start.y) continue;
      _drawPage(dc, gc, i, page, _pageLeft(page), top);
    }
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
    // backgrounds: table cells, paragraphs, text
    for (final WoPlacedCell cell in page.cells) {
      final WxColour? colour = _optionalColour(cell.cell.shading);
      if (colour == null) continue;
      _fill(gc, colour, left + _pixels(cell.x), top + _pixels(cell.y), _pixels(cell.width), _pixels(cell.height));
    }
    for (final WoPlacedLine placed in page.lines) {
      final WoParagraphFormat format = placed.layout.format;
      final WxColour? colour = _optionalColour(format.shading);
      if (colour == null) continue;
      final int x = placed.x + format.indentLeft;
      final int right = placed.x + placed.layout.width - format.indentRight;
      _fill(gc, colour, left + _pixels(x), top + _pixels(placed.y), _pixels(right - x), _pixels(placed.line.height));
    }
    for (final WoPlacedLine placed in page.lines) {
      _drawTextBackgrounds(gc, placed, left, top);
    }
    _drawSelection(gc, index, left, top);
    for (final WoPlacedLine placed in page.lines) {
      for (final WoLayoutBox box in placed.line.boxes) {
        final double x = left + _pixels(placed.x + box.x);
        final double baseline = top + _pixels(placed.y + placed.line.baseline - box.baselineShift);
        switch (box.kind) {
          case WoBoxKind.text || WoBoxKind.hyphen || WoBoxKind.label:
            if (box.text.isNotEmpty) _drawBox(dc, gc, box, x, baseline);
          case WoBoxKind.tab:
            if (box.leader != null) _drawLeader(gc, box, x, baseline);
          case WoBoxKind.object:
            _drawObject(gc, box, x, baseline);
          case WoBoxKind.space:
            break;
        }
      }
      _drawLines(gc, placed, left, top);
    }
    for (final WoPlacedCell cell in page.cells) {
      _drawCellBorders(gc, cell, left, top);
    }
    _drawCaret(gc, index, left, top);
    _drawComposition(dc, gc, index, left, top);
  }

  // The selection on page [index]: light blue behind the text, grey when
  // the view does not have the focus.
  void _drawSelection(WxGraphicsContext gc, int index, double left, double top) {
    final WoTextMap? map = _map;
    final WoTextPosition? caret = _caret;
    final WoTextPosition? anchor = _anchor;
    if (map == null || caret == null || anchor == null || caret == anchor) return;
    final WxColour colour = _focused ? WxColour(0xb3, 0xd7, 0xff) : WxColour(0xd9, 0xd9, 0xd9);
    for (final WoSelectionRect r in map.selectionRects(anchor, caret, index)) {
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
    final double x = _pageLeft(page) + _pixels(from.x) - view.x;
    final double y = _pageTops[from.page] + _pixels(from.y) - view.y;
    // the width up to the end on the same line, else the caret alone
    final double width = to != null && to.page == from.page && to.y == from.y ? _pixels(to.x - from.x) : 1;
    return WxRect(x.floor(), y.floor(), max(1, width.ceil()), max(1, _pixels(from.height).ceil()));
  }

  // ---- decorations

  // Highlight colours of Word (`w:highlight`).
  static const Map<String, String> _highlights = <String, String>{
    'yellow': 'FFFF00', 'green': '00FF00', 'cyan': '00FFFF', 'magenta': 'FF00FF', 'blue': '0000FF',
    'red': 'FF0000', 'darkBlue': '000080', 'darkCyan': '008080', 'darkGreen': '008000',
    'darkMagenta': '800080', 'darkRed': '800000', 'darkYellow': '808000', 'darkGray': '808080',
    'lightGray': 'C0C0C0', 'black': '000000', 'white': 'FFFFFF',
  };

  void _fill(WxGraphicsContext gc, WxColour colour, double x, double y, double width, double height) {
    gc.setBrush(WxBrush(colour));
    gc.drawRectangle(x, y, width, height);
  }

  // The boxes of a line that text decorations cover: all but the spaces
  // at its end (which hang over the margin).
  static int _decoratedEnd(List<WoLayoutBox> boxes) {
    int end = boxes.length;
    while (end > 0 && boxes[end - 1].kind == WoBoxKind.space) {
      end--;
    }
    return end;
  }

  // Shading and highlight of the text, from the ascent to the descent of
  // its font (shading first, the highlight above it, as in Word).
  void _drawTextBackgrounds(WxGraphicsContext gc, WoPlacedLine placed, double left, double top) {
    final List<WoLayoutBox> boxes = placed.line.boxes;
    final int end = _decoratedEnd(boxes);
    for (int i = 0; i < end; i++) {
      final WoLayoutBox box = boxes[i];
      if (box.kind == WoBoxKind.object) continue;
      final WoRunFormat format = box.format;
      final String? highlight = format.highlight == null ? null : _highlights[format.highlight];
      if (format.shading == null && highlight == null) continue;
      final WoFontMetrics m = box.metrics;
      final int baseline = placed.y + placed.line.baseline - box.baselineShift;
      final double y = top + _pixels(baseline - m.unitsToTwips(m.winAscent, box.fontSize));
      final double height = _pixels(m.unitsToTwips(m.winAscent + m.winDescent, box.fontSize));
      final double x = left + _pixels(placed.x + box.x);
      // round to whole pixels so that neighbouring boxes leave no gap
      final double w = (left + _pixels(placed.x + box.x + box.width)).roundToDouble() - x.roundToDouble();
      for (final String? colour in <String?>[format.shading, highlight]) {
        final WxColour? c = _optionalColour(colour);
        if (c != null) _fill(gc, c, x.roundToDouble(), y, w, height);
      }
    }
  }

  // Underline and strikethrough of a line. Neighbouring boxes with the same
  // line are drawn as one, so that dashes and waves go on across them.
  void _drawLines(WxGraphicsContext gc, WoPlacedLine placed, double left, double top) {
    final List<WoLayoutBox> boxes = placed.line.boxes;
    final int end = _decoratedEnd(boxes);
    // pending underline: kind, colour, y and thickness in twips, from, to
    (String, WxColour, int, int, int, int)? pending;
    void flush() {
      final (String, WxColour, int, int, int, int)? p = pending;
      pending = null;
      if (p == null) return;
      _decorationLine(gc, p.$1, p.$2, left + _pixels(placed.x + p.$5), left + _pixels(placed.x + p.$6),
          top + _pixels(p.$3), _pixels(p.$4));
    }

    for (int i = 0; i < end; i++) {
      final WoLayoutBox box = boxes[i];
      final WoRunFormat format = box.format;
      final String? kind = format.underline;
      final bool covered = kind != null &&
          box.kind != WoBoxKind.object &&
          (kind != 'words' || box.kind == WoBoxKind.text || box.kind == WoBoxKind.hyphen);
      if (covered) {
        // at the baseline of the line (not raised with superscript), with
        // the metrics of the run's size
        final WoFontMetrics m = box.metrics;
        final int thickness = m.unitsToTwips(m.underlineThickness, format.fontSize);
        final int y = placed.y + placed.line.baseline - m.unitsToTwips(m.underlinePosition, format.fontSize);
        final WxColour colour = _colour(format.underlineColor ?? format.color);
        final (String, WxColour, int, int, int, int)? p = pending;
        if (p != null && p.$1 == kind && p.$2 == colour && p.$6 == box.x) {
          // the thickest and lowest line of the group
          pending = (kind, colour, y > p.$3 ? y : p.$3, thickness > p.$4 ? thickness : p.$4, p.$5, box.x + box.width);
        } else {
          flush();
          pending = (kind, colour, y, thickness, box.x, box.x + box.width);
        }
      } else {
        flush();
      }
      if ((format.strike || format.doubleStrike) && box.kind != WoBoxKind.object && box.width > 0) {
        final WoFontMetrics m = box.metrics;
        final int size = m.unitsToTwips(m.strikeoutSize, box.fontSize);
        final int y = placed.y + placed.line.baseline - box.baselineShift - m.unitsToTwips(m.strikeoutPosition, box.fontSize);
        final double x1 = left + _pixels(placed.x + box.x);
        final double x2 = left + _pixels(placed.x + box.x + box.width);
        final WxColour colour = _colour(format.color);
        if (format.doubleStrike) {
          _decorationLine(gc, 'single', colour, x1, x2, top + _pixels(y - size), _pixels(size));
          _decorationLine(gc, 'single', colour, x1, x2, top + _pixels(y + size), _pixels(size));
        } else {
          _decorationLine(gc, 'single', colour, x1, x2, top + _pixels(y), _pixels(size));
        }
      }
    }
    flush();
  }

  // A horizontal line from [x1] to [x2] centred on [y] in the style of an
  // underline (`single`, `double`, `thick`, `dotted`, `dash`, `wave`, …;
  // `…Heavy` thick), at least one pixel thick. Lines are filled
  // rectangles, so that thin lines keep their width at every zoom.
  void _decorationLine(WxGraphicsContext gc, String kind, WxColour colour, double x1, double x2, double y, double thickness) {
    if (x2 <= x1) return;
    final bool heavy = kind == 'thick' || kind.endsWith('Heavy');
    final double t = (heavy ? 2 * thickness : thickness) < 1 ? 1 : (heavy ? 2 * thickness : thickness);
    gc.setBrush(WxBrush(colour));
    void segment(double a, double b, double yy) {
      if (b > x2) b = x2;
      if (b > a) gc.drawRectangle(a, yy - t / 2, b - a, t);
    }

    // dash and gap lengths in multiples of the thickness
    final List<double>? pattern = switch (kind) {
      'dotted' || 'dottedHeavy' => <double>[1, 1],
      'dash' || 'dashedHeavy' => <double>[4, 2],
      'dashLong' || 'dashLongHeavy' => <double>[8, 3],
      'dotDash' || 'dashDotHeavy' => <double>[4, 2, 1, 2],
      'dotDotDash' || 'dashDotDotHeavy' => <double>[4, 2, 1, 2, 1, 2],
      _ => null,
    };
    if (kind == 'double') {
      segment(x1, x2, y - t);
      segment(x1, x2, y + t);
    } else if (kind.startsWith('wav')) {
      final double amplitude = t * 1.5;
      final double step = t * 3;
      final List<WxRealPoint> points = <WxRealPoint>[];
      bool up = true;
      for (double x = x1; x <= x2 + step / 2; x += step) {
        points.add(WxRealPoint(x > x2 ? x2 : x, y + (up ? -amplitude : amplitude) / 2));
        up = !up;
      }
      gc.setPen(WxPen(colour, width: t.round() < 1 ? 1 : t.round()));
      gc.strokeLines(points);
      if (kind == 'wavyDouble') {
        gc.strokeLines(<WxRealPoint>[for (final WxRealPoint p in points) WxRealPoint(p.x, p.y + 2 * t)]);
      }
      gc.setPen(wxTRANSPARENT_PEN);
    } else if (pattern != null) {
      double x = x1;
      int k = 0;
      while (x < x2) {
        final double length = pattern[k % pattern.length] * t;
        if (k.isEven) segment(x, x + length, y);
        x += length;
        k++;
      }
    } else {
      segment(x1, x2, y);
    }
  }

  // The leader of a tab: dots, hyphens or middle dots repeated across it at
  // the advance of that character, or a line for underscore and heavy.
  // The marks are small rectangles rather than text, so that they do not
  // depend on how a port draws the character (fallback fonts).
  void _drawLeader(WxGraphicsContext gc, WoLayoutBox box, double x, double baseline) {
    final double width = _pixels(box.width);
    if (width < 1) return;
    final WoRunFormat format = box.format;
    final WoFontMetrics m = box.metrics;
    final WxColour colour = _colour(format.color);
    double units(int u) => _pixels(m.unitsToTwips(u, box.fontSize));
    if (box.leader == 'underscore' || box.leader == 'heavy') {
      final double t = _pixels(m.unitsToTwips(m.underlineThickness, format.fontSize));
      final double y = baseline + _pixels(-m.unitsToTwips(m.underlinePosition, format.fontSize));
      _decorationLine(gc, box.leader == 'heavy' ? 'thick' : 'single', colour, x, x + width, y, t);
      return;
    }
    final String c = box.leader == 'hyphen' ? '-' : (box.leader == 'middleDot' ? '\u00B7' : '.');
    final double pitch = units(m.widthOf(c));
    if (pitch <= 0) return;
    // a dot of about a tenth of an em, a hyphen a third of an em long
    double dot = units(m.unitsPerEm ~/ 11);
    if (dot < 1) dot = 1;
    final double markWidth = box.leader == 'hyphen' ? pitch * 0.6 : dot;
    final double markY = box.leader == 'dot' ? baseline - dot : baseline - units(m.xHeight ~/ 2) - dot / 2;
    // a little space before the text after the tab, as in Word
    final int count = ((width - pitch / 2) / pitch).floor();
    if (count <= 0) return;
    final double start = x + width - pitch / 2 - count * pitch;
    gc.setBrush(WxBrush(colour));
    for (int k = 0; k < count; k++) {
      final double cx = start + k * pitch + pitch / 2;
      gc.drawRectangle(cx - markWidth / 2, markY, markWidth, dot);
    }
  }

  // A placeholder for a drawing: a grey box with a cross, as large as the
  // drawing; a small frame for objects without a size (symbols, footnote
  // references). Floating drawings are not placed yet.
  void _drawObject(WxGraphicsContext gc, WoLayoutBox box, double x, double baseline) {
    final WoObject? object = box.object;
    if (object != null && object.floating) return;
    final double width = _pixels(box.width);
    final int heightTwips = box.objectHeight > 0
        ? box.objectHeight
        : box.metrics.unitsToTwips(box.metrics.capHeight, box.fontSize);
    final double height = _pixels(heightTwips);
    if (width < 1 || height < 1) return;
    final double y = baseline - height;
    gc.setPen(WxPen(WxColour(0xa0, 0xa0, 0xa0)));
    gc.setBrush(WxBrush(WxColour(0xf0, 0xf0, 0xf0)));
    gc.drawRectangle(x, y, width, height);
    if (box.objectHeight > 0) {
      gc.strokeLine(x, y, x + width, y + height);
      gc.strokeLine(x, y + height, x + width, y);
    }
    gc.setPen(wxTRANSPARENT_PEN);
  }

  // The borders of a table cell, centred on its edges.
  void _drawCellBorders(WxGraphicsContext gc, WoPlacedCell cell, double left, double top) {
    final double x1 = left + _pixels(cell.x);
    final double y1 = top + _pixels(cell.y);
    final double x2 = left + _pixels(cell.x + cell.width);
    final double y2 = top + _pixels(cell.y + cell.height);
    void edge(WoBorder? border, bool horizontal, double at, double from, double to) {
      if (!woBorderVisible(border)) return;
      final WoBorder b = border!;
      // w:sz is in eighths of a point: 2.5 twips
      final double t = _pixels((b.size * 5 + 1) ~/ 2);
      final WxColour colour = _colour(b.color);
      final String kind = switch (b.style) {
        'double' || 'triple' => 'double',
        'dotted' => 'dotted',
        'dashed' || 'dashSmallGap' => 'dash',
        'dotDash' => 'dotDash',
        'dotDotDash' => 'dotDotDash',
        'wave' || 'doubleWave' => 'wave',
        _ => 'single',
      };
      if (horizontal) {
        _decorationLine(gc, kind, colour, from, to, at, t);
      } else {
        _verticalLine(gc, kind, colour, at, from, to, t);
      }
    }

    edge(cell.borders.top, true, y1, x1, x2);
    edge(cell.borders.bottom, true, y2, x1, x2);
    edge(cell.borders.left, false, x1, y1, y2);
    edge(cell.borders.right, false, x2, y1, y2);
  }

  // A vertical border line (single, double or dashed) centred on [x].
  void _verticalLine(WxGraphicsContext gc, String kind, WxColour colour, double x, double y1, double y2, double thickness) {
    final double t = thickness < 1 ? 1 : thickness;
    gc.setBrush(WxBrush(colour));
    if (kind == 'double') {
      gc.drawRectangle(x - 1.5 * t, y1, t, y2 - y1);
      gc.drawRectangle(x + 0.5 * t, y1, t, y2 - y1);
      return;
    }
    final List<double>? pattern = switch (kind) {
      'dotted' => <double>[1, 1],
      'dash' => <double>[4, 2],
      'dotDash' => <double>[4, 2, 1, 2],
      'dotDotDash' => <double>[4, 2, 1, 2, 1, 2],
      _ => null,
    };
    if (pattern == null) {
      gc.drawRectangle(x - t / 2, y1, t, y2 - y1);
      return;
    }
    double y = y1;
    int k = 0;
    while (y < y2) {
      final double length = pattern[k % pattern.length] * t;
      if (k.isEven) gc.drawRectangle(x - t / 2, y, t, (y + length > y2 ? y2 : y + length) - y);
      y += length;
      k++;
    }
  }


  // Draws a text box with its left end at [x]. The ports draw a whole word
  // with the font's kerning and ligatures; where the layout does not do the
  // same (see [_drawnAsLaidOut]), the characters are drawn one by one at
  // the positions of the layout, so that the text looks the same in all
  // ports and never runs into the next word.
  void _drawBox(WxPaintDC dc, WxGraphicsContext gc, WoLayoutBox box, double x, double baseline) {
    final WoRunFormat format = box.format;
    // The size in pixels: half points * 10 twips / 15 twips per pixel
    // (text drawn with a graphics context is not enlarged on touch
    // devices, unlike the text of controls).
    final double size = box.fontSize * 10 * _zoom / _twipsPerPixel;
    final (WxFont font, double ascent) = _font(dc, box.metrics, size, format.bold, format.italic);
    gc.setFont(font, _colour(format.color));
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
    for (final int rune in text.runes) {
      if (format.kerning && previous >= 0) units += m.kerningOf(previous, rune);
      int twips = m.unitsToTwips(units, box.fontSize);
      if (format.scale != 100) twips = (twips * format.scale + 50) ~/ 100;
      twips += format.characterSpacing * index;
      gc.drawText(String.fromCharCode(rune), x + _pixels(twips), top);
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
    for (final int rune in box.text.runes) {
      if (previous >= 0) kerning += m.kerningOf(previous, rune);
      previous = rune;
    }
    return _pixels(m.unitsToTwips(kerning.abs(), box.fontSize)) < 0.5;
  }

  // The font to draw with: the font the layout measured with (e.g.
  // Carlito for Calibri), the generic family as fallback.
  (WxFont, double) _font(WxDC dc, WoFontMetrics metrics, double size, bool bold, bool italic) {
    if ((wxIsLinux() || wxIsMSW()) && wxUsesNative()) {
      // Windows and Linux scale fonts to 96dpi, everyone else to 72dpi
      size /= 1.333;
    }
    final (String, double, bool, bool) key = (metrics.family, size, bold || metrics.bold, italic || metrics.italic);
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
        style: key.$4 ? wxFONTSTYLE_ITALIC : wxFONTSTYLE_NORMAL,
        weight: key.$3 ? wxFONTWEIGHT_BOLD : wxFONTWEIGHT_NORMAL,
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

  static WxColour? _optionalColour(String? rgb) => rgb == null || rgb.length != 6 ? null : _colour(rgb);

  static WxColour _colour(String? rgb) {
    if (rgb == null || rgb.length != 6) return wxBLACK;
    final int? value = int.tryParse(rgb, radix: 16);
    if (value == null) return wxBLACK;
    return WxColour((value >> 16) & 0xff, (value >> 8) & 0xff, value & 0xff);
  }
}
