// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The list with all entries of a ribbon gallery, which its extension button
// opens.

import 'dart:math';

import 'package:wx_dart/wx_dart.dart';

/// Shows [previews] in a popup, [columns] in a row (fewer if the window is
/// too narrow), with its top left corner at [at] (screen coordinates), moved
/// so that it lies within [top]. [labels] are the tool tips, [selected] is
/// the entry marked, or -1. A click closes the popup and calls [onChosen].
///
/// ```dart
/// wxShowGalleryPopup(top, gallery.clientToScreen(WxPoint.zero), previews, labels,
///     columns: 7, selected: 2, onChosen: (int i) => apply(styles[i]));
/// ```
void wxShowGalleryPopup(
  WxWindow top,
  WxPoint at,
  List<WxBitmapBundle> previews,
  List<String> labels, {
  required int columns,
  required int selected,
  required void Function(int index) onChosen,
}) {
  if (previews.isEmpty) return;
  final WxPopupTransientWindow popup = WxPopupTransientWindow(top);
  final WxPoint origin = top.clientToScreen(WxPoint(0, 0));
  final WxSize room = top.getClientSize();
  final _GalleryList list = _GalleryList(popup, previews, labels, columns, room.x, selected);
  final WxSize size = list.wanted;
  popup.setMinSize(size);
  popup.setSize(size);
  list.setSize(size);
  popup.position(
    WxPoint(max(origin.x, min(at.x, origin.x + room.x - size.x)), max(origin.y, min(at.y, origin.y + room.y - size.y))),
    WxSize(0, 0),
  );
  bool open = true;
  void close({required bool dismissed}) {
    if (!open) return;
    open = false;
    if (!dismissed) popup.dismiss();
    popup.destroy();
  }

  list.onChosen = (int index) {
    close(dismissed: false);
    onChosen(index);
  };
  popup.bindPopupWindowDismissEvent((WxNotifyEvent event) => close(dismissed: true), popup.getId());
  popup.popup(null);
}

class _GalleryList extends WxWindow {
  _GalleryList(WxWindow parent, this.previews, this.labels, int columns, int room, this.selected)
    : super(parent, -1, wxDefaultPosition, wxDefaultSize, 0) {
    // (a pixel is not a DIP in wxDart Native on Windows)
    final WxSize size = sizeFromDIP(previews.first.getDefaultSize());
    _cell = WxSize(size.x + 2 * _pad, size.y + 2 * _pad);
    _columns = max(1, min(columns, (room - 2 * _margin) ~/ _cell.x));
    bindPaintEvent(_onPaint);
    bindMotionEvent((WxMouseEvent event) => _setHover(_hit(event.getPosition())));
    bindLeaveWindowEvent((_) => _setHover(-1));
    bindLeftUpEvent((WxMouseEvent event) {
      final int index = _hit(event.getPosition());
      if (index >= 0) onChosen(index);
    });
  }

  // around a preview, and around all of them
  static const int _pad = 4;
  static const int _margin = 4;

  final List<WxBitmapBundle> previews;
  final List<String> labels;
  final int selected;
  late void Function(int index) onChosen;
  late final WxSize _cell;
  late final int _columns;
  int _hover = -1;

  WxSize get wanted => WxSize(
    min(_columns, previews.length) * _cell.x + 2 * _margin,
    (previews.length / _columns).ceil() * _cell.y + 2 * _margin,
  );

  int _hit(WxPoint at) {
    final int column = (at.x - _margin) ~/ _cell.x;
    final int row = (at.y - _margin) ~/ _cell.y;
    if (at.x < _margin || at.y < _margin || column >= _columns) return -1;
    final int index = row * _columns + column;
    return index < previews.length ? index : -1;
  }

  void _setHover(int index) {
    if (index == _hover) return;
    _hover = index;
    if (index >= 0) {
      setToolTip(labels[index]);
    } else {
      unsetToolTip();
    }
    refresh();
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final WxSize size = getClientSize();
    dc.setPen(WxPen(WxColour(0xa0, 0xa0, 0xa0)));
    dc.setBrush(WxBrush(wxGetSystemSettings().getColour(wxSYS_COLOUR_WINDOW)));
    dc.drawRectangle(0, 0, size.x, size.y);
    final WxColour highlight = wxGetSystemSettings().getColour(wxSYS_COLOUR_HIGHLIGHT);
    for (int i = 0; i < previews.length; i++) {
      final int x = _margin + i % _columns * _cell.x;
      final int y = _margin + i ~/ _columns * _cell.y;
      if (i == selected || i == _hover) {
        dc.setPen(WxPen(highlight, width: i == selected ? 2 : 1));
        dc.setBrush(wxTRANSPARENT_BRUSH);
        dc.drawRectangle(x + 1, y + 1, _cell.x - 2, _cell.y - 2);
      }
      dc.drawBitmap(previews[i].getBitmapFor(this), x + _pad, y + _pad);
    }
  }
}
