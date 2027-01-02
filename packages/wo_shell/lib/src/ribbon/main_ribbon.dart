// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Builds the WxRibbonBar of a main window from the WoRibbonTab description
// and keeps its controls in step with the state of the commands.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/art.dart';
import 'gallery_popup.dart';
import 'ribbon_spec.dart';

/// Size of the icons of tool bars and small buttons, in DIPs.
const int wxSmallIconSize = 16;

/// Size of the icons of large buttons, in DIPs.
const int wxLargeIconSize = 32;

/// The ribbon of a main window.
///
/// Every control executes a command of [registry]; after every command (and
/// whenever [WoCommandRegistry.notifyStateChanged] is called) the controls
/// show the new state: enabled, toggled, colour, value.
///
/// ```dart
/// final WxMainRibbon ribbon = WxMainRibbon(frame, registry, woMainRibbonTabs(state));
/// ribbon.bar.setBackstage(backstage);
/// ribbon.realize();
/// ```
class WxMainRibbon {
  /// Builds the ribbon in [parent] with the [tabs].
  ///
  /// [onError] is called with the message of a [WoCommandException], e.g. for
  /// invalid input in a combo box.
  WxMainRibbon(WxWindow parent, this.registry, List<WoRibbonTab> tabs, {required this.onError, required this.onClicked})
      : bar = WxRibbonBar(parent,
            // the tab row also with one page: it has the File tab
            style: WxRibbonBarOption.showPageLabels |
                WxRibbonBarOption.alwaysShowTabs |
                WxRibbonBarOption.showPanelExtButtons |
                WxRibbonBarOption.showToggleButton) {
    for (final WoRibbonTab tab in tabs) {
      final WxRibbonPage page = WxRibbonPage(bar, label: woTr(tab.label));
      for (final WoRibbonGroup group in tab.groups) {
        _buildGroup(page, group);
      }
      final bool Function()? isShown = tab.isShown;
      if (isShown != null) {
        final int index = bar.getPageCount() - 1;
        bar.showPage(index, false);
        _contextual.add((index, isShown));
      }
    }
    registry.addStateListener(update);
    // The touch mode (larger controls) can change while running, e.g. when
    // the window becomes narrower than 700 pixels; then wxDart sends a
    // WxSysColourChangedEvent to all windows. Bound to the parent (the frame),
    // not to the bar, which has its own handler.
    parent.bindSysColourChangedEvent(_onSysColourChanged);
    parent.bindIdleEvent(_onIdle);
    // Bitmaps drawn by wxoffice (the style previews) are made for the device
    // pixel ratio at that time and are made again when it changes (wxDart Web:
    // browser zoom or another monitor; wxDart Native: another monitor).
    parent.bindDPIChangedEvent(_onDPIChanged);
  }

  // makes the bitmaps drawn by wxoffice again, for the current DPI
  final List<void Function()> _bitmapMakers = <void Function()>[];

  // make the icons again in the colours of the current appearance
  final List<void Function()> _iconMakers = <void Function()>[];
  String _iconForeground = wxArtForeground();

  /// Adds [make], which sets the icons of a part of the window (backstage,
  /// status bar) again. It is called when the appearance changed between
  /// light and dark (View → Interface theme or the system), because the
  /// icons are drawn in the colours of the appearance at the time.
  void addIconMaker(void Function() make) => _iconMakers.add(make);

  void _onDPIChanged(WxDPIChangedEvent event) {
    event.skip();
    for (final void Function() make in _bitmapMakers) {
      make();
    }
  }

  bool _touch = wxTheApp.isTouch();
  bool _arrangeAtIdle = false;
  // after a choice in a combo box, see [_buildCombo]
  bool _updateAtIdle = false;

