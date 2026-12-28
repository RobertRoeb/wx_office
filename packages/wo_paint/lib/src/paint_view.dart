// The view of a paint window: the image, and drawing on it with the mouse.

import 'package:wo_image/wo_image.dart';
import 'package:wx_dart/wx_dart.dart';

import 'paint_state.dart';

/// Shows the image of a [WoImageHistory] at 100 % and draws on it: a drag
/// with the left mouse button draws the tool of the [WoPaintState] (shown
/// while dragging, applied as one edit when the button is released).
///
/// With [WoPaintTool.select] a drag selects a part of the image
/// ([selection]). A drag that begins in the selection moves that part, with
/// Ctrl (Command on macOS) a copy of it. What was moved or pasted ([place])
/// stays a piece of its own until something else is done: moving it on shows
/// again what was below, and all of it is one step for undo.
///
/// ```dart
/// final WxPaintView view = WxPaintView(frame, state, onPosition: (WxPoint? pixel) {});
/// view.setHistory(WoImageHistory(WoImage(800, 600)));
/// ```
class WxPaintView extends WxScrolledWindow {
  /// Creates the view; [onPosition] gets the pixel under the mouse, or
  /// null when the mouse is not over the image.
  /// [onSelection] is called when [selection] has changed.
  WxPaintView(WxWindow parent, this.state, {required this.onPosition, required this.onSelection})
      : super(parent, -1, style: wxBORDER_NONE | wxWANTS_CHARS) {
    setScrollRate(_scrollStep, _scrollStep);
    setBackgroundColour(WxColour(160, 160, 160));
    setCursor(WxCursor(wxCURSOR_CROSS));
    bindPaintEvent(_onPaint);
    bindLeftDownEvent(_onLeftDown);
    bindLeftUpEvent(_onLeftUp);
    bindMotionEvent(_onMotion);
  }

  /// The tool, colour and width used for drawing.
  final WoPaintState state;

  /// Called with the pixel under the mouse, or null.
  final void Function(WxPoint? pixel) onPosition;

  /// Called when [selection] has changed.
  final void Function() onSelection;

  // the grey border around the image
  static const int _margin = 16;
  static const int _scrollStep = 16;

  WoImageHistory? _history;

  // The bitmap of the image. In wxDart Flutter a new bitmap is ready a
  // little later: until then the last one that is ready is shown.
  WxBitmap? _shown;
  WxBitmap? _pending;

  // the drag: where the button was pressed and where the mouse is now, in
  // pixels of the image
  WxPoint? _from;
  WxPoint? _to;

  /// Shows the image of [history] and draws on it.
  void setHistory(WoImageHistory history) {
    _history?.removeListener(_onImageChanged);
    _history = history;
    history.addListener(_onImageChanged);
    _shown = null;
    _sized = null;
    _updateSize();
    _setSelection(null);
    _makeBitmap();
    refresh();
  }

  void _onImageChanged(WoImageRect changed) {
    if (changed.isEmpty) {
      return;
    }
    if (_updateSize()) _shown = null;
    _makeBitmap();
    // undo and drawing end the moving
    if (!_placing && _piece != null) _setSelection(null);
    if (_selection != null && _piece == null && _clipped(_selection!) != _selection) _setSelection(null);
    refresh();
  }

  // the size of the image shown; cropping and pasting change it
  (int, int)? _sized;

  bool _updateSize() {
    final WoImage image = _history!.image;
    if (_sized == (image.width, image.height)) return false;
    _sized = (image.width, image.height);
    setVirtualSize(WxSize(image.width + 2 * _margin, image.height + 2 * _margin));
    return true;
  }

  // ---- Selection ----

  WoImageRect? _selection;

  // what was pasted or moved last, while it can be moved on: the last step of
  // the history
  WoPlaceImage? _piece;
  bool _placing = false;

  /// The selected part of the image, null if there is none. A piece that was
  /// moved may reach beyond the image.
  WoImageRect? get selection => _selection;

  /// Selects [rect], as far as it is in the image; null selects nothing.
  void select(WoImageRect? rect) => _setSelection(rect == null ? null : _clipped(rect));

  WoImageRect? _clipped(WoImageRect rect) {
    final WoImage? image = _history?.image;
    final WoImageRect? part = image == null ? null : rect.intersect(image.bounds);
    return part == null || part.isEmpty ? null : part;
  }

  void _setSelection(WoImageRect? rect, {WoPlaceImage? piece}) {
    _piece = piece;
    if (rect == _selection) return;
    _selection = rect;
    refresh();
    onSelection();
  }

  /// The pixels of the selected part, null if nothing is selected.
  WoImage? get selectedImage {
    final WoImageRect? part = _selection;
    if (part == null) return null;
    return _piece?.part ?? _history!.image.copyRect(part);
  }

