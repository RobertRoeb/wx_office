// The paint program as a deferred library (wxDart Web).

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_paint/wo_paint.dart' deferred as paint;
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

bool _loaded = false;

/// Calls [then] once the paint program can be used (after its code has
/// been loaded).
void woLoadPaint(void Function() then) {
  if (_loaded) {
    then();
    return;
  }
  paint.loadLibrary().then((_) {
    _loaded = true;
    then();
  });
}

/// Whether the paint program can be used.
bool get woPaintLoaded => _loaded;

/// A paint window with a new image ([size]: width and height, or the
/// default size).
WxFrame woNewPaintFrame([(int, int)? size]) =>
    size == null ? paint.WxPaintFrame() : paint.WxPaintFrame(width: size.$1, height: size.$2);

/// See `WxPaintFrame.openFile`; the paint program must have been loaded.
Future<void> woOpenPaintFile(WxFileStoreFile file) => paint.WxPaintFrame.openFile(file);

/// See `WxPaintFrame.showClipboard`; the paint program must have been loaded.
Future<bool> woShowClipboardInPaint() => paint.WxPaintFrame.showClipboard();

/// See `WxPaintFrame.openEmbedded`; the paint program must have been loaded.
Future<WoImageEditor> woOpenEmbeddedImage(WoEmbeddedImage image) => paint.WxPaintFrame.openEmbedded(image);

/// See `WxPaintFrame.openRecovered`; the paint program must have been loaded.
Future<void> woOpenRecoveredPaint(WoRecovered document) => paint.WxPaintFrame.openRecovered(document);

/// See `WxPaintFrame.createForAgent` (never called: no agents in a browser).
WoAgentWindow woNewPaintForAgent(int width, int height) => paint.WxPaintFrame.createForAgent(width, height);

/// See `woPaintProgramCommands` of wo_paint (never called, as above).
List<WoCommand<Object>> woPaintCommandsForAgents() => paint.woPaintProgramCommands();

/// See `WxPaintFrame.onQueryEndSession`.
void woPaintQueryEndSession(WxCloseEvent event) => paint.WxPaintFrame.onQueryEndSession(event);

/// See `woPaintPageSize` of wo_paint.
(int, int)? woPaintStartSize() => paint.woPaintPageSize();