  void _onSysColourChanged(WxSysColourChangedEvent event) {
    event.skip();
    final String foreground = wxArtForeground();
    if (foreground != _iconForeground) {
      _iconForeground = foreground;
      for (final void Function() make in _iconMakers) {
        make();
      }
      bar.refresh();
    }
    if (wxTheApp.isTouch() == _touch) {
      return;
    }
    _touch = wxTheApp.isTouch();
    _arrange();
    // wxDart Flutter knows the new size of a control in touch mode only after
    // it was built again, so arrange once more when that has happened.
    _arrangeAtIdle = true;
  }

  void _onIdle(WxIdleEvent event) {
    event.skip();
    if (_updateAtIdle) {
      _updateAtIdle = false;
      update();
    }
    if (!_arrangeAtIdle) {
      return;
    }
    _arrangeAtIdle = false;
    _arrange();
  }

  void _arrange() {
    for (final void Function() resize in _resizers) {
      resize();
    }
    for (final _ControlsPanel panel in _controlsPanels) {
      panel.arrange();
    }
    bar.realize();
    bar.getParent()?.layout();
  }

  /// The ribbon bar.
  final WxRibbonBar bar;

  /// The commands executed by the controls.
  final WoCommandRegistry registry;

  /// Called with the message of a failed command.
  final void Function(String message) onError;

  /// Called with the command after a button, a tool or a menu item has run
  /// it (not after the text fields and spin buttons, which keep the
  /// focus): the window may give the focus back to the document, as Word
  /// does.
  final void Function(String command) onClicked;

  int _nextId = 6000;
  final List<void Function()> _updaters = <void Function()>[];
  final List<_ControlsPanel> _controlsPanels = <_ControlsPanel>[];

  /// Set the size of controls whose size depends on the touch mode.
  final List<void Function()> _resizers = <void Function()>[];

  int _newId() => _nextId++;

  /// Sets the art provider, sizes the groups and lays out the ribbon. Call
  /// once after the backstage was set, and again after changing the art
  /// provider.
  void realize() {
    bar.setArtProvider(WxRibbonMSOArtProvider());
    for (final void Function() resize in _resizers) {
      resize();
    }
    for (final _ControlsPanel panel in _controlsPanels) {
      panel.arrange();
    }
    bar.realize();
    update();
  }

  // The contextual tabs: index of the page, whether it is to be shown.
  final List<(int, bool Function())> _contextual = <(int, bool Function())>[];
  // The page to go back to when a contextual tab goes.
  int _pageBefore = 0;

  // Shows and hides the contextual tabs. A tab that comes up does not
  // become the active one, as in Word.
  void _updateTabs() {
    bool changed = false;
    final int active = bar.getActivePage();
    if (active >= 0 && !_contextual.any(((int, bool Function()) c) => c.$1 == active)) _pageBefore = active;
    for (final (int index, bool Function() isShown) in _contextual) {
      final bool show = isShown();
      if (show == bar.isPageShown(index)) continue;
      changed = true;
      if (!show && bar.getActivePage() == index) bar.setActivePage(_pageBefore);
      bar.showPage(index, show);
    }
    if (changed) bar.realize();
  }

  /// Shows the current state of the commands in all controls, and the
  /// contextual tabs.
  void update() {
    _updateTabs();
    for (final void Function() updater in _updaters) {
      updater();
    }
  }

  // ---- Executing ----

  WoCommand<Object> _command(String id) {
    final WoCommand<Object>? command = registry.find(id);
    if (command == null) {
      throw WoCommandException('ribbon: unknown command "$id"');
    }
    return command;
  }

  void _execute(String command, [Map<String, Object?> params = const <String, Object?>{}]) {
    try {
      registry.executeById(command, params);
    } on WoCommandException catch (e) {
      onError(e.message);
    }
  }

  // A button, tool or menu item: the command, then [onClicked].
  void _click(String command, [Map<String, Object?> params = const <String, Object?>{}]) {
    void run() {
      _execute(command, params);
      onClicked(command);
    }

    // a dialog opens after the popup of a small group has gone, which would
    // cover it on a phone (the button in it is still handling its click)
    if (registry.find(command)?.use == WoCommandUse.user && bar.dismissExpandedPanel()) {
      Timer.run(run);
    } else {
      run();
      _chosen();
    }
  }

