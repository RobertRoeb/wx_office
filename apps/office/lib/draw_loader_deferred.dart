// The drawing program as a deferred library (wxDart Web).

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_draw/wo_draw.dart' deferred as draw;
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

bool _loaded = false;

/// Calls [then] once the drawing program can be used (after its code has
/// been loaded).
void woLoadDraw(void Function() then) {
  if (_loaded) {
    then();
    return;
  }
  draw.loadLibrary().then((_) {
    _loaded = true;
    then();
  });
}

/// Whether the drawing program can be used.
bool get woDrawLoaded => _loaded;

/// A drawing window with a new drawing ([size]: width and height, or the
/// default size).
WxFrame woNewDrawFrame([(int, int)? size]) =>
    size == null ? draw.WxDrawFrame() : draw.WxDrawFrame(width: size.$1, height: size.$2);

/// See `WxDrawFrame.openFile`; the drawing program must have been loaded.
Future<void> woOpenDrawFile(WxFileStoreFile file) => draw.WxDrawFrame.openFile(file);

/// See `WxDrawFrame.openEmbedded`; the drawing program must have been loaded.
Future<WoImageEditor> woOpenEmbeddedDrawing(WoEmbeddedImage drawing) => draw.WxDrawFrame.openEmbedded(drawing);

/// See `WxDrawFrame.openRecovered`; the drawing program must have been loaded.
Future<void> woOpenRecoveredDraw(WoRecovered document) => draw.WxDrawFrame.openRecovered(document);

/// See `WxDrawFrame.createForAgent` (never called: no agents in a browser).
WoAgentWindow woNewDrawForAgent(int width, int height) => draw.WxDrawFrame.createForAgent(width, height);

/// See `woDrawProgramCommands` of wo_draw (never called: no agents in a browser).
List<WoCommand<Object>> woDrawCommandsForAgents() => draw.woDrawProgramCommands();

/// See `WxDrawFrame.onQueryEndSession`.
void woDrawQueryEndSession(WxCloseEvent event) => draw.WxDrawFrame.onQueryEndSession(event);

/// See `woDrawPageSize` of wo_draw.
(int, int)? woDrawStartSize() => draw.woDrawPageSize();
