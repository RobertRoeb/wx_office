// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// A dialog for choosing a colour, drawn by itself, with a layout for large and
// one for small screens. Only wxDart is used apart from woTr, so that it can
// become part of wxDart (which has no WxColourDialog yet).

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// A colour as hue (0 to 360, without 360), saturation and value (0 to 1).
///
/// Different from a [WxColour] it keeps the hue of a grey, and the saturation
/// of black: the marker in the dialog stays where it was put.
typedef WoHsv = ({double hue, double saturation, double value});

/// The red, green and blue components (0 to 255) of [hsv].
({int red, int green, int blue}) woHsvToRgb(WoHsv hsv) {
  // what the hue leaves of a component; n is 5 for red, 3 for green, 1 for blue
  int part(int n) {
    final double k = (n + hsv.hue / 60) % 6;
    final double less = math.max(0, math.min(1, math.min(k, 4 - k)));
    return (255 * hsv.value * (1 - hsv.saturation * less)).round();
  }

  return (red: part(5), green: part(3), blue: part(1));
}

/// Hue, saturation and value of a colour. What the colour leaves open is taken
/// from [like]: the hue of a grey, and the saturation of black.
WoHsv woRgbToHsv(int red, int green, int blue, {WoHsv like = (hue: 0, saturation: 0, value: 0)}) {
  final int most = math.max(red, math.max(green, blue));
  final int range = most - math.min(red, math.min(green, blue));
  if (most == 0) return (hue: like.hue, saturation: like.saturation, value: 0);
  if (range == 0) return (hue: like.hue, saturation: 0, value: most / 255);
  final double sixth = most == red
      ? (green - blue) / range % 6
      : most == green
          ? (blue - red) / range + 2
          : (red - green) / range + 4;
  return (hue: sixth * 60, saturation: range / most, value: most / 255);
}

/// Lets the user choose a colour: in a field of saturation and brightness with
/// a strip of hues below, from a table of colours and those chosen last, or as
/// numbers. The colour before stays visible beside the new one; a click on it
/// takes it again.
///
/// On a touch device it fills the screen, with larger parts on the pages of a
/// [WxNotebook]: the field, the table, red, green and blue, and hue, saturation
/// and value. The two colours and the hexadecimal number stay above them, or on
/// their left if the screen is low (a phone held sideways).
///
/// ```dart
/// final WxColourDialog dialog = WxColourDialog(this, colour: WxColour(200, 30, 30));
/// dialog.showModal((int ret, Object? _) {
///   if (ret == wxID_OK) setBackgroundColour(dialog.getColour());
/// });
/// ```
class WxColourDialog extends WxDialog {
  /// Creates the dialog; [colour] is selected at first, black without it.
  WxColourDialog(WxWindow parent, {String? title, WxColour? colour})
      : _before = colour ?? WxColour(0, 0, 0),
        super(parent, -1, title ?? woTr('Choose a colour'),
            style: wxDEFAULT_DIALOG_STYLE | wxDIALOG_TOUCH_FULLSCREEN) {
    _hsv = woRgbToHsv(_before.red, _before.green, _before.blue);
    final bool touch = wxTheApp.isTouch();
    // (on a touch device a panel, which gets an event when the phone is turned;
    // a dialog that fills the screen gets none in wxDart Flutter)
    final WxWindow content = touch ? WxPanel(this, -1) : this;
    _preview = _WxColourPreview(content, _before, getColour, onBefore: () => _chooseColour(_before));
    _hex = WxTextCtrl(content, _hexId, size: WxSize(touch ? 120 : 100, -1));
    _hex.bindTextEvent((_) {
      if (_showing) return;
      final String text = _hex.getValue().trim();
      final WxColour? typed = WxColour.tryParse(text.startsWith('#') ? text : '#$text');
      if (typed != null) _chooseColour(typed, typing: true);
    }, _hexId);
    final WxBoxSizer all = WxBoxSizer(wxVERTICAL);
    if (touch) {
      content.setSizer(_layoutTouch(content, parent.getClientSize()));
      all.add(content, proportion: 1, flag: wxEXPAND | wxALL, border: 8);
    } else {
      all.addSizer(_layoutLarge(), flag: wxEXPAND | wxALL, border: 16);
    }
    all.addSizer(createStdDialogButtonSizer(wxOK | wxCANCEL), flag: wxEXPAND | wxLEFT | wxRIGHT | wxBOTTOM, border: 12);
    _show();
    setSizerAndFit(all);
    centreOnParent();
  }