  // Something was chosen in the ribbon: on a touch device the popup of a small
  // group, which covers much of the document, closes. With a mouse it stays
  // open for the next choice. (Later: the control is still handling its click.)
  void _chosen() {
    if (wxTheApp.isTouch()) Timer.run(bar.dismissExpandedPanel);
  }

  String _tooltip(WoCommand<Object> command) {
    final WoShortcut? shortcut = command.shortcut;
    final String label = woTr(command.label);
    return shortcut == null ? label : '$label (${shortcut.label(mac: wxTheApp.usesCommandKey())})';
  }

  WxBitmapBundle _icon(WoCommand<Object> command, int size, {String? colour, bool disabled = false}) =>
      wxArtBitmap(command.icon ?? '', size, colour: colour, disabled: disabled);

  // ---- Menus ----

  /// Creates the menu items of [entries] once and returns a function that
  /// builds a fresh menu for each popup.
  WxMenu Function() _menuFactory(List<WoMenuEntry> entries) {
    final WxWindow top = _topLevel();
    final List<(int, WoMenuEntry)> items = <(int, WoMenuEntry)>[];
    for (final WoMenuEntry entry in entries) {
      if (entry.isSeparator) {
        items.add((-1, entry));
        continue;
      }
      final int id = _newId();
      items.add((id, entry));
      top.bindMenuEvent((_) => _click(entry.command, entry.params), id);
    }
    return () {
      final WxMenu menu = WxMenu();
      for (final (int id, WoMenuEntry entry) in items) {
        if (entry.isSeparator) {
          menu.appendSeparator();
        } else if (entry.isChecked case final bool Function() isChecked) {
          menu.appendCheckItem(id, woTr(entry.label ?? _command(entry.command).label)).check(isChecked());
        } else {
          menu.appendItem(id, woTr(entry.label ?? _command(entry.command).label));
        }
      }
      return menu;
    };
  }

  WxWindow _topLevel() {
    WxWindow window = bar;
    WxWindow? parent = window.getParent();
    while (parent != null) {
      window = parent;
      parent = window.getParent();
    }
    return window;
  }

  // ---- Groups ----

  void _buildGroup(WxRibbonPage page, WoRibbonGroup group) {
    final String? iconName = group.icon ?? _firstIcon(group.block);
    final WxRibbonPanel panel = WxRibbonPanel(page,
        label: woTr(group.label), minimisedIcon: wxArtBitmap(iconName ?? '', wxSmallIconSize));
    _iconMakers.add(() => panel.setMinimisedIcon(wxArtBitmap(iconName ?? '', wxSmallIconSize)));
    switch (group.block) {
      case final WoRibbonTools tools:
        _buildTools(panel, tools.groups, tools.rows);
      case final WoRibbonButtons buttons:
        _buildButtons(panel, buttons);
      case final WoRibbonControls controls:
        _buildControls(panel, controls);
      case final WoRibbonGalleryBlock gallery:
        _buildGallery(panel, gallery);
    }
  }

  String? _firstIcon(WoRibbonBlock block) {
    final List<WoRibbonButton> buttons = switch (block) {
      WoRibbonTools(:final List<List<WoRibbonButton>> groups) => groups.expand((List<WoRibbonButton> g) => g).toList(),
      WoRibbonButtons(:final List<WoRibbonButton> buttons) => buttons,
      WoRibbonControls(:final List<List<WoRibbonItem>> rows) =>
        rows.expand((List<WoRibbonItem> r) => r).whereType<WoRibbonButton>().toList(),
      WoRibbonGalleryBlock() => <WoRibbonButton>[],
    };
    return buttons.isEmpty ? null : registry.find(buttons.first.command)?.icon;
  }

