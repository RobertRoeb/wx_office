// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The own status bar of the main window: page, words, language, messages
// and zoom (fit width, buttons, slider, percentage; in touch mode three large buttons:
// fit width, smaller, larger). Not a WxStatusBar, because that cannot contain
// controls in all ports (see docs/DESIGN.md, item 13).

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

import '../agents/agent_link.dart';
import '../commands/editor_state.dart';
import '../commands/main_commands.dart';

/// The status bar at the bottom of the main window.
class WxOfficeStatusBar extends WxPanel {
  /// Creates the status bar in [parent], showing [state] and executing the
  /// zoom commands of [registry].
  WxOfficeStatusBar(WxWindow parent, this.registry, this.state) : super(parent, -1) {
    // a button: a click asks for the page to go to
    _page = WxButton(this, 5917, '', style: wxBORDER_NONE | wxBU_EXACTFIT);
    _page.setToolTip(woTr('Go to page'));
    _page.bindButtonEvent((_) => registry.executeById('view.ask_for_page'), 5917);
    _words = WxStaticText(this, -1, '');
    _language = WxStaticText(this, -1, woTr('English (United States)'));
    // while changes are recorded: a click ends that
    _tracking = WxButton(this, 5919, woTr('Track changes: on'), style: wxBORDER_NONE | wxBU_EXACTFIT);
    _tracking.setToolTip(woTr('Track changes'));
    _tracking.bindButtonEvent((_) => registry.executeById('review.track_changes'), 5919);
    _tracking.show(show: false);
    // where agents are possible: what they may do, a click changes it
    _agents = WxButton(this, 5918, '', style: wxBORDER_NONE | wxBU_EXACTFIT);
    _agents.setToolTip(woTr('AI agents'));
    _agents.bindButtonEvent((_) => _showAgentMenu(), 5918);
    _agents.show(show: false);
    _message = WxStaticText(this, -1, '');
    _zoom = WxStaticText(this, -1, '', size: const WxSize(48, -1), style: wxALIGN_CENTER_HORIZONTAL);

    final WxBoxSizer sizer = _row = WxBoxSizer(wxHORIZONTAL);
    sizer.add(_page, flag: wxALIGN_CENTER_VERTICAL | wxLEFT, border: 6);
    for (final WxStaticText text in <WxStaticText>[_words, _language]) {
      sizer.add(text, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    }
    sizer.add(_tracking, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    sizer.add(_agents, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    sizer.add(_message, proportion: 1, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 8);
    _slider = WxSlider(this, 5912, _sliderPosition(state.zoom), 0, 2 * _sliderMiddle, size: const WxSize(120, -1));
    _slider.setToolTip(woTr('Zoom'));
    _slider.bindSliderEvent(_onSlider, 5912);
    final WxBitmapButton fitWidth = _zoomButton('view.fit_width', 5916);
    final WxBitmapButton zoomOut = _zoomButton('view.zoom_out', 5910);
    final WxBitmapButton zoomIn = _zoomButton('view.zoom_in', 5911);
    sizer.add(fitWidth, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 6);
    sizer.add(zoomOut, flag: wxALIGN_CENTER_VERTICAL);
    sizer.add(_slider, flag: wxALIGN_CENTER_VERTICAL);
    sizer.add(zoomIn, flag: wxALIGN_CENTER_VERTICAL);
    _mouseParts = <WxWindow>[fitWidth, zoomOut, _slider, zoomIn];
    sizer.add(_zoom, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
    // for fingers: large buttons with room between them
    _touchParts = <WxWindow>[
      _zoomButton('view.fit_width', 5913, touch: true),
      _zoomButton('view.zoom_out', 5914, icon: 'view.minus', touch: true),
      _zoomButton('view.zoom_in', 5915, icon: 'view.plus', touch: true),
    ];
    for (final WxWindow button in _touchParts) {
      sizer.add(button, flag: wxALIGN_CENTER_VERTICAL | wxLEFT | wxRIGHT, border: 6);
    }
    _showParts(wxTheApp.isTouch());
    final WxBoxSizer outer = WxBoxSizer(wxVERTICAL);
    outer.addSizer(sizer, flag: wxEXPAND | wxTOP | wxBOTTOM, border: 2);
    setSizer(outer);
    registry.addStateListener(updateState);
    updateState();
    bindSizeEvent(_onSize);
    // sent too when touch mode changes, which can be after the size event
    bindSysColourChangedEvent((WxSysColourChangedEvent event) {
      if (wxTheApp.isTouch() != _touch) _arrange(getSize().x);
      event.skip();
    });
  }

  // The row of all parts.
  late final WxBoxSizer _row;

  // The zoom controls for the mouse and for fingers, see [WxApp.isTouch].
  late final List<WxWindow> _mouseParts;
  late final List<WxWindow> _touchParts;
  bool _touch = false;

  void _showParts(bool touch) {
    _touch = touch;
    // (messages are in an info bar then, see WxMainFrame.showMessage)
    if (touch) _message.setLabel('');
    for (final WxWindow w in _mouseParts) {
      w.show(show: !touch);
    }
    for (final WxWindow w in _touchParts) {
      w.show(show: touch);
    }
  }

  // The parts that are hidden, in this order, when the status bar is too
  // narrow for all of them (on a phone).
  List<WxWindow> get _optional =>
      _touch ? <WxWindow>[_language, _words, _zoom] : <WxWindow>[_language, _words, _slider];

  void _onSize(WxSizeEvent event) {
    _arrange(event.getSize().x);
    event.skip();
  }

  // Shows the parts for the current mode that fit into [width].
  void _arrange(int width) {
    // (touch mode may follow the width of the window)
    final bool touch = wxTheApp.isTouch();
    if (touch != _touch) {
      _zoom.show();
      _showParts(touch);
      // the height changes too
      invalidateBestSize();
      Timer.run(() => getParent()?.layout());
    }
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
  }

  /// The commands of the window.
  final WoCommandRegistry registry;

  /// The state shown.
  final WoEditorState state;

  late final WxButton _page;
  late final WxStaticText _words;
  late final WxStaticText _language;
  late final WxStaticText _message;
  late final WxButton _agents;
  late final WxButton _tracking;
  late final WxStaticText _zoom;
  late final WxSlider _slider;
  // The buttons with their command, icon and size of the icon.
  final List<(WxBitmapButton, WoCommand<Object>, String, int)> _buttons =
      <(WxBitmapButton, WoCommand<Object>, String, int)>[];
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

  WxBitmapButton _zoomButton(String commandId, int id, {String? icon, bool touch = false}) {
    final WoCommand<Object> command = registry.find(commandId)!;
    final String name = icon ?? command.icon ?? '';
    final int iconSize = touch ? 24 : 16;
    final WxBitmapButton button =
        WxBitmapButton(this, id, wxArtBitmap(name, iconSize),
            size: touch ? const WxSize(44, 40) : const WxSize(24, 22), style: wxBORDER_NONE);
    button.setToolTip(woTr(command.label));
    button.bindButtonEvent((_) => registry.executeById(commandId), id);
    _buttons.add((button, command, name, iconSize));
    return button;
  }

  /// Sets the icons again, in the colours of the current appearance.
  void makeIcons() {
    for (final (WxBitmapButton button, WoCommand<Object> _, String icon, int size) in _buttons) {
      button.setBitmap(wxArtBitmap(icon, size));
    }
  }

  /// Shows the current state.
  void updateState() {
    // while the layout runs, the number of pages so far with an ellipsis
    final String pages = state.layoutDone ? '${state.pageCount}' : '${state.pageCount}…';
    final String page =
        woTr('Page {page} of {pages}', args: <String, String>{'page': '${state.currentPage}', 'pages': pages});
    if (page != _page.getLabel()) {
      final int width = _page.getBestSize().x;
      _page.setLabel(page);
      _page.invalidateBestSize();
      if (_page.getBestSize().x != width) layout();
    }
    final bool tracking = registry.find('review.track_changes')?.isChecked ?? false;
    if (tracking != _tracking.isShown()) {
      _tracking.show(show: tracking);
      _arrange(getSize().x);
      layout();
    }
    _words.setLabel(woTr('{count} words', args: <String, String>{'count': '$_wordCount'}));
    _zoom.setLabel('${state.zoom} %');
    if (_sliderZoom(_slider.getValue()) != state.zoom) _slider.setValue(_sliderPosition(state.zoom));
    for (final (WxBitmapButton button, WoCommand<Object> command, String _, int _) in _buttons) {
      button.enable(enable: command.isEnabled);
    }
  }

  static const int _agentMenuId = 5920;

  // What agents may do can be chosen; files need folders, so they are in the dialog.
  void _showAgentMenu() {
    final WxMenu menu = WxMenu();
    int id = _agentMenuId;
    for (final String name in <String>['file.agents_off', 'file.agents_read', 'file.agents_edit']) {
      final WoCommand<Object> command = registry.find(name)!;
      final int item = id++;
      menu.appendCheckItem(item, woTr(command.label)).check(command.isChecked);
      menu.bindMenuEvent((_) => registry.executeById(name), item);
    }
    menu.appendSeparator();
    menu.appendItem(id, woTr('Files, folders and setup ...'));
    menu.bindMenuEvent((_) => registry.executeById('file.agents'), id);
    // (at the button, also if it was pressed with a key)
    final WxPoint place = _agents.getPosition();
    popupMenu(menu, pos: WxPoint(place.x, place.y + _agents.getSize().y));
  }

  /// Shows what agents may do in this window, null if they may not work in it.
  void showAgents(WoAccess? access) {
    _agents.setLabel(switch (access) {
      null => woTr('AI agents: off'),
      WoAccess.read => woTr('AI agents: read'),
      WoAccess.edit => woTr('AI agents: read and change'),
      WoAccess.files => woTr('AI agents: documents and files'),
    });
    _agents.invalidateBestSize();
    _agents.show(show: woAgentLink.isPossible);
    _arrange(getSize().x);
    layout();
  }

  /// Shows [text] until the next message.
  void showMessage(String text) {
    _text = text;
    _showText();
  }

  /// Shows [text] about the place of the caret while there is no message.
  void showPlace(String text) {
    if (text == _place) return;
    _place = text;
    _showText();
  }

  String _text = '';
  String _place = '';

  void _showText() => _message.setLabel(_text.isEmpty && !_touch ? _place : _text);
}