  static const int _hexId = 6101;
  static const int _partId = 6102;
  static const int _numberId = 6110;

  /// The colours chosen last in this run of the program, the newest first.
  static final List<WxColour> _recent = <WxColour>[];

  final WxColour _before;
  late WoHsv _hsv;
  late final _WxColourPad _field;
  late final _WxColourPad _strip;
  late final _WxColourPreview _preview;
  late final _WxColourTable _table;
  late final WxTextCtrl _hex;
  // red, green and blue; none on a touch device
  final List<WxSpinCtrl> _parts = <WxSpinCtrl>[];
  // the same and hue, saturation and value on a touch device
  final List<_WxColourPad> _sliders = <_WxColourPad>[];
  final List<(WxTextCtrl, _Component)> _numbers = <(WxTextCtrl, _Component)>[];
  bool _showing = false;

  /// The colour that is chosen now, also after the dialog has been closed.
  WxColour getColour() {
    final ({int red, int green, int blue}) c = woHsvToRgb(_hsv);
    return WxColour(c.red, c.green, c.blue);
  }

  /// Remembers [colour] for the row of the colours chosen last.
  static void addRecent(WxColour colour) {
    _recent.removeWhere((WxColour c) => _isSame(c, colour));
    _recent.insert(0, WxColour(colour.red, colour.green, colour.blue));
    if (_recent.length > 12) _recent.removeLast();
  }

  @override
  void endModal(int retCode) {
    if (retCode == wxID_OK) addRecent(getColour());
    super.endModal(retCode);
  }

  // ---- Layouts ----

  void _createField(WxWindow parent, {required int stripHeight}) {
    _field = _WxColourPad(parent, const WxSize(256, 200),
        pixels: _fieldPixels,
        marker: () => (_hsv.saturation, 1 - _hsv.value),
        onMoved: (double x, double y) => _choose((hue: _hsv.hue, saturation: x, value: 1 - y)));
    _strip = _WxColourPad(parent, WxSize(256, stripHeight),
        isStrip: true,
        pixels: _stripPixels,
        marker: () => (_hsv.hue / 360, 0.5),
        onMoved: (double x, double _) =>
            _choose((hue: math.min(x * 360, 359.9), saturation: _hsv.saturation, value: _hsv.value)));
  }

  void _createTable(WxWindow parent, {required int columns, required int cell}) {
    _table = _WxColourTable(parent, <List<WxColour?>>[
      ...woColourTable(columns),
      <WxColour?>[for (int i = 0; i < columns; i++) i < _recent.length ? _recent[i] : null],
    ], current: getColour, onChosen: _chooseColour, cell: cell);
  }

  WxSizer _layoutLarge() {
    _createField(this, stripHeight: 22);
    final WxFlexGridSizer grid = WxFlexGridSizer(2, vgap: 6, hgap: 8);
    void row(String label, WxWindow control) {
      grid.add(WxStaticText(this, -1, label), flag: wxALIGN_CENTER_VERTICAL);
      grid.add(control, flag: wxALIGN_CENTER_VERTICAL);
    }

    for (final (int i, String label) in <String>[woTr('Red:'), woTr('Green:'), woTr('Blue:')].indexed) {
      final WxSpinCtrl part = WxSpinCtrl(this, _partId + i, '0', size: const WxSize(90, -1), max: 255);
      part.bindSpinCtrlEvent((_) {
        if (_showing) return;
        _chooseColour(WxColour(_parts[0].getValue(), _parts[1].getValue(), _parts[2].getValue()), typing: true);
      }, _partId + i);
      _parts.add(part);
      row(label, part);
    }
    row(woTr('Hex:'), _hex);
    _createTable(this, columns: 12, cell: 26);

    final WxBoxSizer left = WxBoxSizer(wxVERTICAL);
    left.add(_field);
    left.add(_strip, flag: wxTOP, border: 8);
    final WxBoxSizer right = WxBoxSizer(wxVERTICAL);
    right.add(_preview, flag: wxEXPAND | wxBOTTOM, border: 12);
    right.addSizer(grid);
    final WxBoxSizer top = WxBoxSizer(wxHORIZONTAL);
    top.addSizer(left);
    top.addSizer(right, proportion: 1, flag: wxLEFT, border: 16);
    final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
    column.addSizer(top, flag: wxEXPAND);
    column.add(_table, flag: wxEXPAND | wxTOP, border: 12);
    return column;
  }

