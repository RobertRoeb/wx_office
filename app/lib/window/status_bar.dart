// The own status bar of the main window: page, words, language, messages
// and zoom (buttons, slider, percentage). Not a WxStatusBar, because that cannot contain controls in all
// ports (see docs/DESIGN.md, item 13).

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/art.dart';
import '../commands/editor_state.dart';
import '../commands/main_commands.dart';

/// The status bar at the bottom of the main window.
class WxOfficeStatusBar extends WxPanel {
  /// Creates the status bar in [parent], showing [state] and executing the
  /// zoom commands of [registry].
  WxOfficeStatusBar(WxWindow parent, this.registry, this.state) : super(parent, -1) {
    _page = WxStaticText(this, -1, '');
    _words = WxStaticText(this, -1, '');
    _language = WxStaticText(this, -1, woTr('English (United States)'));
    _message = WxStaticText(this, -1, '');
    _zoom = WxStaticText(this, -1, '', size: const WxSize(48, -1), style: wxALIGN_CENTER_HORIZONTAL);

    final WxBoxSizer sizer = _row = WxBoxSizer(wxHORIZONTAL);
    for (final WxStaticText text in <WxStaticText>[_page, _words, _language]) {
      sizer.add(text, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    }
    sizer.add(_message, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    _slider = WxSlider(this, 5912, _sliderPosition(state.zoom), 0, 2 * _sliderMiddle, size: const WxSize(120, -1));
    _slider.setToolTip(woTr('Zoom'));
    _slider.bindSliderEvent(_onSlider, 5912);
    sizer.add(_zoomButton('view.zoom_out', 5910), flag: wxALIGN_CENTER_VERTICAL);
    sizer.add(_slider, flag: wxALIGN_CENTER_VERTICAL);
    sizer.add(_zoomButton('view.zoom_in', 5911), flag: wxALIGN_CENTER_VERTICAL);
    sizer.add(_zoom, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
    final WxBoxSizer outer = WxBoxSizer(wxVERTICAL);
    outer.addSizer(sizer, flag: wxEXPAND | wxTOP | wxBOTTOM, border: 2);
    setSizer(outer);
    registry.addStateListener(updateState);
    updateState();
    bindSizeEvent(_onSize);
  }

  // The row of all parts.
  late final WxBoxSizer _row;

  // The parts that are hidden, in this order, when the status bar is too
  // narrow for all of them (on a phone).
  List<WxWindow> get _optional => <WxWindow>[_language, _words, _slider];

  void _onSize(WxSizeEvent event) {
    final int width = event.getSize().x;
    final List<bool> before = <bool>[for (final WxWindow w in _optional) w.isShown()];
    for (final WxWindow w in _optional) {
      w.show();
    }
    for (final WxWindow w in _optional) {
      if (_row.getMinSize().x <= width) break;
      w.show(show: false);
    }
    final List<bool> after = <bool>[for (final WxWindow w in _optional) w.isShown()];
    for (int i = 0; i < before.length; i++) {
      if (before[i] != after[i]) {
        layout();
        break;
      }
    }
    event.skip();
  }

  /// The commands of the window.
  final WoCommandRegistry registry;

  /// The state shown.
  final WoEditorState state;

  late final WxStaticText _page;
  late final WxStaticText _words;
  late final WxStaticText _language;
  late final WxStaticText _message;
  late final WxStaticText _zoom;
  late final WxSlider _slider;
  final List<(WxBitmapButton, WoCommand<Object>)> _buttons = <(WxBitmapButton, WoCommand<Object>)>[];
  int _wordCount = 0;

  /// Sets the number of words of the document.
  void setWordCount(int count) {
    _wordCount = count;
    updateState();
  }

  // The slider as in Word: 100 % in the middle, the zoom grows linearly
  // from the minimum to 100 % in the left half and from 100 % to the
  // maximum in the right half.
  static const int _sliderMiddle = 100;

  static int _sliderPosition(int zoom) => zoom <= 100
      ? ((zoom - woZoomMin) * _sliderMiddle / (100 - woZoomMin)).round().clamp(0, _sliderMiddle)
      : (_sliderMiddle + (zoom - 100) * _sliderMiddle / (woZoomMax - 100)).round().clamp(_sliderMiddle, 2 * _sliderMiddle);

  static int _sliderZoom(int position) => position <= _sliderMiddle
      ? (woZoomMin + position * (100 - woZoomMin) / _sliderMiddle).round()
      : (100 + (position - _sliderMiddle) * (woZoomMax - 100) / _sliderMiddle).round();

  void _onSlider(WxCommandEvent event) {
    final int zoom = _sliderZoom(_slider.getValue());
    if (zoom != state.zoom) registry.executeById('view.zoom', <String, Object?>{'percent': zoom});
  }

  WxBitmapButton _zoomButton(String commandId, int id) {
    final WoCommand<Object> command = registry.find(commandId)!;
    final WxBitmapButton button =
        WxBitmapButton(this, id, wxArtBitmap(command.icon ?? '', 16), size: const WxSize(24, 22), style: wxBORDER_NONE);
    button.setToolTip(woTr(command.label));
    button.bindButtonEvent((_) => registry.executeById(commandId), id);
    _buttons.add((button, command));
    return button;
  }

  /// Sets the icons again, in the colours of the current appearance.
  void makeIcons() {
    for (final (WxBitmapButton button, WoCommand<Object> command) in _buttons) {
      button.setBitmap(wxArtBitmap(command.icon ?? '', 16));
    }
  }

  /// Shows the current state.
  void updateState() {
    // while the layout runs, the number of pages so far with an ellipsis
    final String pages = state.layoutDone ? '${state.pageCount}' : '${state.pageCount}…';
    _page.setLabel(woTr('Page {page} of {pages}', args: <String, String>{'page': '${state.currentPage}', 'pages': pages}));
    _words.setLabel(woTr('{count} words', args: <String, String>{'count': '$_wordCount'}));
    _zoom.setLabel('${state.zoom} %');
    if (_sliderZoom(_slider.getValue()) != state.zoom) _slider.setValue(_sliderPosition(state.zoom));
    for (final (WxBitmapButton button, WoCommand<Object> command) in _buttons) {
      button.enable(enable: command.isEnabled);
    }
  }

  /// Shows [text] until the next message.
  void showMessage(String text) {
    _message.setLabel(text);
  }
}
