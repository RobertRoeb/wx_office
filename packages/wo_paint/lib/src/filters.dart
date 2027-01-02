// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The filters of the paint program as data, and the panel with their settings.

import 'dart:async';
import 'dart:math' as math;

import 'package:wo_core/wo_core.dart';
import 'package:wo_image/wo_image.dart';
import 'package:wx_dart/wx_dart.dart';

/// A number that a filter needs, set with a slider: from [minimum] to
/// [maximum], [value] at first. [label] is marked with woTrMark().
typedef WoFilterSetting = ({String name, String label, int minimum, int maximum, int value, String description});

/// A filter with settings: the command `filter.<name>` applies it, and
/// `filter.choose_<name>` shows a [WxFilterPanel] for it.
class WoFilterKind {
  /// Creates the description of a filter.
  const WoFilterKind(this.name, this.label, this.settings, this.create);

  /// The name in the ids of the commands and of the icon.
  final String name;

  /// The English label, marked with woTrMark().
  final String label;

  /// What can be set.
  final List<WoFilterSetting> settings;

  /// The filter with the values of [settings], in their order.
  final WoImageFilter Function(List<int> values) create;
}

/// The filters with settings.
final List<WoFilterKind> woFilterKinds = <WoFilterKind>[
  WoFilterKind(
      'adjust',
      woTrMark('Brightness and colour'),
      <WoFilterSetting>[
        for (final (String name, String label) in <(String, String)>[
          ('brightness', woTrMark('Brightness')),
          ('contrast', woTrMark('Contrast')),
          ('saturation', woTrMark('Saturation')),
        ])
          (name: name, label: label, minimum: -100, maximum: 100, value: 0, description: 'Percent more or less, 0 if left out'),
      ],
      (List<int> v) => WoAdjustFilter(brightness: v[0], contrast: v[1], saturation: v[2])),
  WoFilterKind(
      'blur',
      woTrMark('Blur'),
      <WoFilterSetting>[
        (name: 'radius', label: woTrMark('Radius'), minimum: 1, maximum: 100, value: 5, description: 'Radius in pixels, 5 if left out'),
      ],
      (List<int> v) => WoBlurFilter(v[0])),
  WoFilterKind(
      'pixelate',
      woTrMark('Pixelate'),
      <WoFilterSetting>[
        (name: 'size', label: woTrMark('Size'), minimum: 2, maximum: 100, value: 10, description: 'Side of the squares in pixels, 10 if left out'),
      ],
      (List<int> v) => WoPixelateFilter(v[0])),
];

/// The parameters of `filter.<name>`: the settings of [kind], all optional.
class WoFilterCodec extends WoParamCodec<List<int>> {
  /// Creates the codec for the settings of [kind].
  const WoFilterCodec(this.kind);

  /// The filter.
  final WoFilterKind kind;

  @override
  List<WoParamSpec> get specs => <WoParamSpec>[
        for (final WoFilterSetting s in kind.settings)
          WoParamSpec(s.name, WoParamType.integer,
              required: false, minimum: s.minimum, maximum: s.maximum, description: s.description),
      ];

  @override
  List<int> decode(WoParamReader reader) =>
      <int>[for (final WoFilterSetting s in kind.settings) reader.optionalInteger(s.name) ?? s.value];

  @override
  Map<String, Object?> encode(List<int> params) =>
      <String, Object?>{for (final (int i, WoFilterSetting s) in kind.settings.indexed) s.name: params[i]};
}