  WxSizer _layoutTouch(WxWindow content, WxSize screen) {
    // (a spacer of a sizer is as wide or as high as its orientation was when
    // it was added)
    WxWindow gap() => WxPanel(content, -1, size: const WxSize(8, 8));
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(_preview, proportion: 1, flag: wxALIGN_CENTER_VERTICAL);
    row.add(gap());
    row.add(_hex, flag: wxALIGN_CENTER_VERTICAL);
    final WxNotebook pages = WxNotebook(content, -1);

    final WxPanel mixer = WxPanel(pages, -1);
    _createField(mixer, stripHeight: 40);
    final WxBoxSizer mixed = WxBoxSizer(wxVERTICAL);
    mixed.add(_field, proportion: 1, flag: wxEXPAND | wxTOP, border: 8);
    mixed.add(_strip, flag: wxEXPAND | wxTOP, border: 8);
    mixer.setSizer(mixed);
    // (smaller than on the desktop where the screen is low)
    _field.setMinSize(const WxSize(200, 80));
    pages.addPage(mixer, woTr('Mixer'));

    final WxPanel palette = WxPanel(pages, -1);
    _createTable(palette, columns: 8, cell: 36);
    final WxBoxSizer colours = WxBoxSizer(wxVERTICAL);
    colours.add(_table, flag: wxEXPAND | wxTOP, border: 8);
    palette.setSizer(colours);
    pages.addPage(palette, woTr('Palette'));

    pages.addPage(_componentPage(pages, _rgbComponents()), woTr('RGB'));
    pages.addPage(_componentPage(pages, _hsvComponents()), woTr('HSV'));

    final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
    column.addSizer(row, flag: wxEXPAND);
    column.add(gap());
    column.add(pages, proportion: 1, flag: wxEXPAND);
    bool turn(WxSize size) {
      final bool low = size.y < 480 && size.x > size.y;
      if (low == (column.getOrientation() == wxHORIZONTAL)) return false;
      column.setOrientation(low ? wxHORIZONTAL : wxVERTICAL);
      row.setOrientation(low ? wxVERTICAL : wxHORIZONTAL);
      return true;
    }

    turn(screen);
    // (the phone may be turned while the dialog is open)
    content.bindSizeEvent((WxSizeEvent event) {
      if (turn(event.getSize())) content.layout();
      event.skip();
    });
    return column;
  }

