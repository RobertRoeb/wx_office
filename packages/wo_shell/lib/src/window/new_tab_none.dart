// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// See new_tab_web.dart: without a browser there are no tabs.

import 'package:wx_dart/wx_dart.dart';

/// Not in a browser: returns false.
Future<bool> woOpenFileInNewTab(WxFileStoreFile file) async => false;

/// Not in a browser: returns null.
Future<WxFileStoreFile?> woFileForThisTab() async => null;

/// Not in a browser: returns false.
bool get woTabExpectsFile => false;
