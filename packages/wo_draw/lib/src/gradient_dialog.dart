// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The dialog for a gradient.

import 'dart:math' as math;

import 'package:wo_core/wo_core.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import 'draw_commands.dart';
import 'drawing_painter.dart';

/// Lets the user choose a gradient: its kind and direction, and the colours on a strip. A click on
/// the strip adds a colour, dragging moves one; its colour, place and opacity are changed below.
///
/// ```dart
/// final WxGradientDialog dialog = WxGradientDialog(frame, gradient);
/// dialog.showModal((int ret, Object? _) {
///   if (ret == wxID_OK) history.apply(WoSetGradient(selection, dialog.gradient));
/// });
/// ```
class WxGradientDialog extends WxDialog {
  /// Creates the dialog; [gradient] is shown at first.
  WxGradientDialog(WxWindow parent, WoDrawingGradient gradient)
      : _stops = List<(WoColour, double)>.of(gradient.stops),
        _isRadial = gradient.isRadial,
        _angle = gradient.angle ?? 0,
        super(parent, -1, woTr('Gradient')) {
    _kind = WxChoice(this, _kindId, choices: <String>[woTr('Linear'), woTr('Radial')]);
    _kind.setSelection(_isRadial ? 1 : 0);
    _kind.bindChoiceEvent((_) {
      _isRadial = _kind.getSelection() == 1;
      _direction.enable(enable: !_isRadial);
      _show();
    }, _kindId);
    // (a direction of another program is offered, too)
    _angles = <double>[for (int i = 0; i < 8; i++) i * 45, if (_angle % 45 != 0) _angle];
    _direction = WxChoice(this, _directionId, choices: <String>[
      for (final double a in _angles)
        switch (a) {
          0 => woTr('To the right'),
          45 => woTr('To the lower right'),
          90 => woTr('Down'),
          135 => woTr('To the lower left'),
          180 => woTr('To the left'),
          225 => woTr('To the upper left'),
          270 => woTr('Up'),
          315 => woTr('To the upper right'),
          _ => '${woSvgNumber(a)}°',
        },
    ]);
    _direction.setSelection(_angles.indexOf(_angle));
    _direction.enable(enable: !_isRadial);
    _direction.bindChoiceEvent((_) {
      _angle = _angles[math.max(0, _direction.getSelection())];
      _show();
    }, _directionId);
    _sample = _WxGradientSample(this, () => this.gradient);
    _strip = _WxStopStrip(this);

    _colour = WxButton(this, _colourId, woTr('Colour ...'));
    _colour.bindButtonEvent((_) => _chooseColour(), _colourId);
    _remove = WxButton(this, _removeId, woTr('Remove'));
    _remove.bindButtonEvent((_) {
      _stops.removeAt(_current);
      _current = math.min(_current, _stops.length - 1);
      _show();
    }, _removeId);
    _place = WxTextCtrl(this, _placeId, size: const WxSize(60, -1));
    _place.bindTextEvent((_) {
      final double? percent = _typed(_place);
      if (percent != null) _moveTo(percent / 100, typing: true);
    }, _placeId);
    _opacity = WxTextCtrl(this, _opacityId, size: const WxSize(60, -1));
    _opacity.bindTextEvent((_) {
      final double? percent = _typed(_opacity);
      if (percent == null) return;
      final (WoColour c, double at) = _stops[_current];
      _stops[_current] = (WoColour(c.red, c.green, c.blue, alpha: (percent * 2.55).round()), at);
      _show(typing: true);
    }, _opacityId);

    WxStaticText label(String text) => WxStaticText(this, -1, text);
    final WxBoxSizer kinds = WxBoxSizer(wxHORIZONTAL);
    kinds.add(_kind, flag: wxALIGN_CENTER_VERTICAL);
    kinds.add(_direction, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 12);
    final WxBoxSizer shown = WxBoxSizer(wxHORIZONTAL);
    shown.add(_sample);
    shown.add(_strip, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 12);
    final WxBoxSizer stop = WxBoxSizer(wxHORIZONTAL);
    stop.add(_colour, flag: wxALIGN_CENTER_VERTICAL);
    stop.add(_remove, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    final WxBoxSizer numbers = WxBoxSizer(wxHORIZONTAL);
    numbers.add(label(woTr('Place (%)')), flag: wxALIGN_CENTER_VERTICAL);
    numbers.add(_place, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    numbers.add(label(woTr('Opacity (%)')), flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 16);
    numbers.add(_opacity, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 8);
    final WxBoxSizer all = WxBoxSizer(wxVERTICAL);
    all.addSizer(kinds, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    all.addSizer(shown, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    all.add(label(woTr('A click on the strip adds a colour.')), flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    all.addSizer(stop, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    all.addSizer(numbers, flag: wxALL, border: 16);
    all.addSizer(createStdDialogButtonSizer(wxOK | wxCANCEL),
        flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 16);
    _show();
    setSizerAndFit(all);
    centreOnParent();
  }

  static const int _kindId = 6301;
  static const int _directionId = 6302;
  static const int _colourId = 6303;
  static const int _removeId = 6304;
  static const int _placeId = 6305;
  static const int _opacityId = 6306;

  // (in the order in which they were added; sorted in [gradient])
  final List<(WoColour, double)> _stops;
  bool _isRadial;
  double _angle;
  int _current = 0;
  bool _showing = false;

  late final List<double> _angles;
  late final WxChoice _kind;
  late final WxChoice _direction;
  late final _WxGradientSample _sample;
  late final _WxStopStrip _strip;
  late final WxButton _colour;
  late final WxButton _remove;
  late final WxTextCtrl _place;
  late final WxTextCtrl _opacity;

  List<(WoColour, double)> get _sorted {
    // (those at one place stay in their order)
    final List<int> order = <int>[for (int i = 0; i < _stops.length; i++) i]..sort((int a, int b) {
        final int by = _stops[a].$2.compareTo(_stops[b].$2);
        return by == 0 ? a - b : by;
      });
    return <(WoColour, double)>[for (final int i in order) _stops[i]];
  }

  /// The gradient chosen now, also after the dialog has been closed.
  WoDrawingGradient get gradient =>
      WoDrawingGradient(_sorted, isRadial: _isRadial, angle: _isRadial ? null : _angle);

  double? _typed(WxTextCtrl field) {
    if (_showing) return null;
    final double? percent = woTypedNumber(field.getValue());
    return percent != null && percent >= 0 && percent <= 100 ? percent : null;
  }

  void _moveTo(double at, {bool typing = false}) {
    _stops[_current] = (_stops[_current].$1, at.clamp(0, 1));
    _show(typing: typing);
  }

  void _choose(int index) {
    _current = index;
    _show();
  }

  // A new colour at [at], the one that is there now.
  void _add(double at) {
    final List<(WoColour, double)> sorted = _sorted;
    (WoColour, double) before = sorted.first, after = sorted.last;
    for (final (WoColour, double) s in sorted) {
      if (s.$2 <= at) before = s;
    }
    for (final (WoColour, double) s in sorted.reversed) {
      if (s.$2 >= at) after = s;
    }
    if (after.$2 < at) after = before;
    if (before.$2 > at) before = after;
    final double part = after.$2 > before.$2 ? (at - before.$2) / (after.$2 - before.$2) : 0;
    int mix(int a, int b) => (a + (b - a) * part).round();
    final WoColour a = before.$1, b = after.$1;
    _stops.add((
      WoColour(mix(a.red, b.red), mix(a.green, b.green), mix(a.blue, b.blue), alpha: mix(a.alpha, b.alpha)),
      at
    ));
    _choose(_stops.length - 1);
  }

  void _chooseColour() {
    final int index = _current;
    final WoColour old = _stops[index].$1;
    final WxColourDialog dialog =
        WxColourDialog(this, title: woTr('Colour'), colour: WxColour(old.red, old.green, old.blue));
    dialog.showModal((int ret, Object? _) {
      if (ret != wxID_OK || isBeingDeleted()) return;
      final WxColour c = dialog.getColour();
      _stops[index] = (WoColour(c.red, c.green, c.blue, alpha: old.alpha), _stops[index].$2);
      _show();
    });
  }

  // [typing]: what the user types in is left alone
  void _show({bool typing = false}) {
    final (WoColour colour, double at) = _stops[_current];
    _showing = true;
    if (!typing) {
      _place.changeValue(woSvgNumber((at * 1000).round() / 10));
      _opacity.changeValue('${(colour.alpha / 2.55).round()}');
    }
    _showing = false;
    _remove.enable(enable: _stops.length > 2);
    _strip.refresh();
    _sample.refresh();
  }
}

// Grey and white squares behind what may be transparent.
void _drawChecks(WxDC dc, int left, int top, int width, int height) {
  const int side = 6;
  dc.setPen(wxTRANSPARENT_PEN);
  for (int y = 0; y < height; y += side) {
    for (int x = 0; x < width; x += side) {
      dc.setBrush((x + y) ~/ side % 2 == 0 ? wxWHITE_BRUSH : WxBrush(WxColour(205, 205, 205)));
      dc.drawRectangle(left + x, top + y, math.min(side, width - x), math.min(side, height - y));
    }
  }
}

// How a square with the gradient looks.
class _WxGradientSample extends WxWindow {
  _WxGradientSample(WxWindow parent, this.gradient)
      : super(parent, -1, wxDefaultPosition, const WxSize(_side, _side), wxBORDER_NONE) {
    setMinSize(const WxSize(_side, _side));
    bindPaintEvent(_onPaint);
  }

  static const int _side = 72;

  final WoDrawingGradient Function() gradient;
  late final WxDrawingPainter _painter = WxDrawingPainter(this, onLoaded: refresh);

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    _drawChecks(dc, 0, 0, _side, _side);
    final WoDrawing drawing = WoDrawing(_side.toDouble(), _side.toDouble());
    final WoDrawingElement square =
        WoDrawingElement('rect', attributes: const <String, String>{'width': '$_side', 'height': '$_side'});
    WoDrawingHistory(drawing)
      ..apply(WoInsertElements(<WoDrawingElement>[square]))
      ..apply(WoSetGradient(<WoDrawingElement>[square], gradient()));
    final WxGraphicsContext gc = WxGraphicsContext.fromDC(dc);
    _painter.paint(gc, drawing.items, WoDrawingMatrix.identity);
    gc.flush();
  }
}

// The colours from left to right, with a handle for each.
class _WxStopStrip extends WxWindow {
  _WxStopStrip(this._dialog)
      : super(_dialog, -1, wxDefaultPosition, const WxSize(_width, _height), wxBORDER_NONE) {
    setMinSize(const WxSize(_width, _height));
    bindPaintEvent(_onPaint);
    bindLeftDownEvent((WxMouseEvent event) {
      final WxPoint p = event.getPosition();
      int? hit;
      for (int i = 0; i < _dialog._stops.length; i++) {
        // (the chosen one is in front)
        if ((_xOf(i) - p.x).abs() <= _reach && (hit == null || i == _dialog._current)) hit = i;
      }
      if (hit != null) {
        _dialog._choose(hit);
      } else {
        _dialog._add(_at(p.x));
      }
      _isDown = true;
      captureMouse();
    });
    bindMotionEvent((WxMouseEvent event) {
      if (_isDown) _dialog._moveTo(_at(event.getPosition().x));
    });
    bindLeftUpEvent((_) {
      _isDown = false;
      if (hasCapture()) releaseMouse();
    });
  }

  static const int _width = 280;
  static const int _bar = 34;
  static const int _height = _bar + 22;
  // half a handle, also the margin at both ends
  static const int _reach = 8;

  final WxGradientDialog _dialog;
  bool _isDown = false;

  int _xOf(int index) => _reach + (_dialog._stops[index].$2 * (_width - 2 * _reach)).round();

  // (whole percents)
  double _at(int x) => ((x - _reach) * 100 / (_width - 2 * _reach)).round().clamp(0, 100) / 100;

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    const int width = _width - 2 * _reach;
    _drawChecks(dc, _reach, 0, width, _bar);
    WxColour of(WoColour c) => WxColour(c.red, c.green, c.blue, alpha: c.alpha);
    final List<(WoColour, double)> stops = _dialog._sorted;
    final WxGraphicsGradientStops colours = WxGraphicsGradientStops(of(stops.first.$1), of(stops.last.$1));
    for (final (WoColour c, double at) in stops) {
      colours.add(of(c), at);
    }
    final WxGraphicsContext gc = WxGraphicsContext.fromDC(dc);
    gc.setPen(wxTRANSPARENT_PEN);
    gc.setBrushWithLinearGradient(_reach.toDouble(), 0, (_width - _reach).toDouble(), 0, colours);
    gc.drawRectangle(_reach.toDouble(), 0, width.toDouble(), _bar.toDouble());
    void handle(int i) {
      final WoColour c = _dialog._stops[i].$1;
      final bool isCurrent = i == _dialog._current;
      final WxGraphicsPath path = gc.createPath();
      final double x = _xOf(i).toDouble();
      path
        ..moveTo(x, _bar - 4)
        ..addLineTo(x + 7, _bar + 5)
        ..addLineTo(x + 7, _height - 2)
        ..addLineTo(x - 7, _height - 2)
        ..addLineTo(x - 7, _bar + 5)
        ..closeSubpath();
      gc.setBrush(WxBrush(WxColour(c.red, c.green, c.blue)));
      gc.fillPath(path);
      gc.setPenWithConstantColour(isCurrent ? WxColour(0x2b, 0x7c, 0xd3) : WxColour(120, 120, 120),
          width: isCurrent ? 2.5 : 1);
      gc.strokePath(path);
    }

    for (int i = 0; i < _dialog._stops.length; i++) {
      if (i != _dialog._current) handle(i);
    }
    handle(_dialog._current);
    gc.flush();
  }
}