  // A slider and a number for each of [components].
  WxPanel _componentPage(WxWindow parent, List<_Component> components) {
    final WxPanel page = WxPanel(parent, -1);
    final WxBoxSizer column = WxBoxSizer(wxVERTICAL);
    for (final _Component component in components) {
      final WxStaticText label = WxStaticText(page, -1, component.label, size: const WxSize(84, -1));
      final _WxColourPad slider = _WxColourPad(page, const WxSize(100, 40),
          isStrip: true,
          pixels: (int width, int height) =>
              _rowPixels(width, height, (int x) => component.changed(x / math.max(1, width - 1))),
          marker: () => (component.part(), 0.5),
          onMoved: (double x, double _) => _choose(component.changed(x)));
      final int id = _numberId + _numbers.length;
      final WxTextCtrl number = WxTextCtrl(page, id, size: const WxSize(68, -1));
      number.bindTextEvent((_) {
        final int? typed = int.tryParse(number.getValue().trim());
        if (_showing || typed == null || typed < 0 || typed > component.max) return;
        _choose(component.changed(typed / component.max), typing: true);
      }, id);
      _sliders.add(slider);
      _numbers.add((number, component));
      final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
      row.add(label, flag: wxALIGN_CENTER_VERTICAL);
      row.add(slider, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
      row.add(number, flag: wxALIGN_CENTER_VERTICAL);
      column.addSizer(row, flag: wxEXPAND | wxTOP, border: 8);
    }
    page.setSizer(column);
    return page;
  }

  List<_Component> _rgbComponents() {
    WoHsv changed({int? red, int? green, int? blue}) {
      final WxColour now = getColour();
      return woRgbToHsv(red ?? now.red, green ?? now.green, blue ?? now.blue, like: _hsv);
    }

    int full(double part) => (part * 255).round();
    return <_Component>[
      (label: woTr('Red'), max: 255, part: () => getColour().red / 255, changed: (double p) => changed(red: full(p))),
      (label: woTr('Green'), max: 255, part: () => getColour().green / 255, changed: (double p) => changed(green: full(p))),
      (label: woTr('Blue'), max: 255, part: () => getColour().blue / 255, changed: (double p) => changed(blue: full(p))),
    ];
  }

  List<_Component> _hsvComponents() => <_Component>[
        (
          label: woTr('Hue'),
          max: 360,
          part: () => _hsv.hue / 360,
          changed: (double p) => (hue: math.min(p * 360, 359.9), saturation: _hsv.saturation, value: _hsv.value)
        ),
        (
          label: woTr('Saturation'),
          max: 100,
          part: () => _hsv.saturation,
          changed: (double p) => (hue: _hsv.hue, saturation: p, value: _hsv.value)
        ),
        (
          label: woTr('Value'),
          max: 100,
          part: () => _hsv.value,
          changed: (double p) => (hue: _hsv.hue, saturation: _hsv.saturation, value: p)
        ),
      ];

  // ---- The colour ----

  void _chooseColour(WxColour colour, {bool typing = false}) =>
      _choose(woRgbToHsv(colour.red, colour.green, colour.blue, like: _hsv), typing: typing);

  // [typing]: the control in which the user types is left alone
  void _choose(WoHsv hsv, {bool typing = false}) {
    final double hue = _hsv.hue;
    _hsv = hsv;
    if (hue != hsv.hue) _field.pixelsChanged();
    _show(typing: typing);
  }

  void _show({bool typing = false}) {
    final WxColour colour = getColour();
    final List<int> values = <int>[colour.red, colour.green, colour.blue];
    _showing = true;
    final String hex = '#${values.map((int v) => v.toRadixString(16).padLeft(2, '0')).join()}';
    if (!typing || !_hex.hasFocus()) _hex.changeValue(hex);
    for (int i = 0; i < _parts.length; i++) {
      if (_parts[i].getValue() != values[i]) _parts[i].setValue(values[i]);
    }
    for (final (WxTextCtrl number, _Component component) in _numbers) {
      final String text = '${(component.part() * component.max).round()}';
      if ((!typing || !number.hasFocus()) && number.getValue() != text) number.changeValue(text);
    }
    _showing = false;
    for (final _WxColourPad slider in _sliders) {
      slider.pixelsChanged();
    }
    for (final WxWindow window in <WxWindow>[_field, _strip, _preview, _table]) {
      window.refresh();
    }
  }

  Uint8List _fieldPixels(int width, int height) {
    final ({int red, int green, int blue}) full = woHsvToRgb((hue: _hsv.hue, saturation: 1, value: 1));
    final Uint8List pixels = Uint8List(width * height * 4);
    int at = 0;
    for (int y = 0; y < height; y++) {
      final double value = 1 - y / math.max(1, height - 1);
      for (int x = 0; x < width; x++) {
        final double saturation = x / math.max(1, width - 1);
        pixels[at++] = (value * (255 - saturation * (255 - full.red))).round();
        pixels[at++] = (value * (255 - saturation * (255 - full.green))).round();
        pixels[at++] = (value * (255 - saturation * (255 - full.blue))).round();
        pixels[at++] = 255;
      }
    }
    return pixels;
  }

  static Uint8List _stripPixels(int width, int height) =>
      _rowPixels(width, height, (int x) => (hue: x * 360 / width, saturation: 1, value: 1));

  // The same colours in all rows, one for each column.
  static Uint8List _rowPixels(int width, int height, WoHsv Function(int x) colour) {
    final Uint8List pixels = Uint8List(width * height * 4);
    for (int x = 0; x < width; x++) {
      final ({int red, int green, int blue}) c = woHsvToRgb(colour(x));
      for (int at = x * 4; at < pixels.length; at += width * 4) {
        pixels[at] = c.red;
        pixels[at + 1] = c.green;
        pixels[at + 2] = c.blue;
        pixels[at + 3] = 255;
      }
    }
    return pixels;
  }
}

// One number of a colour: how large it is now, from 0 to 1, and the colour with
// another value of it.
typedef _Component = ({String label, int max, double Function() part, WoHsv Function(double part) changed});

/// A table of common colours in rows of [columns]: greys, then light, full and
/// dark colours, one hue below the other.
List<List<WxColour>> woColourTable(int columns) {
  WxColour of(double hue, double saturation, double value) {
    final ({int red, int green, int blue}) c = woHsvToRgb((hue: hue, saturation: saturation, value: value));
    return WxColour(c.red, c.green, c.blue);
  }

  return <List<WxColour>>[
    <WxColour>[for (int i = 0; i < columns; i++) of(0, 0, i / (columns - 1))],
    for (final (double saturation, double value) in <(double, double)>[(0.35, 1), (1, 1), (1, 0.6)])
      <WxColour>[for (int i = 0; i < columns; i++) of(i * 360 / columns, saturation, value)],
  ];
}

bool _isSame(WxColour a, WxColour b) => a.red == b.red && a.green == b.green && a.blue == b.blue;

final WxColour _frameColour = WxColour(128, 128, 128);

// A field of colours with a marker that follows the mouse or a finger. The
// places are fractions of the width and the height.
class _WxColourPad extends WxWindow {
  _WxColourPad(WxWindow parent, WxSize size,
      {required this.pixels, required this.marker, required this.onMoved, this.isStrip = false})
      : super(parent, -1, wxDefaultPosition, size, wxBORDER_NONE | wxFULL_REPAINT_ON_RESIZE) {
    setMinSize(size);
    bindPaintEvent(_onPaint);
    bindLeftDownEvent((WxMouseEvent event) {
      _isDown = true;
      captureMouse();
      _moveTo(event);
    });
    bindMotionEvent((WxMouseEvent event) {
      if (_isDown) _moveTo(event);
    });
    bindLeftUpEvent((_) {
      _isDown = false;
      if (hasCapture()) releaseMouse();
    });
  }