  /// The colour of a place from which something was taken: transparent if
  /// the image has transparent pixels, else white.
  WoColour get background =>
      _history!.image.hasTransparency ? const WoColour(0, 0, 0, alpha: 0) : WoColour.white;

  /// Pastes [image] at the top left corner of what is visible, as the
  /// selected piece; an image that is too small for it is enlarged.
  void place(WoImage image) {
    final WoImage target = _history!.image;
    final WxPoint start = getViewStartPixels();
    int at(int visible, int size, int room) => (visible - _margin).clamp(0, room > size ? room - size : 0);
    _place(WoPlaceImage(image, at(start.x, image.width, target.width), at(start.y, image.height, target.height),
        size: (width: image.width, height: image.height), background: background));
  }

  void _place(WoPlaceImage piece) {
    final WoImageHistory history = _history!;
    _placing = true;
    try {
      _piece == null ? history.apply(piece) : history.replaceLast(piece);
    } finally {
      _placing = false;
    }
    _setSelection(piece.rect, piece: piece);
  }

  /// Moves the selected part, or with [copy] a copy of it, so that its top
  /// left corner is at ([x], [y]).
  void moveSelection(int x, int y, {bool copy = false}) {
    final WoImageRect? part = _selection;
    if (part == null || part.left == x && part.top == y) return;
    final WoPlaceImage? piece = _piece;
    if (piece != null && !copy) {
      _place(piece.movedTo(x, y));
      return;
    }
    final WoPlaceImage moved =
        WoPlaceImage(selectedImage!, x, y, clear: copy ? null : part, background: background);
    _piece = null;
    _place(moved);
  }

  /// Deletes the selected part; [background] is left. Of a piece that was
  /// moved, what was below comes back.
  void deleteSelection() {
    final WoImageHistory history = _history!;
    final WoImageRect? part = _selection;
    final WoPlaceImage? piece = _piece;
    if (part == null) return;
    _setSelection(null);
    final WoImageRect? from = piece?.clear;
    if (piece == null) {
      history.apply(WoClearRect(part, background));
    } else if (from == null) {
      history.undo();
    } else {
      history.replaceLast(WoClearRect(from, piece.background));
    }
  }

  /// Leaves only the selected part of the image.
  void crop() {
    final WoImageRect? part = _selection;
    if (part == null) return;
    _setSelection(null);
    _history!.apply(WoCropImage(part));
    scroll(0, 0);
  }

  // The frame of the selection: black and white dashes, visible on every
  // colour.
  void _drawFrame(WxDC dc, WoImageRect rect) {
    final int left = rect.left + _margin - 1;
    final int top = rect.top + _margin - 1;
    final int right = rect.right + _margin;
    final int bottom = rect.bottom + _margin;
    dc.setBrush(wxTRANSPARENT_BRUSH);
    dc.setPen(wxWHITE_PEN);
    dc.drawRectangle(left, top, right - left + 1, bottom - top + 1);
    dc.setPen(wxBLACK_PEN);
    for (int x = left; x <= right; x += 8) {
      final int end = x + 4 > right ? right + 1 : x + 4;
      dc.drawLine(x, top, end, top);
      dc.drawLine(x, bottom, end, bottom);
    }
    for (int y = top; y <= bottom; y += 8) {
      final int end = y + 4 > bottom ? bottom + 1 : y + 4;
      dc.drawLine(left, y, left, end);
      dc.drawLine(right, y, right, end);
    }
  }

  void _makeBitmap() {
    final WoImage? image = _history?.image;
    if (image == null) {
      return;
    }
    final WxBitmap bitmap = WxBitmap.fromImage(WxImage.fromRGBA(image.width, image.height, image.pixels));
    if (bitmap.isOk()) {
      _shown = bitmap;
      _pending = null;
    } else {
      _pending = bitmap;
    }
  }