/// The settings of a filter in the window of the image, below it: the image
/// shows the filter while the sliders move. Hidden until [open].
///
/// Not a dialog: that would cover the image, and it could not be scrolled.
/// Where there is room the sliders are side by side, else below each other.
///
/// ```dart
/// final WxFilterPanel panel = WxFilterPanel(frame, woFilterKinds.first,
///     onChanged: () => view.showFilter(panel.filter), onDone: (bool ok) {});
/// panel.open();
/// ```
class WxFilterPanel extends WxPanel {
  /// Creates the panel for [kind]. [onChanged] is called a moment after a
  /// slider has moved, [onDone] with OK (true) and Cancel.
  WxFilterPanel(WxWindow parent, this.kind, {required this.onChanged, required this.onDone}) : super(parent, -1) {
    final int id = _firstId + 10 * woFilterKinds.indexOf(kind);
    for (final (int i, WoFilterSetting s) in kind.settings.indexed) {
      final WxSlider slider = WxSlider(this, id + i, s.value, s.minimum, s.maximum, size: const WxSize(120, -1));
      final WxStaticText number = WxStaticText(this, -1, '${s.value}', size: const WxSize(40, -1));
      slider.bindSliderEvent((_) {
        number.setLabel('${slider.getValue()}');
        _changed();
      }, id + i);
      _sliders.add(slider);
      _numbers.add(number);
      final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
      row.add(WxStaticText(this, -1, woTr(s.label), size: const WxSize(84, -1)), flag: wxALIGN_CENTER_VERTICAL);
      row.add(slider, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 6);
      row.add(number, flag: wxALIGN_CENTER_VERTICAL);
      _row.add(_rows.addSizer(row, flag: wxEXPAND | wxLEFT | wxRIGHT, border: 6));
    }
    final WxBoxSizer buttons = WxBoxSizer(wxHORIZONTAL);
    for (final (int button, String label, bool isOk) in <(int, String, bool)>[
      (id + 8, woTr('OK'), true),
      (id + 9, woTr('Cancel'), false),
    ]) {
      final WxButton b = WxButton(this, button, label);
      b.bindButtonEvent((_) => onDone(isOk), button);
      buttons.add(b, flag: wxALIGN_CENTER_VERTICAL | wxALL, border: 4);
    }
    _sliderPart = _all.addSizer(_rows, flag: wxEXPAND | wxTOP | wxBOTTOM, border: 4);
    _buttons = _all.addSizer(buttons, flag: wxALIGN_RIGHT);
    setSizer(_all);
    show(show: false);
  }

  static const int _firstId = 5830;
  // what a slider with its texts and the two buttons need beside each other
  static const int _rowWidth = 290;
  static const int _buttonsWidth = 190;

  /// The filter that is set here.
  final WoFilterKind kind;

  /// Called when the values have changed.
  final void Function() onChanged;

  /// Called with OK (true) and Cancel (false).
  final void Function(bool ok) onDone;

  final List<WxSlider> _sliders = <WxSlider>[];
  final List<WxStaticText> _numbers = <WxStaticText>[];

  // all below each other at first
  final WxBoxSizer _all = WxBoxSizer(wxVERTICAL);
  final WxBoxSizer _rows = WxBoxSizer(wxVERTICAL);
  final List<WxSizerItem> _row = <WxSizerItem>[];
  late final WxSizerItem _sliderPart;
  late final WxSizerItem _buttons;
  Timer? _timer;
  int _pause = 20;

  /// The values of the settings, in their order.
  List<int> get values => <int>[for (final WxSlider s in _sliders) s.getValue()];

  /// The filter with these values.
  WoImageFilter get filter => kind.create(values);

  /// Shows the panel with the values of the beginning; its parent has to be
  /// laid out then.
  void open() {
    for (final (int i, WoFilterSetting s) in kind.settings.indexed) {
      _sliders[i].setValue(s.value);
      _numbers[i].setLabel('${s.value}');
    }
    show();
  }

  /// Hides the panel; its parent has to be laid out then.
  void hidePanel() {
    _stopTimer();
    show(show: false);
  }

  /// Arranges the parts for a window [width] pixels wide: the buttons beside
  /// the sliders if there is room, and the sliders beside each other. Returns
  /// whether that is new: then the parent has to be laid out.
  bool arrangeFor(int width) {
    int way(int needed) => width >= needed ? wxHORIZONTAL : wxVERTICAL;
    final int all = way(_rowWidth + _buttonsWidth);
    final int rows = way(_rowWidth * _sliders.length + _buttonsWidth);
    if (_all.getOrientation() == all && _rows.getOrientation() == rows) return false;
    _all.setOrientation(all);
    _rows.setOrientation(rows);
    // (they share the width, but not the height)
    int share(int way) => way == wxHORIZONTAL ? 1 : 0;
    _sliderPart.setProportion(share(all));
    for (final WxSizerItem item in _row) {
      item.setProportion(share(rows));
    }
    _buttons.setFlag(all == wxHORIZONTAL ? wxALIGN_CENTER_VERTICAL : wxALIGN_RIGHT);
    invalidateBestSize();
    layout();
    return true;
  }

  // Not with every event of a slider: while a preview is computed the window
  // stands still, it gets as much time for itself.
  void _changed() {
    _timer ??= Timer(Duration(milliseconds: _pause), () {
      _timer = null;
      final Stopwatch watch = Stopwatch()..start();
      onChanged();
      _pause = math.max(20, watch.elapsedMilliseconds);
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }
}