  final Uint8List Function(int width, int height) pixels;
  final (double, double) Function() marker;
  final void Function(double x, double y) onMoved;
  final bool isStrip;
  bool _isDown = false;

  // In wxDart Flutter a new bitmap is ready a little later: until then the last
  // one is shown.
  WxBitmap? _bitmap;
  WxBitmap? _last;
  WxSize _size = const WxSize(0, 0);

  /// The colours are other ones now.
  void pixelsChanged() {
    final WxBitmap? bitmap = _bitmap;
    if (bitmap != null && bitmap.isOk()) _last = bitmap;
    _bitmap = null;
    refresh();
  }

  void _moveTo(WxMouseEvent event) {
    final WxSize size = getClientSize();
    final WxPoint p = event.getPosition();
    double part(int at, int length) => (at / math.max(1, length - 1)).clamp(0, 1).toDouble();
    onMoved(part(p.x, size.x), part(p.y, size.y));
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final WxSize size = getClientSize();
    if (size.x < 1 || size.y < 1) return;
    if (size.x != _size.x || size.y != _size.y) {
      _size = size;
      _last = null;
      _bitmap = null;
    }
    final WxBitmap bitmap = _bitmap ??= WxBitmap.fromRGBA(size.x, size.y, pixels(size.x, size.y));
    final WxBitmap? last = _last;
    if (last != null && !bitmap.isOk()) dc.drawBitmap(last, 0, 0);
    // (not ready: wxDart Flutter repaints the window when it is)
    dc.drawBitmap(bitmap, 0, 0);
    final (double fx, double fy) = marker();
    int x = (fx * (size.x - 1)).round();
    // (the whole marker is seen, at the ends too)
    if (isStrip) x = math.max(4, math.min(size.x - 5, x));
    final int y = (fy * (size.y - 1)).round();
    dc.setBrush(wxTRANSPARENT_BRUSH);
    for (final (int more, WxPen pen) in <(int, WxPen)>[(1, wxBLACK_PEN), (0, wxWHITE_PEN)]) {
      dc.setPen(pen);
      if (isStrip) {
        dc.drawRectangle(x - 3 - more, 1 - more, 7 + 2 * more, size.y - 2 + 2 * more);
      } else {
        dc.drawCircle(x, y, 7 + more);
      }
    }
  }
}

// The colour before and the new one side by side.
class _WxColourPreview extends WxWindow {
  _WxColourPreview(WxWindow parent, this.before, this.now, {required void Function() onBefore})
      : super(parent, -1, wxDefaultPosition, const WxSize(120, 40), wxBORDER_NONE | wxFULL_REPAINT_ON_RESIZE) {
    setMinSize(const WxSize(120, 40));
    setToolTip(woTr('Before and now; a click on the left takes the colour before'));
    bindPaintEvent(_onPaint);
    bindLeftDownEvent((WxMouseEvent event) {
      if (event.getPosition().x < getClientSize().x ~/ 2) onBefore();
    });
  }