  // ---- Drawing ----

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    doPrepareDC(dc);
    final WxBitmap? pending = _pending;
    if (pending != null && pending.isOk()) {
      _shown = pending;
      _pending = null;
    }
    final WxBitmap? shown = _shown;
    if (shown != null) {
      dc.drawBitmap(shown, _margin, _margin);
    }
    // not ready yet: drawn when it is (wxDart Flutter repaints the window
    // then)
    final WxBitmap? waiting = _pending;
    if (waiting != null) {
      dc.drawBitmap(waiting, _margin, _margin);
    }
    _drawPreview(dc);
    final WoImageRect? frame = _selecting ?? _selection;
    if (frame != null) _drawFrame(dc, frame);
  }

  // what the drag would draw, as the edit will draw it (lines with the
  // pen of the device context: the edit draws them with a square brush)
  void _drawPreview(WxDC dc) {
    final WxPoint? from = _from;
    final WxPoint? to = _to;
    if (from == null || to == null) {
      return;
    }
    final WoColour colour = state.woColour;
    final WxColour wxColour = WxColour(colour.red, colour.green, colour.blue);
    switch (state.tool) {
      case WoPaintTool.select:
        break;
      case WoPaintTool.line:
        dc.setPen(WxPen(wxColour, width: state.width, capStyle: wxCAP_PROJECTING));
        dc.drawLine(from.x + _margin, from.y + _margin, to.x + _margin, to.y + _margin);
      case WoPaintTool.rectangle:
      case WoPaintTool.filledRectangle:
        dc.setPen(wxTRANSPARENT_PEN);
        dc.setBrush(WxBrush(wxColour));
        final WoImageRect r = WoImageRect.fromCorners(from.x, from.y, to.x, to.y);
        final int x = r.left + _margin;
        final int y = r.top + _margin;
        if (state.tool == WoPaintTool.filledRectangle) {
          dc.drawRectangle(x, y, r.width, r.height);
          return;
        }
        final int w = state.width;
        dc.drawRectangle(x, y, r.width, w);
        dc.drawRectangle(x, y + r.height - w, r.width, w);
        dc.drawRectangle(x, y, w, r.height);
        dc.drawRectangle(x + r.width - w, y, w, r.height);
    }
  }

  // ---- Mouse ----

  WxPoint _pixelAt(WxMouseEvent event) {
    final WxPoint position = event.getPosition();
    final WxPoint start = getViewStartPixels();
    return WxPoint(position.x + start.x - _margin, position.y + start.y - _margin);
  }

  void _onLeftDown(WxMouseEvent event) {
    setFocus();
    if (_history == null) {
      return;
    }
    final WxPoint pixel = _pixelAt(event);
    if (state.tool == WoPaintTool.select) {
      final WoImageRect? part = _selection;
      if (part != null && _isIn(part, pixel)) {
        _movedFrom = part;
        _copies = event.cmdDown();
      } else {
        _setSelection(null);
      }
    }
    _from = pixel;
    _to = pixel;
    captureMouse();
    refresh();
  }

  // a drag that moves the selection: where it was; [_copies] until the copy
  // is there
  WoImageRect? _movedFrom;
  bool _copies = false;

  static bool _isIn(WoImageRect rect, WxPoint p) =>
      p.x >= rect.left && p.y >= rect.top && p.x < rect.right && p.y < rect.bottom;

  // the part that the drag selects
  WoImageRect? get _selecting {
    final WxPoint? from = _from;
    final WxPoint? to = _to;
    if (from == null || to == null || _movedFrom != null || state.tool != WoPaintTool.select) return null;
    if (from.x == to.x && from.y == to.y) return null;
    return _clipped(WoImageRect.fromCorners(from.x, from.y, to.x, to.y));
  }

  void _moveTo(WxPoint pixel) {
    final WoImageRect start = _movedFrom!;
    final int x = start.left + pixel.x - _from!.x;
    final int y = start.top + pixel.y - _from!.y;
    if (_copies && x == start.left && y == start.top) return;
    moveSelection(x, y, copy: _copies);
    _copies = false;
  }

  static final WxCursor _cross = WxCursor(wxCURSOR_CROSS);
  static final WxCursor _sizing = WxCursor(wxCURSOR_SIZING);
  bool _overSelection = false;

  // over the selection the cursor shows that it can be moved
  void _updateCursor(WxPoint pixel) {
    final WoImageRect? part = _selection;
    final bool over = _movedFrom != null ||
        _from == null && state.tool == WoPaintTool.select && part != null && _isIn(part, pixel);
    if (over == _overSelection) return;
    _overSelection = over;
    setCursor(over ? _sizing : _cross);
  }

  void _onMotion(WxMouseEvent event) {
    final WxPoint pixel = _pixelAt(event);
    _updateCursor(pixel);
    final WoImage? image = _history?.image;
    onPosition(image != null && image.contains(pixel.x, pixel.y) ? pixel : null);
    if (_from != null) {
      _to = pixel;
      if (_movedFrom != null) _moveTo(pixel);
      refresh();
    }
  }

  void _onLeftUp(WxMouseEvent event) {
    final WxPoint? from = _from;
    final WoImageHistory? history = _history;
    if (hasCapture()) releaseMouse();
    final WxPoint to = _pixelAt(event);
    if (from != null && state.tool == WoPaintTool.select) {
      _to = to;
      if (_movedFrom != null) {
        _moveTo(to);
      } else {
        _setSelection(_selecting);
      }
      _movedFrom = null;
      _from = null;
      _to = null;
      _updateCursor(to);
      refresh();
      return;
    }
    _from = null;
    _to = null;
    if (from == null || history == null) {
      return;
    }
    final WoColour colour = state.woColour;
    final WoImageEdit edit = switch (state.tool) {
      WoPaintTool.select => throw StateError('draws nothing'),
      WoPaintTool.line => WoDrawLine(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.rectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.filledRectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, fill: colour),
    };
    history.apply(edit);
    // the preview goes also when the edit changed nothing
    refresh();
  }
}
