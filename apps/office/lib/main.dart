// wxoffice: a .docx word processor written with wxDart.

import 'dart:async';

import 'package:wx_dart/wx_dart.dart';

import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/wo_writer.dart';

import 'paint_loader.dart';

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
    bindQueryEndSessionEvent(_onQueryEndSession);
    woNewDocumentKinds.add(WoNewDocumentKind(
        title: woTrMark('Blank image'),
        subtitle: woTrMark('A white picture of 1024 × 768 pixels'),
        icon: 'paint.image',
        create: (WxWindow parent) => _newImage()));
    if (_startsWithImage) {
      woNewPaintFrame(woPaintStartSize()).show();
      return true;
    }
    final WxMainFrame frame = WxMainFrame();
    frame.show();
    // not in a further browser tab with another document; when the window is
    // on the screen (wxDart Flutter has to build it first)
    if (!Uri.base.queryParameters.containsKey('doc')) {
      Timer(const Duration(milliseconds: 300), () => woShowWelcome(frame, frame.focusDocument));
    }
    return true;
  }

  // New image: a browser tab of its own in wxDart Web, otherwise a window
  // as the window model says
  void _newImage() {
    if (woWindowModel == WoWindowModel.browserTabs) {
      wxLaunchDefaultBrowser(Uri.base.replace(queryParameters: <String, String>{'app': 'paint'}).toString());
      return;
    }
    woLoadPaint(() => woNewPaintFrame().show());
  }

  void _onQueryEndSession(WxCloseEvent event) {
    WxMainFrame.onQueryEndSession(event);
    if (woPaintLoaded) {
      woPaintQueryEndSession(event);
    }
  }
}

// a browser tab opened by New image (wxDart Web)
final bool _startsWithImage = Uri.base.queryParameters['app'] == 'paint';

Future<void> main() async {
  // the window is made in onInit: the paint program must be there before
  if (_startsWithImage) {
    final Completer<void> loaded = Completer<void>();
    woLoadPaint(loaded.complete);
    await loaded.future;
  }
  final WxOfficeApp app = WxOfficeApp();
  app.run();
  app.dispose();
}
