// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The view of a paint window: the image, and drawing on it with the mouse.

import 'dart:async';

import 'package:wo_image/wo_image.dart';
import 'package:wx_dart/wx_dart.dart';

import 'paint_state.dart';

/// Shows the image of a [WoImageHistory] at 100 % and draws on it: a drag
/// with the left mouse button draws the tool of the [WoPaintState] (shown
/// while dragging, applied as one edit when the button is released).
///
/// Pencil and eraser change the image while the mouse moves, as a preview of
/// its history: it is one edit, too, when the button is released. Where the
/// image is transparent, a chequered ground is seen.
///
/// With [WoPaintTool.select] a drag selects a part of the image
/// ([selection]), with [WoPaintTool.lasso] what the way of the mouse encloses
/// ([selectionMask]), and with [WoPaintTool.wand] a click the area of nearly the
/// same colour ([selectSimilar]). A drag that begins in the selection moves that part, with
/// Ctrl (Command on macOS) a copy of it. What was moved or pasted ([place])
/// stays a piece of its own until something else is done: moving it on shows
/// again what was below, and all of it is one step for undo.
///
/// Such a piece has a bitmap of its own, drawn above the bitmap of the image
/// without it. While it is dragged neither of them is made again, and the
/// image itself changes when the button is released.
///
/// While a filter is set ([showFilter]) the visible part shows its result, in a
/// bitmap above the others. The image does not change before [applyFilter]:
/// what is saved meanwhile has no preview in it. Nothing is drawn then.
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
    // the second of two quick clicks; a browser sends it after both of them
    if (!wxIsWeb()) bindLeftDClickEvent(_onLeftDown);
    bindLeaveWindowEvent((_) => _showEraser(null));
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

  // What is drawn. In wxDart Flutter a new bitmap is ready a little later:
  // until then the last one that is ready is shown.
  _Picture? _shown;
  _Picture? _pending;

  // the drag: where the button was pressed and where the mouse is now, in
  // pixels of the image
  WxPoint? _from;
  WxPoint? _to;

  // the way of the pencil or the eraser while the button is down
  List<({int x, int y})>? _stroke;

  // the way of the lasso while the button is down
  List<({int x, int y})>? _lasso;

  /// Shows the image of [history] and draws on it.
  void setHistory(WoImageHistory history) {
    _history?.removeListener(_onImageChanged);
    _stroke = null;
    _history = history;
    history.addListener(_onImageChanged);
    _shown = null;
    _pending = null;
    _sized = null;
    _forgetFilter();
    _updateSize();
    _dropDrag();
    _setSelection(null);
    _makeBitmap();
    refresh();
  }

  void _onImageChanged(WoImageRect changed) {
    if (!changed.isEmpty) {
      _computeFilterSoon();
      _similarTo = null;
    }
    if (_placing) {
      // drawn above the bitmap; only the size may be new
      _updateSize();
      return;
    }
    // the piece was undone, also one outside the image
    final bool pieceGone = _piece != null && !identical(_history!.lastEdit, _piece);
    if (changed.isEmpty && !pieceGone) {
      return;
    }
    // undo and drawing end the moving
    final bool moving = _piece != null || _dragged != null;
    if (_movedFrom != null) _dropDrag();
    final bool resized = _updateSize();
    if (resized) {
      _shown = null;
      _makeBitmap();
    } else {
      _updateBitmap(changed);
    }
    if (moving) _setSelection(null);
    if (_selection != null && _clipped(_selection!) != _selection) _setSelection(null);
    if (resized || moving) {
      refresh();
    } else {
      _refreshPixels(changed);
    }
  }

  // ---- Filters ----

  WoImageFilter? _filter;

  // its result, and the next one until its bitmap is ready (see [_shown])
  _FilterPart? _filtered;
  _FilterPart? _nextFiltered;
  Timer? _filterTimer;

  /// What a filter changes: the selected part, as far as it is in the image,
  /// else all of it.
  WoImageRect get filterArea {
    final WoImageRect all = _history!.image.bounds;
    return _selection?.intersect(all) ?? all;
  }

  /// Shows what [filter] would do, without changing the image; null shows the
  /// image again. It follows the selection and the changes of the image.
  void showFilter(WoImageFilter? filter) {
    if (filter == null) {
      _forgetFilter();
      refresh();
      return;
    }
    if (_filter == null) _finishDrag();
    _filter = filter;
    _computeFilter();
  }

  /// Applies [filter] to [filterArea], which stays selected. A piece that was
  /// moved is a part of the image from then on.
  void applyFilter(WoImageFilter filter) {
    _finishDrag();
    final WoImageRect area = filterArea;
    final WoImageMask? mask = _mask;
    final WoImageRect? part = _selection;
    if (mask != null) {
      selectMask(mask);
    } else {
      _setSelection(part == null ? null : _clipped(part));
    }
    // (nothing of the selected part is in the image)
    if (part != null && _selection == null) return;
    _history!.apply(WoFilterImage(filter, area, mask: mask));
  }

  void _forgetFilter() {
    _filterTimer?.cancel();
    _filterTimer = null;
    _filter = null;
    _filtered = null;
    _nextFiltered = null;
  }

  // The visible pixels of the image.
  WoImageRect get _visible {
    final WxPoint start = getViewStartPixels();
    final WxSize size = getClientSize();
    return WoImageRect(start.x - _margin, start.y - _margin, size.x, size.y).intersect(_history!.image.bounds);
  }

  void _computeFilter() {
    final WoImageFilter? filter = _filter;
    if (filter == null) return;
    final WoImageRect area = filterArea;
    final WoImageRect part = _visible.intersect(area);
    if (part.isEmpty) {
      _filtered = null;
      _nextFiltered = null;
    } else {
      final WoImage result = filter.filtered(_history!.image, part, area);
      final _FilterPart next = _FilterPart(area, _mask, part, _bitmapOf(_mask?.cutOut(result, part) ?? result));
      if (next.bitmap.isOk()) {
        _filtered = next;
        _nextFiltered = null;
      } else {
        _nextFiltered = next;
      }
    }
    refresh();
  }

  // After the events that are there now: the view was scrolled, the image or
  // the selection has changed.
  void _computeFilterSoon() {
    if (_filter == null) return;
    _filterTimer ??= Timer(const Duration(milliseconds: 30), () {
      _filterTimer = null;
      _computeFilter();
    });
  }

  void _drawFilter(WxDC dc) {
    if (_filter == null) return;
    final WoImageRect area = filterArea;
    final WoImageRect visible = _visible.intersect(area);
    final _FilterPart? newest = _nextFiltered ?? _filtered;
    if (!visible.isEmpty &&
        (newest == null ||
            newest.area != area ||
            !_isSameMask(newest.mask, _mask) ||
            newest.part.union(visible) != newest.part)) {
      _computeFilterSoon();
    }
    final _FilterPart? next = _nextFiltered;
    if (next != null && next.bitmap.isOk()) {
      _filtered = next;
      _nextFiltered = null;
    }
    final _FilterPart? shown = _filtered;
    if (shown != null) {
      // (with a mask the ground is in the bitmap)
      if (shown.mask == null) _fillGround(dc, shown.part, const WoColour(0, 0, 0, alpha: 0));
      _clip(dc, shown.part);
      dc.drawBitmap(shown.bitmap, shown.part.left + _margin, shown.part.top + _margin);
      dc.destroyClippingRegion();
    }
    // (not ready: wxDart Flutter repaints the window when it is)
    final _FilterPart? waiting = _nextFiltered;
    if (waiting != null) dc.drawBitmap(waiting.bitmap, waiting.part.left + _margin, waiting.part.top + _margin);
  }

  @override
  void dispose() {
    _filterTimer?.cancel();
    super.dispose();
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

  // its shape if it is no rectangle: then [_selection] is the one around it
  WoImageMask? _mask;

  // what was pasted or moved last, while it can be moved on: the last step of
  // the history
  WoPlaceImage? _piece;
  bool _placing = false;

  // what is dragged, where it is now: not in the image yet
  WoPlaceImage? _dragged;

  /// The selected part of the image, null if there is none; the rectangle
  /// around it if it has another shape ([selectionMask]). A piece that was
  /// moved may reach beyond the image.
  WoImageRect? get selection => _selection;

  /// The shape of the selected part, null if it is a rectangle.
  WoImageMask? get selectionMask => _mask;

  /// Selects [rect], as far as it is in the image; null selects nothing.
  void select(WoImageRect? rect) {
    _finishDrag();
    _setSelection(rect == null ? null : _clipped(rect));
  }

  /// Selects the pixels of [mask] that are in the image.
  void selectMask(WoImageMask mask) {
    _finishDrag();
    final WoImage? image = _history?.image;
    final WoImageMask? part = image == null ? null : mask.clippedTo(image.bounds);
    _setSelection(part?.rect, mask: part);
  }

  // the pixel that was clicked for the selection there is now, and the
  // tolerance used; null if it was made in another way
  ({int x, int y, int tolerance})? _similarTo;

  /// Selects the area around the pixel ([x], [y]) with nearly the same colour,
  /// as [WoPaintState.tolerance] says; nothing if it is not in the image.
  void selectSimilar(int x, int y) {
    _finishDrag();
    final int tolerance = state.tolerance;
    final WoImageMask? mask = WoImageMask.similarTo(_history!.image, x, y, tolerance: tolerance);
    _setSelection(mask?.rect, mask: mask);
    if (mask != null) _similarTo = (x: x, y: y, tolerance: tolerance);
  }

  /// Selects anew from the pixel clicked last if the tolerance has changed and
  /// nothing else was done since.
  void updateTolerance() {
    final ({int x, int y, int tolerance})? last = _similarTo;
    if (last != null && last.tolerance != state.tolerance) selectSimilar(last.x, last.y);
  }

  static bool _isSameMask(WoImageMask? a, WoImageMask? b) =>
      a == null || b == null ? a == b : a.rect == b.rect && a.hasShapeOf(b);

  WoImageRect? _clipped(WoImageRect rect) {
    final WoImage? image = _history?.image;
    final WoImageRect? part = image == null ? null : rect.intersect(image.bounds);
    return part == null || part.isEmpty ? null : part;
  }

  void _setSelection(WoImageRect? rect, {WoImageMask? mask, WoPlaceImage? piece}) {
    _piece = piece;
    _similarTo = null;
    if (rect == _selection && _isSameMask(mask, _mask)) return;
    _selection = rect;
    _mask = mask;
    refresh();
    onSelection();
  }

  /// The pixels of the selected part, null if nothing is selected. Around a
  /// part of another shape than a rectangle they are transparent.
  WoImage? get selectedImage {
    final WoImageRect? part = _selection;
    if (part == null) return null;
    final WoImage image = _history!.image;
    return (_dragged ?? _piece)?.part ?? _mask?.copyFrom(image) ?? image.copyRect(part);
  }

  /// The colour of a place from which something was taken.
  WoColour get background => state.woBackground;

  /// Pastes [image] at the top left corner of what is visible, as the
  /// selected piece; an image that is too small for it is enlarged.
  void place(WoImage image) {
    _finishDrag();
    // (a new piece, whatever was moved before)
    _piece = null;
    _mask = null;
    final WoImage target = _history!.image;
    final WxPoint start = getViewStartPixels();
    int at(int visible, int size, int room) => (visible - _margin).clamp(0, room > size ? room - size : 0);
    _place(WoPlaceImage(image, at(start.x, image.width, target.width), at(start.y, image.height, target.height),
        size: (width: image.width, height: image.height), background: background));
  }

  // Puts [piece] into the image: a new piece, or the last one at another
  // place.
  void _place(WoPlaceImage piece) {
    final WoImageHistory history = _history!;
    // (a dragged piece is shown already)
    if (_piece == null && _dragged == null) _lift();
    _dragged = null;
    _placing = true;
    try {
      _piece == null ? history.apply(piece) : history.replaceLast(piece);
    } finally {
      _placing = false;
    }
    _show(piece);
    // a copy outside the image is no step
    final bool isPlaced = identical(history.lastEdit, piece);
    isPlaced
        ? _setSelection(piece.rect, mask: _mask?.movedTo(piece.x, piece.y), piece: piece)
        : _setSelection(null);
  }

  // Before a new piece: the bitmap has to show the image as it is now, with
  // the last piece in it.
  void _lift() {
    if ((_pending ?? _shown)?.piece != null) _updateBitmap(const WoImageRect(0, 0, 0, 0));
  }

  // Shows [piece] above the bitmap of the image.
  void _show(WoPlaceImage piece) {
    final _Picture? picture = _pending ?? _shown;
    if (picture == null) return;
    final WoPlaceImage? before = picture.piece;
    if (picture.pieceBitmap == null || !identical(before?.part, piece.part)) {
      picture.pieceBitmap = _bitmapOf(piece.part);
      picture.clearedBitmap = _clearedBitmapOf(piece);
    }
    picture.piece = piece;
    if (before == null || _pending != null) {
      refresh();
    } else {
      _refreshPixels(before.rect.union(piece.rect));
    }
  }

  // What is left where [piece] was, if that is no rectangle.
  static WxBitmap? _clearedBitmapOf(WoPlaceImage piece) {
    final WoImageMask? mask = piece.clearMask;
    return mask == null ? null : _bitmapOf(mask.filled(piece.background));
  }

  // Repaints [rect] and the frame of the selection around it.
  void _refreshPixels(WoImageRect rect) {
    final WxPoint start = getViewStartPixels();
    refreshRect(WxRect(
        rect.left + _margin - start.x - 2, rect.top + _margin - start.y - 2, rect.width + 4, rect.height + 4));
  }

  // The selected part, or with [copy] a copy of it, as a new piece where it is.
  WoPlaceImage _pickUp(WoImageRect part, {required bool copy}) =>
      WoPlaceImage(selectedImage!, part.left, part.top,
          clear: copy ? null : part, clearMask: copy ? null : _mask, background: background);

  /// Moves the selected part, or with [copy] a copy of it, so that its top
  /// left corner is at ([x], [y]).
  void moveSelection(int x, int y, {bool copy = false}) {
    _finishDrag();
    final WoImageRect? part = _selection;
    if (part == null || part.left == x && part.top == y) return;
    final WoPlaceImage? piece = _piece;
    if (piece != null && !copy) {
      _place(piece.movedTo(x, y));
      return;
    }
    final WoPlaceImage moved = _pickUp(part, copy: copy).movedTo(x, y);
    _piece = null;
    _place(moved);
  }

  /// Deletes the selected part; [background] is left. Of a piece that was
  /// moved, what was below comes back.
  void deleteSelection() {
    _finishDrag();
    final WoImageHistory history = _history!;
    final WoImageRect? part = _selection;
    final WoImageMask? mask = _mask;
    final WoPlaceImage? piece = _piece;
    if (part == null) return;
    _setSelection(null);
    final WoImageRect? from = piece?.clear;
    if (piece == null) {
      history.apply(WoClearRect(part, background, mask: mask));
    } else if (from == null) {
      history.undo();
    } else {
      history.replaceLast(WoClearRect(from, piece.background, mask: piece.clearMask));
    }
  }

  /// Leaves only the selected part of the image; of a part of another shape
  /// the rectangle around it, with all its pixels.
  void crop() {
    _finishDrag();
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

  // the line around [_mask], made for the shape of [_outlined]
  WxBitmap? _outline;
  WoImageMask? _outlined;

  // The frame of the selection, or the line around its shape.
  void _drawSelection(WxDC dc) {
    final WoImageRect? frame = _selecting ?? _selection;
    if (frame == null) return;
    final WoImageMask? mask = _mask;
    if (mask == null) {
      _outline = null;
      _outlined = null;
      _drawFrame(dc, frame);
      return;
    }
    final WoImageMask? last = _outlined;
    if (last == null || !last.hasShapeOf(mask)) {
      _outlined = mask;
      _outline = _bitmapOf(mask.outline());
    }
    dc.drawBitmap(_outline!, frame.left + _margin - 1, frame.top + _margin - 1);
  }

  // The way of the lasso, closed as it would be now: black in white, seen on
  // every colour.
  void _drawLasso(WxDC dc) {
    final List<({int x, int y})>? lasso = _lasso;
    if (lasso == null || lasso.length < 2) return;
    final List<WxPoint> points = <WxPoint>[
      for (final ({int x, int y}) p in lasso) WxPoint(p.x + _margin, p.y + _margin),
      WxPoint(lasso.first.x + _margin, lasso.first.y + _margin),
    ];
    dc.setPen(WxPen(wxWHITE, width: 3));
    dc.drawLines(points);
    dc.setPen(wxBLACK_PEN);
    dc.drawLines(points);
  }

  static WxBitmap _bitmapOf(WoImage image) => WxBitmap.fromRGBA(image.width, image.height, image.pixels);

  // Writes [changed] of the image into its bitmap, and the places of the piece
  // that was drawn above it: the bitmap shows the image without the piece.
  void _updateBitmap(WoImageRect changed) {
    final WoImage image = _history!.image;
    final _Picture? picture = _pending ?? _shown;
    WoImageRect rect = changed;
    final WoPlaceImage? piece = picture?.piece;
    if (piece != null) {
      rect = rect.union(piece.rect);
      final WoImageRect? clear = piece.clear;
      if (clear != null) rect = rect.union(clear);
    }
    rect = rect.intersect(image.bounds);
    if (picture == null || rect == image.bounds) {
      _makeBitmap();
      return;
    }
    picture.piece = null;
    picture.pieceBitmap = null;
    picture.clearedBitmap = null;
    if (rect.isEmpty) return;
    picture.bitmap
        .updateRGBA(WxRect(rect.left, rect.top, rect.width, rect.height), image.copyRect(rect).pixels);
  }

  void _makeBitmap() {
    final WoImage? image = _history?.image;
    if (image == null) {
      return;
    }
    final _Picture picture = _Picture(_bitmapOf(image));
    if (picture.bitmap.isOk()) {
      _shown = picture;
      _pending = null;
    } else {
      _pending = picture;
    }
  }

  // ---- Drawing ----

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    doPrepareDC(dc);
    final _Picture? pending = _pending;
    if (pending != null && pending.bitmap.isOk()) {
      _shown = pending;
      _pending = null;
    }
    final _Picture? shown = _shown;
    if (shown != null) _drawPicture(dc, shown);
    // not ready yet: drawn when it is (wxDart Flutter repaints the window
    // then)
    final _Picture? waiting = _pending;
    if (waiting != null) {
      dc.drawBitmap(waiting.bitmap, _margin, _margin);
    }
    _drawFilter(dc);
    _drawPreview(dc);
    _drawSelection(dc);
    _drawLasso(dc);
    final WxPoint? eraser = _eraserAt;
    if (eraser != null && state.tool == WoPaintTool.eraser) _drawFrame(dc, _brushAt(eraser));
  }

  // where the eraser is, while the mouse is over the view
  WxPoint? _eraserAt;

  // The pixels that the brush covers at [p], as WoDrawLine draws them.
  WoImageRect _brushAt(WxPoint p) {
    final int size = state.width;
    final int before = (size - 1) ~/ 2;
    return WoImageRect(p.x - before, p.y - before, size, size);
  }

  // Shows the size of the eraser at [pixel]; null hides it. (A finger is not
  // over the view before it erases.)
  void _showEraser(WxPoint? pixel) {
    final WxPoint? now = state.tool == WoPaintTool.eraser && !wxTheApp.isTouch() ? pixel : null;
    final WxPoint? before = _eraserAt;
    if (now == before) return;
    _eraserAt = now;
    if (before != null) _refreshPixels(_brushAt(before));
    if (now != null) _refreshPixels(_brushAt(now));
  }

  // Draws only what has to be repainted: with a clipping region a large
  // bitmap costs no more than a small one.
  void _drawPicture(WxDC dc, _Picture picture) {
    final (int width, int height) = _sized!;
    final WoImageRect all = WoImageRect(0, 0, width, height);
    _clip(dc, all);
    final WoPlaceImage? piece = picture.piece;
    _fillGround(dc, all, piece?.size == null ? const WoColour(0, 0, 0, alpha: 0) : piece!.background);
    dc.drawBitmap(picture.bitmap, _margin, _margin);
    final WxBitmap? bitmap = picture.pieceBitmap;
    if (piece != null && bitmap != null) {
      // (until its bitmap is ready the piece is seen where it was)
      final WoImageRect? clear = piece.clear;
      final WxBitmap? cleared = picture.clearedBitmap;
      if (clear != null && cleared != null) {
        if (bitmap.isOk() || !cleared.isOk()) dc.drawBitmap(cleared, clear.left + _margin, clear.top + _margin);
      } else if (clear != null && bitmap.isOk()) {
        _fillGround(dc, clear, piece.background);
      }
      dc.drawBitmap(bitmap, piece.x + _margin, piece.y + _margin);
    }
    dc.destroyClippingRegion();
  }

  // Draws only in [rect] of the image, and only what has to be repainted;
  // returns that in pixels of the image.
  WoImageRect _clip(WxDC dc, WoImageRect rect) {
    final (int width, int height) = _sized!;
    final WxRect update = getUpdateClientRect();
    final WxPoint start = getViewStartPixels();
    final WoImageRect visible = WoImageRect(
            update.x + start.x - _margin, update.y + start.y - _margin, update.width, update.height)
        .intersect(rect)
        .intersect(WoImageRect(0, 0, width, height));
    dc.destroyClippingRegion();
    dc.setClippingRegion(visible.left + _margin, visible.top + _margin, visible.width, visible.height);
    return visible;
  }

  // What is transparent shows a chequered ground.
  void _fillGround(WxDC dc, WoImageRect rect, WoColour colour) {
    if (colour.alpha != 0) {
      dc.setPen(wxTRANSPARENT_PEN);
      dc.setBrush(WxBrush(WxColour(colour.red, colour.green, colour.blue)));
      dc.drawRectangle(rect.left + _margin, rect.top + _margin, rect.width, rect.height);
      return;
    }
    final WoImageRect visible = _clip(dc, rect);
    if (!visible.isEmpty) {
      for (int y = visible.top ~/ _tileSize * _tileSize; y < visible.bottom; y += _tileSize) {
        for (int x = visible.left ~/ _tileSize * _tileSize; x < visible.right; x += _tileSize) {
          dc.drawBitmap(_tile, x + _margin, y + _margin);
        }
      }
    }
    final (int width, int height) = _sized!;
    _clip(dc, WoImageRect(0, 0, width, height));
  }

  static const int _tileSize = 256;
  static final WxBitmap _tile = _makeTile();

  static WxBitmap _makeTile() {
    const int square = 8;
    final WoImage tile = WoImage(_tileSize, _tileSize);
    for (int y = 0; y < _tileSize; y += square) {
      for (int x = (y ~/ square).isEven ? 0 : square; x < _tileSize; x += 2 * square) {
        tile.fill(WoImageRect(x, y, square, square), const WoColour(208, 208, 208));
      }
    }
    return _bitmapOf(tile);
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
      case WoPaintTool.lasso:
      case WoPaintTool.wand:
      case WoPaintTool.pencil:
      case WoPaintTool.eraser:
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
    if (_history == null || _filter != null) {
      return;
    }
    // (a drag whose end was not seen)
    _finishDrag();
    final WxPoint pixel = _pixelAt(event);
    if (state.isSelecting) {
      if (_isSelected(pixel)) {
        _movedFrom = _selection;
        _copies = event.cmdDown();
      } else {
        _setSelection(null);
        if (state.tool == WoPaintTool.lasso) _lasso = <({int x, int y})>[(x: pixel.x, y: pixel.y)];
      }
    }
    _from = pixel;
    _to = pixel;
    captureMouse();
    if (state.tool == WoPaintTool.pencil || state.tool == WoPaintTool.eraser) {
      _stroke = <({int x, int y})>[];
      _drawTo(pixel);
    } else {
      refresh();
    }
  }

  // Draws from the last point to [pixel].
  void _drawTo(WxPoint pixel) {
    final List<({int x, int y})> stroke = _stroke!;
    final ({int x, int y}) point = (x: pixel.x, y: pixel.y);
    if (stroke.isNotEmpty && stroke.last == point) return;
    final ({int x, int y}) from = stroke.isEmpty ? point : stroke.last;
    stroke.add(point);
    _history!.extendPreview(
        WoDrawLine(from.x, from.y, point.x, point.y, colour: state.toolColour, width: state.width));
  }

  // The whole way as one step.
  void _finishStroke() {
    final List<({int x, int y})> stroke = _stroke!;
    _stroke = null;
    _from = null;
    _to = null;
    _history!.apply(WoDrawPath(stroke, colour: state.toolColour, width: state.width));
  }

  // a drag that moves the selection: where it was; [_copies] until the copy
  // is there
  WoImageRect? _movedFrom;
  bool _copies = false;

  // Whether the pixel [p] is in the selected part.
  bool _isSelected(WxPoint p) {
    final WoImageRect? rect = _selection;
    if (rect == null) return false;
    return _mask?.contains(p.x, p.y) ??
        (p.x >= rect.left && p.y >= rect.top && p.x < rect.right && p.y < rect.bottom);
  }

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
    WoPlaceImage? piece = _dragged ?? (_copies ? null : _piece);
    if (piece == null) {
      if (x == start.left && y == start.top) return;
      piece = _pickUp(start, copy: _copies);
      _copies = false;
      _piece = null;
      _lift();
    } else if (piece.x == x && piece.y == y) {
      return;
    }
    final WoPlaceImage moved = piece.movedTo(x, y);
    _dragged = moved;
    _selection = moved.rect;
    _mask = _mask?.movedTo(x, y);
    _show(moved);
  }

  // Puts what is dragged into the image, if the button was released or
  // something else is done.
  void _finishDrag() {
    if (_stroke != null) _finishStroke();
    final WoPlaceImage? dragged = _dragged;
    if (dragged != null) _place(dragged);
    if (_movedFrom != null) _dropDrag();
  }

  void _dropDrag() {
    _dragged = null;
    _movedFrom = null;
    _copies = false;
    _lasso = null;
    _from = null;
    _to = null;
  }

  static final WxCursor _cross = WxCursor(wxCURSOR_CROSS);
  static final WxCursor _sizing = WxCursor(wxCURSOR_SIZING);
  bool _overSelection = false;

  // over the selection the cursor shows that it can be moved
  void _updateCursor(WxPoint pixel) {
    final bool over = _movedFrom != null || _from == null && state.isSelecting && _isSelected(pixel);
    if (over == _overSelection) return;
    _overSelection = over;
    setCursor(over ? _sizing : _cross);
  }

  void _onMotion(WxMouseEvent event) {
    final WxPoint pixel = _pixelAt(event);
    _updateCursor(pixel);
    _showEraser(pixel);
    final WoImage? image = _history?.image;
    onPosition(image != null && image.contains(pixel.x, pixel.y) ? pixel : null);
    if (_from != null) {
      _to = pixel;
      if (_stroke != null) {
        _drawTo(pixel);
      } else if (_movedFrom != null) {
        _moveTo(pixel);
      } else {
        _extendLasso(pixel);
        refresh();
      }
    }
  }

  void _extendLasso(WxPoint pixel) {
    final ({int x, int y}) point = (x: pixel.x, y: pixel.y);
    final List<({int x, int y})>? lasso = _lasso;
    if (lasso != null && lasso.last != point) lasso.add(point);
  }

  // Selects what the lasso encloses; a click selects nothing.
  void _finishLasso() {
    final List<({int x, int y})> lasso = _lasso!;
    _lasso = null;
    final WoImageMask? mask = lasso.length < 2 ? null : WoImageMask.enclosedBy(lasso, _history!.image.bounds);
    _setSelection(mask?.rect, mask: mask);
  }

  void _onLeftUp(WxMouseEvent event) {
    final WxPoint? from = _from;
    final WoImageHistory? history = _history;
    if (hasCapture()) releaseMouse();
    final WxPoint to = _pixelAt(event);
    if (_stroke != null) {
      _drawTo(to);
      _finishStroke();
      return;
    }
    // (the tool may have been changed with a key meanwhile)
    if (from != null && (state.isSelecting || _lasso != null || _movedFrom != null)) {
      _to = to;
      final bool isClick = _dragged == null && from.x == to.x && from.y == to.y;
      if (state.tool == WoPaintTool.wand && _lasso == null && (_movedFrom == null || isClick)) {
        // (a click in the selected part selects anew, a drag moves it)
        _dropDrag();
        selectSimilar(from.x, from.y);
      } else if (_movedFrom != null) {
        _moveTo(to);
        _finishDrag();
      } else if (_lasso != null) {
        _extendLasso(to);
        _finishLasso();
      } else {
        _setSelection(_selecting);
      }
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
      WoPaintTool.select ||
      WoPaintTool.lasso ||
      WoPaintTool.wand ||
      WoPaintTool.pencil ||
      WoPaintTool.eraser => throw StateError('draws no shape'),
      WoPaintTool.line => WoDrawLine(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.rectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, colour: colour, width: state.width),
      WoPaintTool.filledRectangle => WoDrawRectangle(from.x, from.y, to.x, to.y, fill: colour),
    };
    history.apply(edit);
    // the preview goes also when the edit changed nothing
    refresh();
  }
}

// What a filter makes of [part] of the image if it is applied to [area].
class _FilterPart {
  _FilterPart(this.area, this.mask, this.part, this.bitmap);

  final WoImageRect area;
  final WoImageMask? mask;
  final WoImageRect part;
  final WxBitmap bitmap;
}

// The bitmap of the image, and above it the piece that was moved or pasted
// last: the bitmap shows the image without it.
class _Picture {
  _Picture(this.bitmap);

  final WxBitmap bitmap;
  WoPlaceImage? piece;
  WxBitmap? pieceBitmap;
  // where the piece was, if that is no rectangle: drawn below it
  WxBitmap? clearedBitmap;
}
