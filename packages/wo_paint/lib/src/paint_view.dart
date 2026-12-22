// The view of a paint window: the image, and drawing on it with the mouse.

import 'package:wo_image/wo_image.dart';
import 'package:wx_dart/wx_dart.dart';

import 'paint_state.dart';

/// Shows the image of a [WoImageHistory] at 100 % and draws on it: a drag
/// with the left mouse button draws the tool of the [WoPaintState] (shown
/// while dragging, applied as one edit when the button is released).
///
/// ```dart
/// final WxPaintView view = WxPaintView(frame, state, onPosition: (WxPoint? pixel) {});
/// view.setHistory(WoImageHistory(WoImage(800, 600)));
/// ```
class WxPaintView extends WxScrolledWindow {
  /// Creates the view; [onPosition] gets the pixel under the mouse, or
  /// null when the mouse is not over the image.
  WxPaintView(WxWindow parent, this.state, {required this.onPosition})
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
    final WoImage image = history.image;
    setVirtualSize(WxSize(image.width + 2 * _margin, image.height + 2 * _margin));
    _shown = null;
    _makeBitmap();
    refresh();
  }

  void _onImageChanged(WoImageRect changed) {
    if (changed.isEmpty) {
      return;
    }
    _makeBitmap();
    refresh();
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
    _from = pixel;
    _to = pixel;
    captureMouse();
    refresh();
  }

  void _onMotion(WxMouseEvent event) {
    final WxPoint pixel = _pixelAt(event);
    final WoImage? image = _history?.image;
    onPosition(image != null && image.contains(pixel.x, pixel.y) ? pixel : null);
    if (_from != null) {
      _to = pixel;
      refresh();
    }
  }

  void _onLeftUp(WxMouseEvent event) {
    final WxPoint? from = _from;
    final WoImageHistory? history = _history;
    if (hasCapture()) releaseMouse();
    _from = null;
    _to = null;
    if (from == null || history == null) {
      return;
    }
    final WxPoint to = _pixelAt(event);
    final WoColour colour = state.woColour;
    final WoImageEdit edit = switch (state.tool) {
      WoPaintTool.line => WoDrawLine(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.rectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.filledRectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, fill: colour),
    };
    history.apply(edit);
    // the preview goes also when the edit changed nothing
    refresh();
  }
}