  WxRibbonToolBar _buildTools(WxWindow parent, List<List<WoRibbonButton>> groups, int rows) {
    final WxRibbonToolBar toolBar = WxRibbonToolBar(parent);
    for (int g = 0; g < groups.length; g++) {
      if (g > 0) {
        toolBar.addSeparator();
      }
      for (final WoRibbonButton button in groups[g]) {
        _addTool(toolBar, button);
      }
    }
    toolBar.setRows(rows, rows);
    return toolBar;
  }

  void _addTool(WxRibbonToolBar toolBar, WoRibbonButton button) {
    final WoCommand<Object> command = _command(button.command);
    final int id = _newId();
    final String Function()? colour = button.colour;
    final WxBitmapBundle icon = _icon(command, wxSmallIconSize, colour: colour?.call());
    final String tooltip = _tooltip(command);
    if (button.menu.isEmpty) {
      if (command.isToggle) {
        toolBar.addToggleTool(id, icon, helpString: tooltip);
      } else {
        toolBar.addTool(id, icon, helpString: tooltip);
      }
      toolBar.bindRibbonToolBarClickedEvent((_) => _click(button.command), id);
    } else {
      final WxMenu Function() menu = _menuFactory(button.menu);
      final Map<String, Object?> Function()? mainParams = button.mainParams;
      if (mainParams != null) {
        toolBar.addHybridTool(id, icon, helpString: tooltip);
        toolBar.bindRibbonToolBarClickedEvent((_) => _click(button.command, mainParams()), id);
      } else {
        toolBar.addDropdownTool(id, icon, helpString: tooltip);
      }
      toolBar.bindRibbonToolBarDropdownClickedEvent((WxRibbonToolBarEvent event) => event.popupMenu(menu()), id);
    }
    toolBar.setToolDisabledBitmap(id, _icon(command, wxSmallIconSize, colour: colour?.call(), disabled: true));

    _iconMakers.add(() {
      final WxBitmapBundle icon = _icon(command, wxSmallIconSize, colour: colour?.call());
      toolBar.setToolNormalBitmap(id, icon);
      toolBar.setToolDisabledBitmap(id, _icon(command, wxSmallIconSize, colour: colour?.call(), disabled: true));
    });

    bool? enabled;
    bool? checked;
    String? shownColour = colour?.call();
    _updaters.add(() {
      final bool e = command.isEnabled;
      if (e != enabled) {
        enabled = e;
        toolBar.enableTool(id, e);
      }
      if (command.isToggle) {
        final bool c = command.isChecked;
        if (c != checked) {
          checked = c;
          toolBar.toggleTool(id, c);
        }
      }
      if (colour != null && colour() != shownColour) {
        shownColour = colour();
        toolBar.setToolNormalBitmap(id, _icon(command, wxSmallIconSize, colour: shownColour));
      }
    });
  }

