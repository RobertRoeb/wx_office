// wxoffice: a .docx word processor and a paint program written with wxDart.

import 'dart:async';

import 'package:wx_dart/wx_dart.dart';

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/wo_writer.dart';

import 'paint_loader.dart';

/// The application object of wxoffice.
///
/// It starts with the start page ([WxStartFrame]). In wxDart Web a browser
/// tab opened by a program starts with it at once: the query `app=writer`
/// (with `doc=<number>`, the number of the new document) or `app=paint`
/// (with `size=<width>x<height>`); `page=open` shows the Open page of the
/// start page; `file=<key>` shows the file that another tab hands over
/// ([woOpenFileInNewTab]).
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
    woAppKinds.add(WoAppKind(
        id: 'writer',
        title: woTrMark('Writer'),
        subtitle: woTrMark('A new document'),
        icon: 'file.new',
        fileTypes: woTrMark('Word documents'),
        extensions: const <String>['docx'],
        newDocument: () async => WxMainFrame().show(),
        openFile: WxMainFrame.openFile,
        openRecovered: WxMainFrame.openRecovered,
        newPage: WxMainFrame.newPage));
    woAppKinds.add(WoAppKind(
        id: 'paint',
        title: woTrMark('Paint'),
        subtitle: woTrMark('A new image of 1024 × 768 pixels'),
        icon: 'paint.image',
        fileTypes: woTrMark('PNG images'),
        extensions: const <String>['png'],
        newDocument: () => _withPaint(() async => woNewPaintFrame().show()),
        openFile: (WxFileStoreFile file) => _withPaint(() => woOpenPaintFile(file)),
        openRecovered: (WoRecovered document) => _withPaint(() => woOpenRecoveredPaint(document))));
    woEditImage = (WoEmbeddedImage image) => _withPaint(() => woOpenEmbeddedImage(image));
    if (woAgentLink.isPossible) {
      woAgentGate = woAgentLink;
      woAgentLink
        ..createDocument = WxMainFrame.createForAgent
        ..createImage = woNewPaintForAgent
        ..imageCommands = woPaintCommandsForAgents;
      unawaited(woAgentLink.load());
      woStartPages.add(WoStartPage(
          title: woTrMark('AI agents'),
          icon: 'file.agents',
          build: WxAgentsPage.new,
          onChosen: (WxWindow page) => (page as WxAgentsPage).showAgents()));
    }
    woStartPages.add(WoStartPage(
        title: woTrMark('Settings'),
        icon: 'file.settings',
        build: WxSettingsPage.new,
        onChosen: (WxWindow page) => (page as WxSettingsPage).showSettings()));
    switch (_startApp) {
      case 'paint':
        _showNew(woNewPaintFrame(woPaintStartSize()));
      case 'writer':
        _showNew(WxMainFrame());
      default:
        final WxFileStoreFile? file = _file;
        if (file != null) {
          WxStartFrame.openAtStart(file);
          break;
        }
        WxStartFrame.showStart(openPage: Uri.base.queryParameters['page'] == WxStartFrame.openPageQuery);
    }
    return true;
  }

  // A browser tab that starts with a new document: if it was reloaded or came
  // back after a crash, the document in it before is offered in its place.
  void _showNew(WxFrame frame) {
    frame.show();
    if (!woTabCameBack) return;
    unawaited(woOfferRecovered(frame, open: (WoRecovered document) async {
      await woAppKind(document.kind)!.openRecovered!(document);
      frame.close();
    }));
  }

  // Runs [action] once the paint program is loaded (wxDart Web loads it
  // when it is first needed).
  Future<T> _withPaint<T>(Future<T> Function() action) {
    if (woPaintLoaded) return action();
    final Completer<void> loaded = Completer<void>();
    woLoadPaint(loaded.complete);
    return loaded.future.then((_) => action());
  }

  void _onQueryEndSession(WxCloseEvent event) {
    WxMainFrame.onQueryEndSession(event);
    if (woPaintLoaded) {
      woPaintQueryEndSession(event);
      // a modified image started the quit: the writer's windows close too
      if (woQuitPending) WxMainFrame.onQueryEndSession(event);
    }
    // the windows go now: the start page does not come back
    if (!event.canVeto() || !event.getVeto()) {
      woSessionEnding = true;
    }
  }
}

// The program a browser tab starts with (wxDart Web); a query `doc` alone
// is from wxoffice before the start page.
final String? _startApp = Uri.base.queryParameters['app'] ??
    (Uri.base.queryParameters.containsKey('doc') ? 'writer' : null);

// The file this browser tab was opened for.
WxFileStoreFile? _file;

Future<void> main() async {
  if (woTabExpectsFile) _file = await woFileForThisTab();
  // the window is made in onInit: the paint program must be there before
  if (_startApp == 'paint') {
    final Completer<void> loaded = Completer<void>();
    woLoadPaint(loaded.complete);
    await loaded.future;
  }
  final WxOfficeApp app = WxOfficeApp();
  app.run();
  app.dispose();
}
