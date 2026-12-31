// The drawing program as part of the program (Flutter, Native).

import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_draw/wo_draw.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// Calls [then] once the drawing program can be used: at once here.
void woLoadDraw(void Function() then) => then();

/// Whether the drawing program can be used.
bool get woDrawLoaded => true;

/// A drawing window with a new drawing ([size]: width and height, or the
/// default size).
WxFrame woNewDrawFrame([(int, int)? size]) =>
    size == null ? WxDrawFrame() : WxDrawFrame(width: size.$1, height: size.$2);

/// See `WxDrawFrame.openFile`; the drawing program must have been loaded.
Future<void> woOpenDrawFile(WxFileStoreFile file) => WxDrawFrame.openFile(file);

/// See `WxDrawFrame.openEmbedded`; the drawing program must have been loaded.
Future<WoImageEditor> woOpenEmbeddedDrawing(WoEmbeddedImage drawing) => WxDrawFrame.openEmbedded(drawing);

/// See `WxDrawFrame.openRecovered`; the drawing program must have been loaded.
Future<void> woOpenRecoveredDraw(WoRecovered document) => WxDrawFrame.openRecovered(document);

/// See `WxDrawFrame.createForAgent`.
WoAgentWindow woNewDrawForAgent(int width, int height) => WxDrawFrame.createForAgent(width, height);

/// See `woDrawProgramCommands` of wo_draw.
List<WoCommand<Object>> woDrawCommandsForAgents() => woDrawProgramCommands();

/// See `WxDrawFrame.onQueryEndSession`.
void woDrawQueryEndSession(WxCloseEvent event) => WxDrawFrame.onQueryEndSession(event);

/// See `woDrawPageSize` of wo_draw.
(int, int)? woDrawStartSize() => woDrawPageSize();