  void _buildButtons(WxRibbonPanel panel, WoRibbonButtons spec) {
    final WxRibbonButtonBar buttonBar = WxRibbonButtonBar(panel);
    for (final WoRibbonButton button in spec.buttons) {
      final WoCommand<Object> command = _command(button.command);
      final int id = _newId();
      final String Function()? colour = button.colour;
      WxBitmapBundle large() => _icon(command, wxLargeIconSize, colour: colour?.call());
      WxBitmapBundle small() => _icon(command, wxSmallIconSize, colour: colour?.call());
      final Map<String, Object?> Function()? mainParams = button.mainParams;
      final int kind = button.menu.isEmpty
          ? (command.isToggle ? WxRibbonButtonKind.toggle : WxRibbonButtonKind.normal)
          : (mainParams != null ? WxRibbonButtonKind.hybrid : WxRibbonButtonKind.dropdown);
      buttonBar.addButton(id, woTr(command.label), spec.small ? null : large(),
          bitmapSmall: small(), kind: kind, helpString: _tooltip(command));
      if (spec.small) {
        buttonBar.setButtonMaxSizeClass(id, WxRibbonButtonBarButtonState.medium);
      }
      if (button.menu.isEmpty) {
        buttonBar.bindRibbonButtonBarClickedEvent((_) => _click(button.command), id);
      } else {
        final WxMenu Function() menu = _menuFactory(button.menu);
        if (mainParams != null) {
          buttonBar.bindRibbonButtonBarClickedEvent((_) => _click(button.command, mainParams()), id);
        }
        buttonBar.bindRibbonButtonBarDropdownClickedEvent(
            (WxRibbonButtonBarEvent event) => event.popupMenu(menu()), id);
      }

      _iconMakers.add(() => buttonBar.setButtonIcon(id, spec.small ? null : large(), bitmapSmall: small()));

      bool? enabled;
      bool? checked;
      String? shownColour = colour?.call();
      _updaters.add(() {
        final bool e = command.isEnabled;
        if (e != enabled) {
          enabled = e;
          buttonBar.enableButton(id, e);
        }
        if (command.isToggle) {
          final bool c = command.isChecked;
          if (c != checked) {
            checked = c;
            buttonBar.toggleButton(id, c);
          }
        }
        if (colour != null && colour() != shownColour) {
          shownColour = colour();
          buttonBar.setButtonIcon(id, spec.small ? null : large(), bitmapSmall: small());
        }
      });
    }
  }

  void _buildControls(WxRibbonPanel panel, WoRibbonControls spec) {
    final List<List<WxWindow>> rows = <List<WxWindow>>[];
    for (final List<WoRibbonItem> items in spec.rows) {
      final List<WxWindow> row = <WxWindow>[];
      List<WoRibbonButton> pendingTools = <WoRibbonButton>[];
      void flushTools() {
        if (pendingTools.isNotEmpty) {
          row.add(_buildTools(panel, <List<WoRibbonButton>>[pendingTools], 1));
          pendingTools = <WoRibbonButton>[];
        }
      }

      for (final WoRibbonItem item in items) {
        switch (item) {
          case final WoRibbonButton button:
            pendingTools.add(button);
          case final WoRibbonCombo combo:
            flushTools();
            if (combo.hasLabel) row.add(WxStaticText(panel, -1, woTr(_command(combo.command).label)));
            row.add(_buildCombo(panel, combo));
          case final WoRibbonSpin spin:
            flushTools();
            row.addAll(_buildSpin(panel, spin));
          case final WoRibbonCheck check:
            flushTools();
            row.add(_buildCheck(panel, check));
        }
      }
      flushTools();
      rows.add(row);
    }
    _controlsPanels.add(_ControlsPanel(panel, rows, columns: spec.columns));
  }

  WxComboBox _buildCombo(WxWindow parent, WoRibbonCombo spec) {
    final WoCommand<Object> command = _command(spec.command);
    final int id = _newId();
    final WxComboBox combo =
        WxComboBox(parent, id, value: spec.value(), choices: spec.choices, style: wxTE_PROCESS_ENTER);
    // as wide as its longest text, with the decoration of the current mode
    void resize() {
      final WxSize size = combo.getSizeFromText(spec.sizeText);
      combo.setMinSize(size);
      combo.setSize(size);
    }

    resize();
    _resizers.add(resize);
    combo.setToolTip(_tooltip(command));
    // The command may update the ribbon several times, at first with the value
    // before. The combo box is left alone until it is done: Windows is still
    // closing the list, and a text set now would leave it empty in the end.
    bool isApplying = false;
    void update() {
      if (isApplying) return;
      final String value = spec.value();
      if (combo.getValue() != value) {
        combo.setValue(value);
      }
      combo.enable(enable: command.isEnabled);
    }

    void apply() {
      isApplying = true;
      try {
        final Map<String, Object?>? params = spec.toParams(combo.getValue());
        if (params == null) {
          onError(woTr('Invalid value: {value}', args: <String, String>{'value': combo.getValue()}));
        } else {
          _execute(spec.command, params);
          _chosen();
        }
      } finally {
        isApplying = false;
      }
    }

    combo.bindComboboxEvent((_) {
      apply();
      _updateAtIdle = true; // after the list has closed
    }, id);
    combo.bindTextEnterEvent((_) {
      apply();
      update();
    }, id);
    _updaters.add(update);
    return combo;
  }

