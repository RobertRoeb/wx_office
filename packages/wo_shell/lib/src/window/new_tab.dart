// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Files opened in a new browser tab. Only a browser has tabs; elsewhere
// nothing is opened.

export 'new_tab_none.dart' if (dart.library.js_interop) 'new_tab_web.dart';
