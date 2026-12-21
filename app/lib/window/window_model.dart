// How documents map to windows on the platform wxoffice runs on.

import 'package:wx_dart/wx_dart.dart';

/// How documents are shown in windows. Every window shows one document; the
/// model decides what New, Open and Close do with the windows.
///
/// | Model | New / Open | Close | Default on |
/// | --- | --- | --- | --- |
/// | [windows] | a new window | closes the window; the application ends with the last one | wxDart Native (desktop) |
/// | [browserTabs] | a new browser tab | replaces the document by a new empty one | wxDart Web |
/// | [pages] | a page above the first window | closes the page | wxDart Flutter on the desktop (until Flutter has several windows) |
/// | [single] | replaces the document in the window | replaces the document by a new empty one | wxDart Flutter on Android and iOS |
///
/// The model can be chosen when building, for testing on any platform:
/// `--dart-define=WXOFFICE_WINDOWS=single` (Flutter, Native) or
/// `./web_build.sh -O2 -DWXOFFICE_WINDOWS=single` (Web).
enum WoWindowModel {
  /// One window per document.
  windows,

  /// One browser tab (an instance of wxoffice) per document.
  browserTabs,

  /// Further documents as pages above the first window.
  pages,

  /// Only one document: it is replaced.
  single;

  /// Whether Close keeps the window and shows a new empty document in it.
  bool get closeReplacesDocument => this == browserTabs || this == single;
}

/// The window model of this run, see [WoWindowModel].
final WoWindowModel woWindowModel = _chooseWindowModel();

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
  if (wxIsAndroid() || wxIsIOS()) {
    return WoWindowModel.single;
  }
  if (wxUsesFlutter()) {
    return WoWindowModel.pages;
  }
  return WoWindowModel.windows;
}