  List<WxWindow> _buildSpin(WxWindow parent, WoRibbonSpin spec) {
    final WoCommand<Object> command = _command(spec.command);
    final int id = _newId();
    final WxStaticBitmap icon = WxStaticBitmap(parent, -1, _icon(command, wxSmallIconSize));
    _iconMakers.add(() => icon.setBitmap(_icon(command, wxSmallIconSize)));
    final WxStaticText label = WxStaticText(parent, -1, woTr(command.label));
    final WxSpinCtrlDouble spin = WxSpinCtrlDouble(parent, id, '',
        size: const WxSize(80, -1), min: 0, max: 55.87, initial: spec.valueCm(), inc: 0.1);
    spin.setDigits(2);
    spin.setToolTip(_tooltip(command));
    spin.bindSpinCtrlDoubleEvent((WxSpinDoubleEvent event) => _execute(spec.command, spec.toParams(spin.getValue())), id);
    _updaters.add(() {
      final double value = spec.valueCm();
      if ((spin.getValue() - value).abs() > 0.005) {
        spin.setValue(value);
      }
    });
    return <WxWindow>[icon, label, spin];
  }

  WxCheckBox _buildCheck(WxWindow parent, WoRibbonCheck spec) {
    final WoCommand<Object> command = _command(spec.command);
    final int id = _newId();
    final WxCheckBox check = WxCheckBox(parent, id, woTr(command.label));
    check.bindCheckboxEvent((_) {
      _execute(spec.command);
      _chosen();
    }, id);
    _updaters.add(() {
      if (check.getValue() != command.isChecked) {
        check.setValue(command.isChecked);
      }
      check.enable(enable: command.isEnabled);
    });
    return check;
  }

  void _buildGallery(WxRibbonPanel panel, WoRibbonGalleryBlock spec) {
    final int id = _newId();
    final WxRibbonGallery gallery = WxRibbonGallery(panel, id: id);
    final List<WxRibbonGalleryItem> items = <WxRibbonGalleryItem>[];
    final List<WxBitmapBundle> previews = <WxBitmapBundle>[];
    final List<String> labels = <String>[];
    Object? version = spec.version?.call();
    // The previews depend on the DPI: the gallery is filled again with new
    // ones when it changes (WxRibbonGallery cannot replace an item's bitmap).
    final List<int> ids = <int>[for (final WoMenuEntry _ in spec.entries) _newId()];
    void fill() {
      final WxRibbonGalleryItem? selected = gallery.getSelection();
      final int selectedIndex = selected == null ? -1 : items.indexOf(selected);
      gallery.clear();
      items.clear();
      previews.clear();
      labels.clear();
      for (int i = 0; i < spec.entries.length; i++) {
        final WoMenuEntry entry = spec.entries[i];
        final String label = woTr(entry.label ?? _command(entry.command).label);
        final WxBitmapBundle preview = spec.preview?.call(entry) ?? wxStylePreview(label, i);
        previews.add(preview);
        labels.add(label);
        items.add(gallery.append(preview, ids[i], label: label, clientData: entry));
      }
      if (selectedIndex >= 0) {
        gallery.setSelection(items[selectedIndex]);
      }
      gallery.refresh();
    }

    fill();
    _bitmapMakers.add(fill);
    gallery.bindRibbonGalleryClickedEvent((WxRibbonGalleryEvent event) {
      final Object? entry = event.getGalleryItem()?.getClientData();
      if (entry is WoMenuEntry) {
        _click(entry.command, entry.params);
      }
    }, id);
    // the extension button
    gallery.bindButtonEvent((_) {
      final WxPoint at = gallery.clientToScreen(WxPoint(0, 0));
      final WxWindow? parent = gallery.getParent();
      // The popup of a group folded up gives way to the list (wxDart Flutter
      // shows one popup at a time).
      if (parent is WxRibbonPanel) parent.hideExpanded();
      final String selected = spec.selected();
      wxShowGalleryPopup(_topLevel(), at, previews, labels,
          columns: spec.columns,
          selected: spec.entries.indexWhere((WoMenuEntry e) => e.params['name'] == selected), onChosen: (int index) {
        final WoMenuEntry entry = spec.entries[index];
        _click(entry.command, entry.params);
      });
    }, id);
    _updaters.add(() {
      final Object? now = spec.version?.call();
      if (now != null && now != version) {
        version = now;
        fill();
        gallery.layout(); // places the new items
      }
      // no entry selected where the selection has another style or several
      final String selected = spec.selected();
      WxRibbonGalleryItem? item;
      for (int i = 0; i < spec.entries.length; i++) {
        if (spec.entries[i].params['name'] == selected) item = items[i];
      }
      if (!identical(gallery.getSelection(), item)) {
        gallery.setSelection(item);
        gallery.ensureVisible(item);
      }
    });
  }
}

