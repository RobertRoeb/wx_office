// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The view of a drawing window: the drawing, and working on it with the mouse.

import 'dart:math' as math;

import 'package:wo_drawing/wo_drawing.dart';
import 'package:wx_dart/wx_dart.dart';

import 'draw_state.dart';
import 'drawing_painter.dart';

/// Shows the drawing of a [WoDrawingHistory] and changes it with the mouse, as the tool of the
/// [WoDrawState] says.
///
/// With [WoDrawTool.select] a click selects what is at that place, with Shift in addition to
/// what is selected; a drag of what is selected moves it (with Ctrl, Command on macOS, a copy), or
/// selects all in a rectangle. The selection has handles that resize it and one above it that turns
/// it; Shift keeps the proportions, the direction, or steps of 15 degrees. A straight line has
/// a handle at each end. A double click opens a group ([group]): its elements can be
/// selected then.
///
/// With the other tools a drag draws a shape. For a path every click adds a point, and a drag
/// from there makes the line a curve; it ends at its first point, with a second click at the
/// last one, or with [finish].
///
/// All of it is shown as a preview of the history and is one step when the
/// button is released. What is moved is only drawn elsewhere until then.
///
/// ```dart
/// final WxDrawView view = WxDrawView(frame, state,
///     onPosition: (WoDrawingPoint? at) {}, onSelection: () {}, onText: (WoDrawingElement? text, WoDrawingPoint at) {});
/// view.setHistory(WoDrawingHistory(WoDrawing(800, 600)));
/// ```
class WxDrawView extends WxScrolledWindow {
  /// Creates the view.
  WxDrawView(WxWindow parent, this.state,
      {required this.onPosition, required this.onSelection, required this.onText})
      : super(parent, -1, style: wxBORDER_NONE | wxWANTS_CHARS) {
    setScrollRate(_scrollStep, _scrollStep);
    setBackgroundColour(WxColour(160, 160, 160));
    bindPaintEvent(_onPaint);
    bindLeftDownEvent(_onLeftDown);
    bindLeftUpEvent(_onLeftUp);
    bindMotionEvent(_onMotion);
    // the second of two quick clicks; a browser sends it after both of them
    bindLeftDClickEvent((WxMouseEvent event) {
      if (!wxIsWeb()) _onLeftDown(event);
      _onDoubleClick(event);
    });
    bindLeaveWindowEvent((_) => onPosition(null));
    bindSizeEvent((WxSizeEvent event) {
      refresh();
      event.skip();
    });
  }

  /// The tool and the style of new shapes.
  final WoDrawState state;

  /// Called with the point of the drawing under the mouse, or null.
  final void Function(WoDrawingPoint? at) onPosition;

  /// Called when [selection] or what is selected has changed.
  final void Function() onSelection;

  /// The user wants to change a text, or with null to write one at that point.
  final void Function(WoDrawingElement? text, WoDrawingPoint at) onText;

  // the grey border around the drawing
  static const int _margin = 32;
  static const int _scrollStep = 16;

