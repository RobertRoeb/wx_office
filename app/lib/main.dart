// wxoffice: a .docx word processor written with wxDart.

import 'package:wx_dart/wx_dart.dart';

import 'main_frame.dart';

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
    return true;
  }
}

void main() {
  final WxOfficeApp app = WxOfficeApp();
  app.run();
  app.dispose();
}
