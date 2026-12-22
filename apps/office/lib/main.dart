// wxoffice: a .docx word processor written with wxDart.

import 'dart:async';

import 'package:wx_dart/wx_dart.dart';

import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/wo_writer.dart';

/// The application object of wxoffice.
class WxOfficeApp extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    setAppDisplayName('wxoffice');
    // Numbers in the user interface as on the system ("2,50" in German).
    // This is not the language of the user interface (translations) nor
    // the language of a document.
    wxGetUILocale().useDefault();
    bindQueryEndSessionEvent(WxMainFrame.onQueryEndSession);
    final WxMainFrame frame = WxMainFrame();
    frame.show();
    // not in a further browser tab with another document; when the window is
    // on the screen (wxDart Flutter has to build it first)
    if (!Uri.base.queryParameters.containsKey('doc')) {
      Timer(const Duration(milliseconds: 300), () => woShowWelcome(frame, frame.focusDocument));
    }
    return true;
  }
}

void main() {
  final WxOfficeApp app = WxOfficeApp();
  app.run();
  app.dispose();
}