  late final WxDrawingPainter _painter = WxDrawingPainter(this, onLoaded: _onLoaded);

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }

  WoDrawingHistory? _history;
  WoDrawing get _drawing => _history!.drawing;

  /// Shows the drawing of [history] and changes it.
  void setHistory(WoDrawingHistory history) {
    _history?.removeListener(_onChanged);
    _history?.drawing.measureText = null;
    _forgetDrag();
    _selection = <WoDrawingElement>[];
    _group = null;
    _history = history;
    history.drawing.measureText = _painter.measure;
    history.addListener(_onChanged);
    _updateSize();
    refresh();
    onSelection();
  }

  void _onLoaded() {
    _history?.drawing.measureText = _painter.measure;
    refresh();
  }

  bool _previewing = false;

  void _onChanged() {
    if (_previewing) {
      refresh();
      return;
    }
    // undone, or something else was done: what is drawn now is gone
    if (_drag != _Drag.none || _nodes.isNotEmpty) _forgetDrag();
    final WoDrawingElement? group = _group;
    if (group != null && !_drawing.contains(group)) _group = null;
    _selection = _selection.where(_drawing.contains).toList();
    _updateSize();
    refresh();
    onSelection();
  }

  void _preview(WoDrawingEdit? edit) {
    _previewing = true;
    try {
      _history!.preview(edit);
    } finally {
      _previewing = false;
    }
  }

  // ---- Size and zoom ----

  WxSize? _sized;

  double get _zoom => state.zoom / 100;

  void _updateSize() {
    final WxSize size = WxSize((_drawing.width * _zoom).round(), (_drawing.height * _zoom).round());
    if (_sized == size) return;
    _sized = size;
    setVirtualSize(WxSize(size.x + 2 * _margin, size.y + 2 * _margin));
  }

  // Where the page is in the virtual area: in the middle if there is room.
  WoDrawingRect get _page {
    final WxSize size = _sized!, client = getClientSize();
    double at(int client, int size) => client > size + 2 * _margin ? ((client - size) / 2).floorToDouble() : _margin.toDouble();
    return WoDrawingRect(at(client.x, size.x), at(client.y, size.y), size.x.toDouble(), size.y.toDouble());
  }

  // From the drawing to pixels of the virtual area.
  WoDrawingMatrix get _view {
    final WoDrawingRect page = _page, box = _drawing.viewBox;
    final double scale = math.min(page.width / box.width, page.height / box.height);
    return WoDrawingMatrix(scale, 0, 0, scale, page.left + (page.width - box.width * scale) / 2 - box.left * scale,
        page.top + (page.height - box.height * scale) / 2 - box.top * scale);
  }

  /// Shows the drawing with the zoom of [state], which has changed; what is in the middle of the view
  /// stays there.
  void updateZoom() {
    if (_history == null) return;
    final WxPoint start = getViewStartPixels();
    final WxSize client = getClientSize();
    final WoDrawingPoint? middle = _view.inverse?.apply(start.x + client.x / 2, start.y + client.y / 2);
    // (Native paints while scrolling, see WxDocumentView.setZoom)
    freeze();
    _updateSize();
    if (middle != null) {
      final WoDrawingPoint now = _view.apply(middle.x, middle.y);
      int step(double at, int size) => math.max(0, ((at - size / 2) / _scrollStep).round());
      scroll(step(now.x, client.x), step(now.y, client.y));
    }
    thaw();
    refresh();
  }

  /// The zoom in percent at which the whole drawing is seen.
  int get fitZoom {
    final WxSize client = getClientSize();
    final double fit = math.min(
        (client.x - 2 * _margin) / _drawing.width, (client.y - 2 * _margin) / _drawing.height);
    return (fit * 100).floor().clamp(woDrawZoomSteps.first, woDrawZoomSteps.last);
  }

  // ---- Selection ----

  List<WoDrawingElement> _selection = <WoDrawingElement>[];
  WoDrawingElement? _group;

  /// The selected elements, in the order in which they were selected.
  List<WoDrawingElement> get selection => List<WoDrawingElement>.unmodifiable(_selection);

  /// The group that is open: the selected elements are in it. Null for the drawing itself.
  WoDrawingElement? get group => _group;

  WoDrawingElement get _container => _group ?? _drawing.root;

  /// Selects [elements], which are in the group that is open.
  void select(List<WoDrawingElement> elements) {
    finish();
    _select(elements);
  }

  void _select(List<WoDrawingElement> elements) {
    _selection = elements.where(_drawing.contains).toList();
    refresh();
    onSelection();
  }

  /// Selects all that can be seen in the group that is open.
  void selectAll() => select(<WoDrawingElement>[
        for (final WoDrawingElement e in _container.elements)
          if (_drawing.boundsOf(e) != null) e,
      ]);

  /// Ends what is drawn without keeping it; without that selects nothing; without a selection
  /// closes the group.
  void cancel() {
    if (isDrawing) {
      _forgetDrag();
      _preview(null);
      refresh();
    } else if (_selection.isNotEmpty) {
      _select(<WoDrawingElement>[]);
    } else {
      closeGroup();
    }
  }

  /// Whether there is something for [cancel].
  bool get canCancel => isDrawing || _selection.isNotEmpty || _group != null;

  /// Closes the group that is open; it is selected then.
  void closeGroup() {
    final WoDrawingElement? group = _group;
    if (group == null) return;
    final WoDrawingElement? parent = group.parent;
    _group = parent == null || identical(parent, _drawing.root) ? null : parent;
    _select(<WoDrawingElement>[group]);
  }

  /// Opens [group].
  void openGroup(WoDrawingElement group) {
    _group = group;
    _select(<WoDrawingElement>[]);
  }

  // The frame around the selection: a rectangle in coordinates of its own, which for a single
  // element are turned with it.
  (WoDrawingMatrix, WoDrawingRect)? get _frame {
    if (_selection.isEmpty) return null;
    WoDrawingMatrix matrix = _selection.length == 1 ? _drawing.matrixOf(_selection.single) : WoDrawingMatrix.identity;
    WoDrawingMatrix? back = matrix.inverse;
    if (back == null) {
      matrix = back = WoDrawingMatrix.identity;
    }
    WoDrawingRect? rect;
    for (final WoDrawingElement e in _selection) {
      for (final WoDrawingItem item in _drawing.itemsOf(e)) {
        final WoDrawingRect? r = item.boundsAfter(back);
        if (r != null) rect = rect == null ? r : rect.union(r);
      }
    }
    return rect == null ? null : (matrix, rect);
  }

  /// The middle of what is selected, around which it is turned; null without a selection.
  WoDrawingPoint? get middle {
    final (WoDrawingMatrix, WoDrawingRect)? frame = _frame;
    if (frame == null) return null;
    final WoDrawingPoint c = frame.$2.centre;
    return frame.$1.apply(c.x, c.y);
  }

  // the only selected element if it is a straight line: it has handles at its ends
  WoDrawingElement? get _line =>
      _selection.length == 1 && _selection.single.name == 'line' ? _selection.single : null;

  // ---- Handles ----

  // in pixels
  static final int _handle = wxTheApp.isTouch() ? 6 : 4;
  static final double _reach = wxTheApp.isTouch() ? 18 : 6;
  static const double _turnDistance = 26;

  // The places of the handles in pixels of the virtual area. (0, 0) is the one that turns; for a line
  // (-1, 0) and (1, 0) are its ends.
  Map<(int, int), WoDrawingPoint> get _handles {
    final (WoDrawingMatrix, WoDrawingRect)? frame = _frame;
    if (frame == null) return const <(int, int), WoDrawingPoint>{};
    final WoDrawingElement? line = _line;
    final WoDrawingMatrix view = _view.times(frame.$1);
    if (line != null) {
      final List<WoDrawingSegment> ends = _drawing.pathOf(line)!.segments;
      return <(int, int), WoDrawingPoint>{
        (-1, 0): view.apply(ends.first.to.x, ends.first.to.y),
        (1, 0): view.apply(ends.last.to.x, ends.last.to.y),
      };
    }
    final WoDrawingRect r = frame.$2;
    WoDrawingPoint at(int x, int y) => view.apply(r.left + r.width * (x + 1) / 2, r.top + r.height * (y + 1) / 2);
    final WoDrawingPoint top = at(0, -1), origin = view.apply(0, 0), down = view.apply(0, 1);
    final double length = math.max(origin.distanceTo(down), 1e-9);
    return <(int, int), WoDrawingPoint>{
      (0, 0): WoDrawingPoint(top.x - (down.x - origin.x) / length * _turnDistance,
          top.y - (down.y - origin.y) / length * _turnDistance),
      for (int y = -1; y <= 1; y++)
        for (int x = -1; x <= 1; x++)
          // (nothing to resize where it has no width or height)
          if ((x != 0 || y != 0) && (x == 0 || r.width > 0) && (y == 0 || r.height > 0)) (x, y): at(x, y),
    };
  }

  (int, int)? _handleAt(WoDrawingPoint pixel) {
    (int, int)? result;
    double nearest = _reach;
    _handles.forEach(((int, int) handle, WoDrawingPoint at) {
      final double d = at.distanceTo(pixel);
      // (of a small selection the corners go before the sides)
      if (d < nearest || d == nearest && handle.$1 != 0 && handle.$2 != 0) {
        nearest = d;
        result = handle;
      }
    });
    return result;
  }

  // ---- Drawing ----

  static final WxColour _accent = WxColour(0x2b, 0x7c, 0xd3);

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    if (_history == null) return;
    doPrepareDC(dc);
    final WoDrawingRect page = _page;
    dc.setPen(WxPen(WxColour(110, 110, 110)));
    dc.setBrush(wxWHITE_BRUSH);
    dc.drawRectangle(page.left.round() - 1, page.top.round() - 1, page.width.round() + 2, page.height.round() + 2);

    final WxGraphicsContext gc = WxGraphicsContext.fromDC(dc);
    final WxPoint start = getViewStartPixels();
    final WxSize client = getClientSize();
    final WoDrawingRect visible =
        WoDrawingRect(start.x.toDouble(), start.y.toDouble(), client.x.toDouble(), client.y.toDouble());
    final WoDrawingMatrix view = _view;
    final WoDrawingMatrix? moved = _drag == _Drag.move && !_copies ? _movedBy : null;
    gc.pushState();
    gc.clip(page.left, page.top, page.width, page.height);
    _painter.paint(gc, _drawing.items, view,
        visible: visible, moved: moved == null ? null : (WoDrawingItem i) => _isSelected(i.element) ? moved : null);
    gc.popState();
    _drawSelection(gc, moved == null ? view : view.times(moved), view);
    gc.flush();
  }

  /// The drawing as a bitmap, with [zoom] pixels for each of its units, on [background] (white); without the
  /// selection. Waits for fonts and pictures. [of] is drawn in place of the drawing shown.
  Future<WxBitmap> picture(double zoom, {WxColour? background, WoDrawing? of}) async {
    final WoDrawing drawing = of ?? _drawing;
    await _painter.load(drawing.items);
    final WoDrawingRect box = drawing.viewBox;
    final WxMemoryDC dc =
        WxMemoryDC(math.max(1, (drawing.width * zoom).round()), math.max(1, (drawing.height * zoom).round()));
    final WxGraphicsContext gc = WxGraphicsContext.fromMemoryDC(dc);
    gc.setPen(wxTRANSPARENT_PEN);
    gc.setBrush(background == null ? wxWHITE_BRUSH : WxBrush(background));
    gc.drawRectangle(0, 0, drawing.width * zoom + 1, drawing.height * zoom + 1);
    final WoDrawingMatrix view = WoDrawingMatrix.scaling(drawing.width / box.width * zoom, drawing.height / box.height * zoom)
        .times(WoDrawingMatrix.translation(-box.left, -box.top));
    _painter.paint(gc, drawing.items, view, isBitmap: true);
    gc.flush();
    return dc.getBitmap();
  }

  bool _isSelected(WoDrawingElement element) {
    for (WoDrawingElement? e = element; e != null; e = e.parent) {
      if (_selection.any((WoDrawingElement s) => identical(s, e))) return true;
    }
    return false;
  }

  void _drawLines(WxGraphicsContext gc, List<WoDrawingPoint> points, WxColour colour, {double width = 1}) {
    gc.setPenWithConstantColour(colour, width: width);
    gc.strokeLines(<WxRealPoint>[for (final WoDrawingPoint p in points) WxRealPoint(p.x, p.y)]);
  }

  void _drawRect(WxGraphicsContext gc, WoDrawingMatrix view, WoDrawingRect r, WxColour colour) => _drawLines(
      gc,
      <WoDrawingPoint>[
        for (final (double x, double y) in <(double, double)>[
          (r.left, r.top), (r.right, r.top), (r.right, r.bottom), (r.left, r.bottom), (r.left, r.top), //
        ])
          view.apply(x, y),
      ],
      colour);

  void _drawHandle(WxGraphicsContext gc, WoDrawingPoint at, {bool isRound = false}) {
    gc.setPenWithConstantColour(_accent);
    gc.setBrush(wxWHITE_BRUSH);
    final double x = at.x.roundToDouble() - _handle, y = at.y.roundToDouble() - _handle, size = 2.0 * _handle;
    isRound ? gc.drawEllipse(x, y, size, size) : gc.drawRectangle(x, y, size, size);
  }

  void _drawSelection(WxGraphicsContext gc, WoDrawingMatrix view, WoDrawingMatrix still) {
    final WoDrawingElement? group = _group;
    final WoDrawingRect? around = group == null ? null : _drawing.boundsOf(group);
    if (around != null) _drawRect(gc, still, around.inflated(4 / still.scale), WxColour(150, 150, 150));
    final (WoDrawingMatrix, WoDrawingRect)? frame = _frame;
    if (frame != null) {
      if (_selection.length > 1) {
        for (final WoDrawingElement e in _selection) {
          final WoDrawingRect? r = _drawing.boundsOf(e);
          if (r != null) _drawRect(gc, view, r, WxColour(0x2b, 0x7c, 0xd3, alpha: 110));
        }
      }
      if (_line == null) _drawRect(gc, view.times(frame.$1), frame.$2, _accent);
      if (_drag != _Drag.move) {
        final Map<(int, int), WoDrawingPoint> handles = _handles;
        final WoDrawingPoint? turn = handles[(0, 0)];
        if (turn != null) {
          final WoDrawingMatrix all = view.times(frame.$1);
          _drawLines(gc, <WoDrawingPoint>[all.apply(frame.$2.centre.x, frame.$2.top), turn], _accent);
        }
        handles.forEach(((int, int) h, WoDrawingPoint at) => _drawHandle(gc, at, isRound: h == (0, 0) || _line != null));
      }
    }
    if (_drag == _Drag.marquee) {
      _drawRect(gc, still, WoDrawingRect.fromCorners(_from.x, _from.y, _to.x, _to.y), _accent);
    }
    for (final (WoDrawingPoint point, WoDrawingPoint? control) in _nodes) {
      final WoDrawingPoint at = still.apply(point.x, point.y);
      if (control != null) {
        final WoDrawingPoint a = still.apply(control.x, control.y);
        final WoDrawingPoint b = still.apply(2 * point.x - control.x, 2 * point.y - control.y);
        _drawLines(gc, <WoDrawingPoint>[a, b], WxColour(150, 150, 150));
        _drawHandle(gc, a, isRound: true);
        _drawHandle(gc, b, isRound: true);
      }
      _drawHandle(gc, at);
    }
  }

  // ---- Mouse ----

  _Drag _drag = _Drag.none;
  // where the button was pressed and where the mouse is now, in the drawing
  WoDrawingPoint _from = const WoDrawingPoint(0, 0);
  WoDrawingPoint _to = const WoDrawingPoint(0, 0);
  bool _shift = false;
  // the mouse has left the place where the button was pressed
  bool _hasMoved = false;
  (int, int) _gripped = (0, 0);
  // the frame when the drag began: a preview changes it
  late (WoDrawingMatrix, WoDrawingRect) _gripFrame;
  // moves copies
  bool _copies = false;
  // the last points of the pencil
  List<WoDrawingPoint> _stroke = <WoDrawingPoint>[];
  // the points of a path with the control point behind each, if it is no corner
  final List<(WoDrawingPoint, WoDrawingPoint?)> _nodes = <(WoDrawingPoint, WoDrawingPoint?)>[];
  // a click on something selected with others selects it alone when the button is released
  WoDrawingElement? _pressed;

  /// Whether something is being drawn or changed with the mouse.
  bool get isDrawing => _drag != _Drag.none || _nodes.isNotEmpty;

  void _forgetDrag() {
    _drag = _Drag.none;
    _nodes.clear();
    _stroke = <WoDrawingPoint>[];
    _pressed = null;
    if (hasCapture()) releaseMouse();
  }

  WoDrawingPoint _pixelAt(WxMouseEvent event) {
    final WxPoint position = event.getPosition(), start = getViewStartPixels();
    return WoDrawingPoint((position.x + start.x).toDouble(), (position.y + start.y).toDouble());
  }

  WoDrawingPoint _pointAt(WoDrawingPoint pixel) => _view.inverse!.apply(pixel.x, pixel.y);

  // [pixels] as a length in the drawing
  double _length(double pixels) => pixels / _view.scale;

  // The matrix from the opened group to the drawing.
  WoDrawingMatrix get _outer => _group == null ? WoDrawingMatrix.identity : _drawing.matrixOf(_group!);

  // Puts [elements], which have the coordinates of the drawing, into the opened group.
  WoDrawingEdit _insertion(List<WoDrawingElement> elements) {
    final WoDrawingMatrix? back = _outer.isIdentity ? null : _outer.inverse;
    final WoDrawingEdit insert = WoInsertElements(elements, parent: _container);
    return back == null
        ? insert
        : WoDrawingEditGroup(<WoDrawingEdit>[insert, WoTransformElements(_shapesOf(elements), back)]);
  }

  static List<WoDrawingElement> _shapesOf(List<WoDrawingElement> elements) => <WoDrawingElement>[
        for (final WoDrawingElement e in elements)
          if (e.kind != WoDrawingKind.definition) e,
      ];

  /// Puts [elements] into the drawing, in front of all others in the group that is open, and
  /// selects them. They have the coordinates of the drawing.
  void insert(List<WoDrawingElement> elements, {WoDrawingMatrix moved = WoDrawingMatrix.identity}) {
    finish();
    final List<WoDrawingElement> shapes = _shapesOf(elements);
    _history!.apply(WoDrawingEditGroup(<WoDrawingEdit>[_insertion(elements), WoTransformElements(shapes, moved)]));
    _select(shapes);
  }

  /// Puts copies of the selected elements [distance] to the right and below and selects them.
  void duplicate(double distance) {
    finish();
    final List<WoDrawingElement> copies = <WoDrawingElement>[for (final WoDrawingElement e in _selection) e.copy()];
    _history!.apply(WoDrawingEditGroup(<WoDrawingEdit>[
      WoInsertElements(copies, parent: _container),
      WoTransformElements(copies, WoDrawingMatrix.translation(distance, distance)),
    ]));
    _select(copies);
  }

  void _onLeftDown(WxMouseEvent event) {
    setFocus();
    if (_history == null) return;
    // (a drag whose end was not seen)
    if (_drag != _Drag.none) _endDrag();
    final WoDrawingPoint pixel = _pixelAt(event);
    _from = _to = _pointAt(pixel);
    _shift = event.shiftDown();
    _hasMoved = false;
    _pressed = null;
    switch (state.tool) {
      case WoDrawTool.select:
        _pressSelect(pixel, event);
      case WoDrawTool.line || WoDrawTool.rectangle || WoDrawTool.ellipse:
        _select(<WoDrawingElement>[]);
        _drag = _Drag.shape;
      case WoDrawTool.pencil:
        _select(<WoDrawingElement>[]);
        _stroke = <WoDrawingPoint>[_from];
        _drag = _Drag.pencil;
      case WoDrawTool.path:
        if (!_pressPath()) return;
      case WoDrawTool.text:
        return;
    }
    if (_drag != _Drag.none) captureMouse();
    refresh();
  }

  void _pressSelect(WoDrawingPoint pixel, WxMouseEvent event) {
    final (int, int)? handle = _handleAt(pixel);
    if (handle != null) {
      _gripped = handle;
      _gripFrame = _frame!;
      _drag = _line != null
          ? _Drag.end
          : handle == (0, 0)
              ? _Drag.turn
              : _Drag.resize;
      return;
    }
    WoDrawingElement? hit = _drawing.elementAt(_from.x, _from.y, tolerance: _length(_reach), within: _container);
    if (hit == null && _group != null) {
      // beside the group: it is closed
      hit = _drawing.elementAt(_from.x, _from.y, tolerance: _length(_reach), within: _drawing.root);
      if (!identical(hit, _group)) _group = null;
    }
    if (hit == null) {
      if (!_shift) _select(<WoDrawingElement>[]);
      _drag = _Drag.marquee;
      return;
    }
    final bool isSelected = _selection.any((WoDrawingElement e) => identical(e, hit));
    if (_shift) {
      _select(isSelected
          ? <WoDrawingElement>[
              for (final WoDrawingElement e in _selection)
                if (!identical(e, hit)) e,
            ]
          : <WoDrawingElement>[..._selection, hit]);
      // (a drag moves what is selected then)
      if (_selection.isEmpty) return;
    } else if (!isSelected) {
      // (only what is selected already is moved: the next press may do that)
      _select(<WoDrawingElement>[hit]);
      _updateCursor(pixel);
      return;
    } else {
      _pressed = hit;
    }
    _copies = event.cmdDown();
    _drag = _Drag.move;
  }

  // False if the path has ended.
  bool _pressPath() {
    final double near = _length(_reach);
    if (_nodes.length > 1 && _nodes.last.$1.distanceTo(_from) < near) {
      finish();
      return false;
    }
    if (_nodes.length > 1 && _nodes.first.$1.distanceTo(_from) < near) {
      _finishPath(closed: true);
      return false;
    }
    if (_nodes.isEmpty) _select(<WoDrawingElement>[]);
    _nodes.add((_shift && _nodes.isNotEmpty ? _straight(_nodes.last.$1, _from) : _from, null));
    _drag = _Drag.node;
    _showPath();
    return true;
  }

  // [to] in one of the eight directions from [from].
  static WoDrawingPoint _straight(WoDrawingPoint from, WoDrawingPoint to) {
    final double dx = to.x - from.x, dy = to.y - from.y;
    if (dx.abs() > 2.414 * dy.abs()) return WoDrawingPoint(to.x, from.y);
    if (dy.abs() > 2.414 * dx.abs()) return WoDrawingPoint(from.x, to.y);
    final double size = (dx.abs() + dy.abs()) / 2;
    return WoDrawingPoint(from.x + size * dx.sign, from.y + size * dy.sign);
  }

  WoDrawingPath _pathOf(List<(WoDrawingPoint, WoDrawingPoint?)> nodes, {bool closed = false}) {
    final List<(WoDrawingPoint, WoDrawingPoint?)> all = <(WoDrawingPoint, WoDrawingPoint?)>[
      ...nodes,
      if (closed) nodes.first,
    ];
    return WoDrawingPath(<WoDrawingSegment>[
      WoDrawingSegment.move(all.first.$1),
      for (int i = 1; i < all.length; i++)
        if (all[i - 1].$2 == null && all[i].$2 == null)
          WoDrawingSegment.line(all[i].$1)
        else
          WoDrawingSegment.curve(
              all[i - 1].$2 ?? all[i - 1].$1,
              switch (all[i].$2) {
                final WoDrawingPoint c => WoDrawingPoint(2 * all[i].$1.x - c.x, 2 * all[i].$1.y - c.y),
                null => all[i].$1,
              },
              all[i].$1),
      if (closed) WoDrawingSegment.close(all.first.$1),
    ]);
  }

  // The path up to now, with a line to [next].
  void _showPath([WoDrawingPoint? next]) {
    final List<(WoDrawingPoint, WoDrawingPoint?)> nodes = <(WoDrawingPoint, WoDrawingPoint?)>[
      ..._nodes,
      if (next != null) (next, null),
    ];
    _preview(nodes.length < 2
        ? null
        : _insertion(<WoDrawingElement>[
            WoDrawingElement.path(_pathOf(nodes), style: state.shapeStyle(isFilled: false)),
          ]));
    refresh();
  }

  void _finishPath({bool closed = false}) {
    final List<(WoDrawingPoint, WoDrawingPoint?)> nodes = _nodes.toList();
    _forgetDrag();
    if (nodes.length < 2) {
      _preview(null);
      refresh();
      return;
    }
    _keep(WoDrawingElement.path(_pathOf(nodes, closed: closed), style: state.shapeStyle(isFilled: closed)));
  }

  // The new shape is a step of the history; it can be moved at once.
  void _keep(WoDrawingElement shape) {
    if (state.tool != WoDrawTool.pencil) state.tool = WoDrawTool.select;
    _history!.apply(_insertion(<WoDrawingElement>[shape]));
    _select(state.tool == WoDrawTool.pencil ? <WoDrawingElement>[] : <WoDrawingElement>[shape]);
    _updateCursor(null);
  }

  /// Ends what the user is drawing and keeps it, before something else is done.
  void finish() {
    if (_drag != _Drag.none && _drag != _Drag.node) _endDrag();
    if (_nodes.isNotEmpty) _finishPath();
  }

  // The shape that the drag draws; null while it has no size.
  WoDrawingElement? get _shape {
    final bool isLine = state.tool == WoDrawTool.line;
    WoDrawingPoint to = _to;
    if (_shift && isLine) to = _straight(_from, to);
    if (_shift && !isLine) {
      final double size = math.max((to.x - _from.x).abs(), (to.y - _from.y).abs());
      to = WoDrawingPoint(_from.x + (to.x < _from.x ? -size : size), _from.y + (to.y < _from.y ? -size : size));
    }
    final WoDrawingRect r = WoDrawingRect.fromCorners(_from.x, _from.y, to.x, to.y);
    if (isLine) {
      return r.width == 0 && r.height == 0
          ? null
          : WoDrawingElement.line(_from.x, _from.y, to.x, to.y, style: state.shapeStyle(isFilled: false)..remove('fill'));
    }
    if (r.width == 0 || r.height == 0) return null;
    return state.tool == WoDrawTool.rectangle
        ? WoDrawingElement.rectangle(r.left, r.top, r.width, r.height, style: state.shapeStyle())
        : WoDrawingElement.ellipse(r.centre.x, r.centre.y, r.width / 2, r.height / 2, style: state.shapeStyle());
  }

  // How far the drag has moved the selection.
  WoDrawingMatrix get _movedBy {
    WoDrawingPoint to = _to;
    if (_shift) {
      to = (to.x - _from.x).abs() > (to.y - _from.y).abs()
          ? WoDrawingPoint(to.x, _from.y)
          : WoDrawingPoint(_from.x, to.y);
    }
    return WoDrawingMatrix.translation(to.x - _from.x, to.y - _from.y);
  }

  WoDrawingMatrix? get _resizedBy {
    final (WoDrawingMatrix matrix, WoDrawingRect r) = _gripFrame;
    final WoDrawingMatrix back = matrix.inverse!;
    final (int hx, int hy) = _gripped;
    final WoDrawingPoint from = back.apply(_from.x, _from.y), to = back.apply(_to.x, _to.y);
    double sx = hx == 0 || r.width == 0 ? 1 : 1 + (to.x - from.x) * hx / r.width;
    double sy = hy == 0 || r.height == 0 ? 1 : 1 + (to.y - from.y) * hy / r.height;
    // pictures and texts keep their proportions at the corners
    final bool isPicture = _selection.every(
        (WoDrawingElement e) => e.kind == WoDrawingKind.image || e.kind == WoDrawingKind.text);
    if (hx != 0 && hy != 0 && _shift != isPicture) {
      final double s = math.max(sx.abs(), sy.abs());
      sx = sx < 0 ? -s : s;
      sy = sy < 0 ? -s : s;
    }
    // (never to nothing: it could not be made larger again)
    double least(double s, double size) =>
        size == 0 || (s * size).abs() >= _length(1) ? s : _length(1) / size * (s < 0 ? -1 : 1);
    return matrix
        .times(WoDrawingMatrix.scaling(least(sx, r.width), least(sy, r.height),
            cx: hx == 0 ? 0 : (hx > 0 ? r.left : r.right), cy: hy == 0 ? 0 : (hy > 0 ? r.top : r.bottom)))
        .times(back);
  }

  WoDrawingMatrix get _turnedBy {
    final WoDrawingPoint middle = _gripFrame.$2.centre;
    final WoDrawingPoint c = _gripFrame.$1.apply(middle.x, middle.y);
    double angle(WoDrawingPoint p) => math.atan2(p.y - c.y, p.x - c.x) * 180 / math.pi;
    double by = angle(_to) - angle(_from);
    if (_shift) {
      // to a direction, not by an angle
      final double before = math.atan2(_gripFrame.$1.b, _gripFrame.$1.a) * 180 / math.pi;
      by = ((before + by) / 15).round() * 15 - before;
    }
    return WoDrawingMatrix.rotation(by, cx: c.x, cy: c.y);
  }

  WoDrawingEdit? _endMovedTo(WoDrawingPoint to) {
    final WoDrawingElement line = _line!;
    final WoDrawingMatrix matrix = _gripFrame.$1;
    final bool isFirst = _gripped.$1 < 0;
    if (_shift) {
      final WoDrawingPath path = _drawing.pathOf(line)!;
      final WoDrawingPoint other = (isFirst ? path.segments.last : path.segments.first).to;
      to = _straight(matrix.apply(other.x, other.y), to);
    }
    final WoDrawingPoint p = matrix.inverse!.apply(to.x, to.y);
    return WoSetAttributes(line, <String, String?>{
      isFirst ? 'x1' : 'x2': woSvgNumber(p.x),
      isFirst ? 'y1' : 'y2': woSvgNumber(p.y),
    });
  }

  // the copies that are moved
  List<WoDrawingElement> _copied = <WoDrawingElement>[];

  // What the drag does; null for nothing.
  WoDrawingEdit? get _edit {
    if (!_hasMoved && _drag != _Drag.pencil) return null;
    switch (_drag) {
      case _Drag.shape:
        final WoDrawingElement? shape = _shape;
        return shape == null ? null : _insertion(<WoDrawingElement>[shape]);
      case _Drag.pencil:
        return _insertion(<WoDrawingElement>[
          WoDrawingElement.path(WoDrawingPath.polyline(_stroke), style: state.shapeStyle(isFilled: false)),
        ]);
      case _Drag.move:
        if (!_copies) return WoTransformElements(_selection, _movedBy);
        if (_copied.isEmpty) _copied = <WoDrawingElement>[for (final WoDrawingElement e in _selection) e.copy()];
        return WoDrawingEditGroup(<WoDrawingEdit>[
          WoInsertElements(_copied, parent: _container),
          WoTransformElements(_copied, _movedBy),
        ]);
      case _Drag.resize:
        return WoTransformElements(_selection, _resizedBy!);
      case _Drag.turn:
        return WoTransformElements(_selection, _turnedBy);
      case _Drag.end:
        return _endMovedTo(_to);
      case _Drag.none || _Drag.marquee || _Drag.node:
        return null;
    }
  }

  void _onMotion(WxMouseEvent event) {
    if (_history == null) return;
    final WoDrawingPoint pixel = _pixelAt(event);
    final WoDrawingPoint at = _pointAt(pixel);
    onPosition(at);
    _shift = event.shiftDown();
    if (_drag == _Drag.none) {
      if (_nodes.isNotEmpty && state.tool == WoDrawTool.path) {
        _showPath(_shift ? _straight(_nodes.last.$1, at) : at);
      } else {
        _updateCursor(pixel);
      }
      return;
    }
    _to = at;
    // (a click with a hand that trembles moves nothing)
    if (!_hasMoved && _from.distanceTo(at) < _length(3)) return;
    _hasMoved = true;
    switch (_drag) {
      case _Drag.node:
        // the control point behind the last node
        _nodes.last = (_nodes.last.$1, at);
        _showPath();
      case _Drag.pencil:
        _stroke.add(at);
        _preview(_edit);
      case _Drag.marquee:
        refresh();
      case _Drag.move when !_copies:
        refresh();
      case _Drag.resize || _Drag.turn || _Drag.end || _Drag.shape || _Drag.move:
        // (they are computed from the drawing as it was)
        _preview(null);
        _preview(_edit);
      case _Drag.none:
        break;
    }
  }

  void _onLeftUp(WxMouseEvent event) {
    if (_history == null) return;
    final WoDrawingPoint at = _pointAt(_pixelAt(event));
    if (state.tool == WoDrawTool.text && _drag == _Drag.none) {
      final WoDrawingElement? hit = _drawing.elementAt(at.x, at.y, within: _container);
      onText(hit?.kind == WoDrawingKind.text ? hit : null, at);
      return;
    }
    if (_drag == _Drag.none) return;
    _shift = event.shiftDown();
    if (_hasMoved) _to = at;
    _endDrag();
    _updateCursor(_pixelAt(event));
  }

  // The button was released.
  void _endDrag() {
    final _Drag drag = _drag;
    if (hasCapture()) releaseMouse();
    if (drag == _Drag.node) {
      // (the path goes on)
      _drag = _Drag.none;
      refresh();
      return;
    }
    if (drag == _Drag.marquee) {
      final List<WoDrawingElement> inside = _hasMoved
          ? _drawing.elementsIn(WoDrawingRect.fromCorners(_from.x, _from.y, _to.x, _to.y), within: _container)
          : const <WoDrawingElement>[];
      _drag = _Drag.none;
      _select(<WoDrawingElement>[
        ..._selection,
        for (final WoDrawingElement e in inside)
          if (!_selection.contains(e)) e,
      ]);
      return;
    }
    if (drag == _Drag.shape || drag == _Drag.pencil) {
      final WoDrawingElement? shape = !_hasMoved
          ? null
          : drag == _Drag.shape
              ? _shape
              : WoDrawingElement.path(WoDrawingPath.smooth(_stroke, tolerance: _length(1)),
                  style: state.shapeStyle(isFilled: false));
      _forgetDrag();
      if (shape == null) {
        _preview(null);
        refresh();
        onSelection();
      } else {
        _keep(shape);
      }
      return;
    }
    _preview(null);
    final WoDrawingEdit? edit = _edit;
    final WoDrawingElement? pressed = _hasMoved ? null : _pressed;
    final List<WoDrawingElement> copied = _copied;
    _copied = <WoDrawingElement>[];
    _forgetDrag();
    if (edit != null) _history!.apply(edit);
    if (copied.isNotEmpty) _select(copied);
    if (pressed != null) _select(<WoDrawingElement>[pressed]);
    refresh();
  }

  void _onDoubleClick(WxMouseEvent event) {
    if (_history == null || state.tool != WoDrawTool.select || _selection.length != 1) return;
    final WoDrawingPoint at = _pointAt(_pixelAt(event));
    final WoDrawingElement e = _selection.single;
    if (!identical(_drawing.elementAt(at.x, at.y, tolerance: _length(_reach), within: _container), e)) return;
    if (e.kind == WoDrawingKind.group) {
      _forgetDrag();
      openGroup(e);
      final WoDrawingElement? hit = _drawing.elementAt(at.x, at.y, tolerance: _length(_reach), within: e);
      if (hit != null) _select(<WoDrawingElement>[hit]);
    } else if (e.kind == WoDrawingKind.text) {
      _forgetDrag();
      onText(e, at);
    }
  }

  int _cursor = wxCURSOR_ARROW;

  /// The tool has changed: what was drawn with the one before is kept.
  void toolChanged() {
    if (isDrawing) finish();
    _updateCursor(null);
    refresh();
  }

  void _updateCursor(WoDrawingPoint? pixel) {
    final int cursor = switch (state.tool) {
      WoDrawTool.text => wxCURSOR_IBEAM,
      WoDrawTool.select => pixel == null ? wxCURSOR_ARROW : _cursorAt(pixel),
      _ => wxCURSOR_CROSS,
    };
    if (cursor == _cursor) return;
    _cursor = cursor;
    setCursor(WxCursor(cursor));
  }

  int _cursorAt(WoDrawingPoint pixel) {
    final (int, int)? handle = _handleAt(pixel);
    if (handle != null) {
      if (handle == (0, 0) || _line != null) return wxCURSOR_HAND;
      // the direction as it is seen, in eighths of a turn
      final WoDrawingMatrix m = _view.times(_frame!.$1);
      final double dx = m.a * handle.$1 + m.c * handle.$2, dy = m.b * handle.$1 + m.d * handle.$2;
      return switch ((math.atan2(dy, dx) * 4 / math.pi).round() % 4) {
        0 => wxCURSOR_SIZEWE,
        1 => wxCURSOR_SIZENWSE,
        2 => wxCURSOR_SIZENS,
        _ => wxCURSOR_SIZENESW,
      };
    }
    // only over what a press would move
    final WoDrawingPoint at = _pointAt(pixel);
    final WoDrawingElement? hit = _drawing.elementAt(at.x, at.y, tolerance: _length(_reach), within: _container);
    return _selection.any((WoDrawingElement e) => identical(e, hit)) ? wxCURSOR_SIZING : wxCURSOR_ARROW;
  }
}

enum _Drag { none, move, resize, turn, end, marquee, shape, pencil, node }
