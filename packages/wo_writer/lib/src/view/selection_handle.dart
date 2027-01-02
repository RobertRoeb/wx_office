// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The place below selected text where a finger drags an end of the selection.

import 'package:wx_dart/wx_dart.dart';

/// A child window of the document view over one of the two handles of the
/// selection, which the view draws itself: this window draws nothing.
///
/// It is a window of its own so that a finger drags the handle, while it
/// scrolls everywhere else in the view: in wxDart Web it is decided for each
/// window, before the finger moves, what belongs to the browser.
class WxSelectionHandle extends WxWindow {
  /// Creates the window, hidden. The callbacks get the place of the finger (or
  /// of the mouse) in the client area of [parent]; [onEnd] is called when it is
  /// lifted.
  WxSelectionHandle(WxWindow parent, {required this.onBegin, required this.onMove, required this.onEnd})
      : super(parent, -1, wxDefaultPosition, WxSize(1, 1), wxBORDER_NONE) {
    hide();
    if (wxUsesHTML()) {
      enableTouchEvents(wxTOUCH_PAN_GESTURES);
      bindGesturePanEvent(_onPan);
    }
    bindLeftDownEvent(_onLeftDown);
    bindMotionEvent(_onMotion);
    bindLeftUpEvent(_onLeftUp);
  }

  /// The handle is taken.
  final void Function(WxPoint point) onBegin;

  /// The handle is dragged.
  final void Function(WxPoint point) onMove;

  /// The handle is let go.
  final void Function() onEnd;

  bool _dragging = false;

  // [point] of this window in the client area of the view.
  WxPoint _inView(WxPoint point) => getParent()!.screenToClient(clientToScreen(point));

  void _onPan(WxPanGestureEvent event) {
    if (event.isGestureStart()) {
      onBegin(_inView(event.getPosition()));
    } else if (event.isGestureEnd()) {
      onEnd();
    } else {
      onMove(_inView(event.getPosition()));
    }
  }

  void _onLeftDown(WxMouseEvent event) {
    _dragging = true;
    captureMouse();
    onBegin(_inView(event.getPosition()));
  }

  void _onMotion(WxMouseEvent event) {
    if (_dragging) onMove(_inView(event.getPosition()));
  }

  void _onLeftUp(WxMouseEvent event) {
    if (!_dragging) return;
    _dragging = false;
    if (hasCapture()) releaseMouse();
    onEnd();
  }
}