/// A group with rows of ordinary controls. The controls are placed here
/// relative to each other; WxRibbonPanel takes its size from the rectangle
/// around them (no sizer, which wxDart Flutter cannot measure).
class _ControlsPanel {
  _ControlsPanel(this.panel, this.rows, {required this.columns});

  final WxRibbonPanel panel;
  final List<List<WxWindow>> rows;
  final bool columns;

  static const int _gap = 4;
  static const int _rowGap = 3;

  WxSize _sizeOf(WxWindow window) {
    if (window is WxRibbonToolBar) {
      window.realize();
      return window.getMinSize();
    }
    // the size set for it or its best size, which follows the touch mode;
    // else the size once built (wxDart Flutter knows the size of a control
    // in touch mode only after it is built)
    final WxSize min = window.getEffectiveMinSize();
    if (min.x > 0 && min.y > 0) {
      return min;
    }
    return window.getSize();
  }

  int _rowHeight(List<WxWindow> row) =>
      row.fold<int>(0, (int h, WxWindow w) => _sizeOf(w).y > h ? _sizeOf(w).y : h);

  /// Width of each column if the controls are aligned in columns.
  List<int> _columnWidths() {
    final List<int> widths = <int>[];
    for (final List<WxWindow> row in rows) {
      for (int i = 0; i < row.length; i++) {
        final int w = _sizeOf(row[i]).x;
        if (i >= widths.length) {
          widths.add(w);
        } else if (w > widths[i]) {
          widths[i] = w;
        }
      }
    }
    return widths;
  }

  /// Places the controls in rows (and columns) relative to each other. The
  /// panel takes its size from the rectangle around them and moves them into
  /// its client area when the ribbon is realized.
  void arrange() {
    final List<int>? widths = columns ? _columnWidths() : null;
    int y = _rowGap;
    for (final List<WxWindow> row in rows) {
      final int h = _rowHeight(row);
      int x = _gap;
      for (int i = 0; i < row.length; i++) {
        final WxSize size = _sizeOf(row[i]);
        final WxWindow window = row[i];
        if (window is WxRibbonToolBar) {
          window.setPositionAndSize(x, y + (h - size.y) ~/ 2, size.x, size.y);
        } else {
          // Only the position: the size of ordinary controls stays as created
          // (wxDart Flutter lays them out in their natural size).
          window.setPosition(WxPoint(x, y + (h - size.y) ~/ 2));
        }
        x += (widths?[i] ?? size.x) + _gap;
      }
      y += h + _rowGap;
    }
  }
}

