// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The page of the start window with the settings of all programs.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../ribbon/main_ribbon.dart' show wxInterfaceFont;
import 'user_name.dart';

const int _border = 16;

/// The settings that concern all programs, in a notebook with a page for each
/// group: General, Fonts and, in a browser, Cloud services. What concerns one
/// document is set in its window.
///
/// ```dart
/// woStartPages.add(WoStartPage(title: woTrMark('Settings'), icon: 'file.settings',
///     build: WxSettingsPage.new, onChosen: (WxWindow page) => (page as WxSettingsPage).showSettings()));
/// ```
class WxSettingsPage extends WxPanel {
  /// Creates the page.
  WxSettingsPage(WxWindow parent) : super(parent, -1) {
    final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);
    final WxStaticText title = WxStaticText(this, -1, woTr('Settings'));
    title.setFont(wxInterfaceFont(16, bold: true));
    sizer.add(title, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    final WxNotebook groups = WxNotebook(this, -1);
    groups.addPage(_general = _WxGeneralSettings(groups), woTr('General'));
    groups.addPage(_WxFontSettings(groups), woTr('Fonts'));
    if (wxIsWeb()) groups.addPage(_cloud = _WxCloudSettings(groups), woTr('Cloud services'));
    sizer.add(groups, proportion: 1, flag: wxEXPAND | wxALL, border: _border);
    setSizer(sizer);
  }

  late final _WxGeneralSettings _general;
  _WxCloudSettings? _cloud;

  /// Shows the settings as they are now: they may have changed elsewhere.
  void showSettings() {
    unawaited(_general.showName());
    _cloud?.showStates();
  }
}

/// A page of the notebook: a column that scrolls, with texts as wide as it is.
abstract class _WxSettingsGroup extends WxScrolledWindow {
  _WxSettingsGroup(WxWindow parent) : super(parent, -1, style: wxBORDER_NONE | wxVSCROLL) {
    setScrollRate(0, 10);
    setSizer(sizer);
  }

  final WxBoxSizer sizer = WxBoxSizer(wxVERTICAL);

  /// Whether the window is gone, for what goes on later (see WoWindowGone).
  bool isGone = false;

  @override
  void dispose() {
    isGone = true;
    super.dispose();
  }

  WxStaticText addText(String text) {
    final WxStaticText label = WxStaticText(this, -1, text, style: wxST_WRAP);
    sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    return label;
  }

  void layoutTexts() {
    layout();
    fitInside();
  }
}

class _WxGeneralSettings extends _WxSettingsGroup {
  _WxGeneralSettings(super.parent) {
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(WxStaticText(this, -1, woTr('Your name:')), flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
    _name = WxTextCtrl(this, _nameId, size: const WxSize(240, -1));
    row.add(_name, flag: wxALIGN_CENTER_VERTICAL);
    sizer.addSizer(row, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    addText(woTr('It is written into comments that you add to a document.'));
    _name.bindTextEvent((_) {
      if (_showing) return;
      // (not for every letter)
      _typed = _name.getValue();
      _saving?.cancel();
      _saving = Timer(const Duration(milliseconds: 500), _save);
    }, _nameId);
  }

  static const int _nameId = 5980;

  late final WxTextCtrl _name;
  Timer? _saving;
  String _typed = '';
  bool _showing = false;

  Future<void> showName() async {
    await woLoadUserName();
    // (nor while the user is changing it)
    if (isGone || _saving != null) return;
    _showing = true;
    _name.changeValue(woUserName);
    _showing = false;
  }

  void _save() {
    _saving = null;
    unawaited(woSetUserName(_typed));
  }

  @override
  void dispose() {
    if (_saving != null) {
      _saving!.cancel();
      // (not lost when the window is closed right after typing)
      _save();
    }
    super.dispose();
  }
}

class _WxFontSettings extends _WxSettingsGroup {
  _WxFontSettings(super.parent) {
    final WxCheckBox embed = WxCheckBox(this, -1, woTr('Embed TrueType fonts in documents when saving'));
    embed.enable(enable: false);
    sizer.add(embed, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    addText(woTr('Not available yet. A document with its fonts will look the same on a computer that does not have '
        'them. Fonts that are already in a document are kept.'));
    addText(woTr('PDF files always contain the letters they use.'));
  }
}

/// The cloud services: those registered with [WxFileStore.register] can be
/// connected here, the others are shown as not available yet.
class _WxCloudSettings extends _WxSettingsGroup {
  _WxCloudSettings(super.parent) {
    addText(woTr('Open and save documents in a cloud service. You sign in at the service itself; '
        'WxOffice does not see your password.'));
    final Map<String, WxFileStore> known = <String, WxFileStore>{
      for (final WxFileStore store in WxFileStore.getRegistered()) store.getName(): store,
    };
    for (final String name in <String>{'Dropbox', 'OneDrive', ...known.keys}) {
      _addRow(name, known[name]);
    }
    _message = addText('');
  }

  static const int _firstId = 5981;

  final List<void Function()> _rows = <void Function()>[];
  late final WxStaticText _message;

  void _addRow(String name, WxFileStore? store) {
    final int id = _firstId + _rows.length;
    final WxStaticText state = WxStaticText(this, -1, '', size: const WxSize(160, -1));
    final WxButton button = WxButton(this, id, woTr('Connect'), size: const WxSize(110, -1));
    final WxBoxSizer row = WxBoxSizer(wxHORIZONTAL);
    row.add(WxStaticText(this, -1, name, size: const WxSize(120, -1)), flag: wxALIGN_CENTER_VERTICAL);
    row.add(state, flag: wxALIGN_CENTER_VERTICAL | wxRIGHT, border: 8);
    row.add(button, flag: wxALIGN_CENTER_VERTICAL);
    sizer.addSizer(row, flag: wxEXPAND | wxLEFT | wxRIGHT | wxTOP, border: _border);

    void show() {
      final bool possible = store != null && store.isAvailable();
      final bool connected = possible && !store.needsLogin();
      state.setLabel(!possible
          ? woTr('Not available yet')
          : connected
              ? woTr('Connected')
              : woTr('Not connected'));
      button.setLabel(connected ? woTr('Disconnect') : woTr('Connect'));
      button.enable(enable: possible);
    }

    button.bindButtonEvent((_) {
      if (store == null) return;
      if (store.needsLogin()) {
        // (at once: the browser opens the window only after a click)
        store.login((bool ok, String? error) {
          if (isGone) return;
          show();
          _showMessage(ok ? '' : error ?? woTr('The connection was not made.'));
        });
      } else {
        store.logout();
        show();
        _showMessage('');
      }
    }, id);
    _rows.add(show);
    show();
  }

  void _showMessage(String message) {
    _message.setLabel(message);
    layoutTexts();
  }

  void showStates() {
    for (final void Function() show in _rows) {
      show();
    }
  }
}
