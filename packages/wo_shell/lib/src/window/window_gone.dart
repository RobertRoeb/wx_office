// isBeingDeleted that can also be asked when the window has gone.

import 'package:wx_dart/wx_dart.dart';

/// Lets a window be asked [isBeingDeleted] at any time, for code that goes on
/// after an `await` or in a callback.
///
/// In wxDart Native `isBeingDeleted` asks the C++ window, which must still
/// exist. That is known here from [dispose], which is called when it goes. Not
/// needed any more once wxDart does the same (its NATIVE_CHANGES.md,
/// 2026-12-27).
///
/// ```dart
/// class WxMyFrame extends WxFrame with WoWindowGone { ... }
///
/// final Uint8List bytes = await file.read();
/// if (isBeingDeleted()) return;
/// ```
mixin WoWindowGone on WxTopLevelWindow {
  bool _disposed = false;

  @override
  bool isBeingDeleted() => _disposed || super.isBeingDeleted();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
