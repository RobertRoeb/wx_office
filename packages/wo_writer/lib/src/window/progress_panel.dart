// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// A row above the status bar that shows the progress of a long operation,
// with a button to cancel it.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// Shows the progress of one operation at a time: a text, a gauge and a
/// Cancel button. It is hidden until the operation has taken a moment, so
/// that short ones do not make the window flicker.
///
/// Not a modal dialog: wxDart Native runs no asynchronous Dart code while
/// one is shown, so the operation would stand still behind it.
class WxProgressPanel extends WxPanel {
  /// Creates the panel in [parent], hidden.
  WxProgressPanel(WxWindow parent) : super(parent, -1) {
    _text = WxStaticText(this, -1, '');
    _gauge = WxGauge(this, -1, _range);
    final WxButton cancel = WxButton(this, _cancelId, woTr('Cancel'));
    cancel.bindButtonEvent((_) => _cancel(), _cancelId);
    final WxBoxSizer sizer = WxBoxSizer(wxHORIZONTAL);
    sizer.add(_text, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxALL, border: 8);
    sizer.add(_gauge, flag: wxALIGN_CENTER_VERTICAL | wxALL, border: 8);
    sizer.add(cancel, flag: wxALIGN_CENTER_VERTICAL | wxALL, border: 6);
    setSizer(sizer);
    show(show: false);
  }

  static const int _cancelId = 5920;
  static const int _range = 1000;
  static const Duration _delay = Duration(milliseconds: 300);

  late final WxStaticText _text;
  late final WxGauge _gauge;
  Timer? _timer;
  static const int _updateMilliseconds = 100;
  final Stopwatch _sinceUpdate = Stopwatch();
  void Function()? _onCancel;

  /// Starts showing an operation as [text]; [onCancel] is called when the
  /// user cancels it.
  void begin(String text, void Function() onCancel) {
    _onCancel = onCancel;
    // room for the text on a phone
    _gauge.setMinSize(WxSize(wxTheApp.isTouch() ? 80 : 160, -1));
    _sinceUpdate.stop();
    setProgress(text, 0);
    _timer?.cancel();
    _timer = Timer(_delay, () => _setShown(true));
  }

  /// Shows [text] and the [fraction] done (0 to 1); ignored when the last
  /// one is not a tenth of a second old (in wxDart Flutter every change of
  /// a label builds the whole window again).
  void setProgress(String text, double fraction) {
    if (_sinceUpdate.isRunning && _sinceUpdate.elapsedMilliseconds < _updateMilliseconds) return;
    _sinceUpdate
      ..reset()
      ..start();
    _text.setLabel(text);
    _gauge.setValue((fraction * _range).round());
  }

  /// The operation has ended: hides the panel.
  void end() {
    _stopTimer();
    _onCancel = null;
    if (isShown()) _setShown(false);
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

  void _cancel() => _onCancel?.call();

  void _setShown(bool shown) {
    show(show: shown);
    getParent()?.layout();
  }
}
