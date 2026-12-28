// The paint program as part of the program (Flutter, Native).

import 'package:wo_paint/wo_paint.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

/// Calls [then] once the paint program can be used: at once here.
void woLoadPaint(void Function() then) => then();

/// Whether the paint program can be used.
bool get woPaintLoaded => true;

/// A paint window with a new image ([size]: width and height, or the
/// default size).
WxFrame woNewPaintFrame([(int, int)? size]) =>
    size == null ? WxPaintFrame() : WxPaintFrame(width: size.$1, height: size.$2);

/// See `WxPaintFrame.openFile`; the paint program must have been loaded.
Future<void> woOpenPaintFile(WxFileStoreFile file) => WxPaintFrame.openFile(file);

/// See `WxPaintFrame.openEmbedded`; the paint program must have been loaded.
Future<WoImageEditor> woOpenEmbeddedImage(WoEmbeddedImage image) => WxPaintFrame.openEmbedded(image);

/// See `WxPaintFrame.openRecovered`; the paint program must have been loaded.
Future<void> woOpenRecoveredPaint(WoRecovered document) => WxPaintFrame.openRecovered(document);

/// See `WxPaintFrame.onQueryEndSession`.
void woPaintQueryEndSession(WxCloseEvent event) => WxPaintFrame.onQueryEndSession(event);

/// See `woPaintPageSize` of wo_paint.
(int, int)? woPaintStartSize() => woPaintPageSize();