  final WxColour before;
  final WxColour Function() now;

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final WxSize size = getClientSize();
    final int half = size.x ~/ 2;
    dc.setPen(wxTRANSPARENT_PEN);
    dc.setBrush(WxBrush(before));
    dc.drawRectangle(0, 0, half, size.y);
    dc.setBrush(WxBrush(now()));
    dc.drawRectangle(half, 0, size.x - half, size.y);
    dc.setBrush(wxTRANSPARENT_BRUSH);
    dc.setPen(WxPen(_frameColour));
    dc.drawRectangle(0, 0, size.x, size.y);
  }
}

// Rows of colours to click on; an empty place is null. As wide as the dialog
// allows, with square cells at most.
class _WxColourTable extends WxWindow {
  _WxColourTable(WxWindow parent, this.rows, {required this.current, required this.onChosen, required int cell})
      : _cell = cell,
        super(parent, -1, wxDefaultPosition, wxDefaultSize, wxBORDER_NONE | wxFULL_REPAINT_ON_RESIZE) {
    // (a gap above the last row, the colours chosen last)
    setMinSize(WxSize(rows.first.length * cell, rows.length * cell + _gap));
    bindPaintEvent(_onPaint);
    bindLeftDownEvent((WxMouseEvent event) {
      final WxPoint p = event.getPosition();
      for (int row = 0; row < rows.length; row++) {
        for (int column = 0; column < rows[row].length; column++) {
          final WxColour? colour = rows[row][column];
          final WxRect r = _place(row, column);
          if (colour == null || p.x < r.x || p.y < r.y || p.x >= r.x + r.width || p.y >= r.y + r.height) continue;
          onChosen(colour);
          return;
        }
      }
    });
  }

  static const int _gap = 6;

  final List<List<WxColour?>> rows;
  final WxColour Function() current;
  final void Function(WxColour colour) onChosen;
  final int _cell;

  WxRect _place(int row, int column) {
    final int width = getClientSize().x;
    final int count = rows[row].length;
    final int x = column * width ~/ count;
    return WxRect(x, row * _cell + (row == rows.length - 1 ? _gap : 0), (column + 1) * width ~/ count - x, _cell);
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final WxColour chosen = current();
    for (int row = 0; row < rows.length; row++) {
      for (int column = 0; column < rows[row].length; column++) {
        final WxRect r = _place(row, column);
        final WxColour? colour = rows[row][column];
        dc.setPen(WxPen(_frameColour));
        dc.setBrush(colour == null ? wxTRANSPARENT_BRUSH : WxBrush(colour));
        dc.drawRectangle(r.x + 2, r.y + 2, r.width - 4, r.height - 4);
        if (colour == null || !_isSame(colour, chosen)) continue;
        dc.setBrush(wxTRANSPARENT_BRUSH);
        dc.setPen(wxBLACK_PEN);
        dc.drawRectangle(r.x + 3, r.y + 3, r.width - 6, r.height - 6);
        dc.setPen(wxWHITE_PEN);
        dc.drawRectangle(r.x + 4, r.y + 4, r.width - 8, r.height - 8);
      }
    }
  }
}