/// The font of the controls ([wxNORMAL_FONT]) in [pointSize], for headings
/// and labels. A `WxFont` without a face name is Arial in wxDart Native on
/// Windows, not the font of the controls (Segoe UI).
///
/// ```dart
/// heading.setFont(wxInterfaceFont(16, bold: true));
/// ```
WxFont wxInterfaceFont(double pointSize, {bool bold = false}) {
  final WxFont font = wxNORMAL_FONT.scaled(pointSize / wxNORMAL_FONT.getPointSize());
  return bold ? font.bold() : font;
}

/// Width of the preview of a gallery entry, in DIPs.
const int wxPreviewWidth = 64;

/// Height of the preview of a gallery entry, in DIPs.
const int wxPreviewHeight = 40;

/// A preview of the paragraph style [label] for the style gallery: "AaBbCc"
/// in the style's font and the name below. [index] selects the look.
WxBitmapBundle wxStylePreview(String label, int index) => wxPreviewBitmap((WxDC dc) {
      final (double size, int weight, int style, WxColour colour) = switch (index) {
        2 => (12.0, wxFONTWEIGHT_BOLD, wxFONTSTYLE_NORMAL, WxColour(0x2f, 0x54, 0x96)),
        3 || 4 => (11.0, wxFONTWEIGHT_BOLD, wxFONTSTYLE_NORMAL, WxColour(0x2f, 0x54, 0x96)),
        5 => (14.0, wxFONTWEIGHT_NORMAL, wxFONTSTYLE_NORMAL, WxColour(0, 0, 0)),
        6 => (10.0, wxFONTWEIGHT_NORMAL, wxFONTSTYLE_NORMAL, WxColour(0x59, 0x59, 0x59)),
        7 => (10.0, wxFONTWEIGHT_NORMAL, wxFONTSTYLE_ITALIC, WxColour(0x40, 0x40, 0x40)),
        _ => (10.0, wxFONTWEIGHT_NORMAL, wxFONTSTYLE_NORMAL, WxColour(0, 0, 0)),
      };
      WxFont fontOf(double size) => WxFont(size, family: wxFONTFAMILY_SWISS, weight: weight, style: style);
      dc.setFont(fontOf(size));
      // A point is larger than a pixel in wxDart Native on Windows and Linux:
      // smaller where the text is too wide for the picture.
      final int width = dc.getTextExtent('AaBbCc').x;
      const int room = wxPreviewWidth - 2 * 4;
      if (width > room) dc.setFont(fontOf(size * room / width));
      dc.setTextForeground(colour);
      dc.drawText('AaBbCc', 4, 2);
      dc.setFont(wxInterfaceFont(7));
      dc.setTextForeground(WxColour(0x40, 0x40, 0x40));
      dc.drawText(label, 4, wxPreviewHeight - 13);
    });

/// A bitmap for the preview of a gallery entry, [wxPreviewWidth] ×
/// [wxPreviewHeight] DIPs: [draw] draws it in DIPs on white.
WxBitmapBundle wxPreviewBitmap(void Function(WxDC dc) draw) {
  const int width = wxPreviewWidth;
  const int height = wxPreviewHeight;
  final double scale = wxTheApp.getTopWindow()?.getDPIScaleFactor() ?? 1.0;
  final WxMemoryDC dc = WxMemoryDC((width * scale).round(), (height * scale).round());
  dc.setUserScale(scale, scale);
  // WxDC.setBackground()/clear() exist only in wxDart Web so far.
  dc.setPen(wxTRANSPARENT_PEN);
  dc.setBrush(wxWHITE_BRUSH);
  dc.drawRectangle(0, 0, width, height);
  draw(dc);
  final WxBitmap bitmap = dc.getBitmap();
  bitmap.setScaleFactor(scale);
  return WxBitmapBundle.fromBitmap(bitmap);
}
