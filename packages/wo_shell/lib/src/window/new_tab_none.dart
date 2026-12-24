// See new_tab_web.dart: without a browser there are no tabs.

import 'package:wx_dart/wx_dart.dart';

/// Not in a browser: returns false.
Future<bool> woOpenFileInNewTab(WxFileStoreFile file) async => false;

/// Not in a browser: returns null.
Future<WxFileStoreFile?> woFileForThisTab() async => null;

/// Not in a browser: returns false.
bool get woTabExpectsFile => false;
