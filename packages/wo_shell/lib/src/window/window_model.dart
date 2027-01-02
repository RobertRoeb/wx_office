// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// How documents map to windows on the platform wxoffice runs on.

import 'package:wx_dart/wx_dart.dart';

import 'start_frame.dart';

/// How documents are shown in windows. Every window shows one document; the
/// model decides what New, Open and Close do with the windows.
///
/// | Model | New / Open | Close | Default on |
/// | --- | --- | --- | --- |
/// | [windows] | a new window | closes the window | wxDart Native |
/// | [browserTabs] | this window or a new browser tab, as the user chooses | closes the window | wxDart Web |
/// | [single] | replaces the document in the window, after closing it | closes the window | wxDart Flutter (until it has several windows) |
///
/// When the last document window has been closed, the start page
/// ([WxStartFrame]) is shown again. In [single] the programs offer no way
/// to another program: that goes through the start page.
///
/// The model can be chosen when building, for testing on any platform:
/// `--dart-define=WXOFFICE_WINDOWS=single` (Flutter, Native) or
/// `./web_build.sh -O2 -DWXOFFICE_WINDOWS=single` (Web).
enum WoWindowModel {
  /// One window per document.
  windows,

  /// One browser tab (an instance of wxoffice) per document.
  browserTabs,

  /// Only one document: it is replaced.
  single,
}

/// The window model of this run, see [WoWindowModel].
final WoWindowModel woWindowModel = _chooseWindowModel();

/// Whether New and Open offer a new browser tab as well as this window
/// (wxDart Web).
bool get woOffersTabs => woWindowModel == WoWindowModel.browserTabs;

WoWindowModel _chooseWindowModel() {
  const String chosen = String.fromEnvironment('WXOFFICE_WINDOWS');
  for (final WoWindowModel model in WoWindowModel.values) {
    if (model.name == chosen) {
      return model;
    }
  }
  if (wxIsWeb()) {
    return WoWindowModel.browserTabs;
  }
  if (wxUsesFlutter()) {
    return WoWindowModel.single;
  }
  return WoWindowModel.windows;
}
