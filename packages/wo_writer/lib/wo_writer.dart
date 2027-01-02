// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

/// The word processor of wx_office, written with wxDart: a window per
/// .docx document ([WxMainFrame]) with the ribbon, the pages
/// ([WxDocumentView]) and the status bar.
///
/// ```dart
/// final WxMainFrame frame = WxMainFrame();
/// frame.show();
/// ```
///
/// Every action is a command (`WoCommand` of `wo_core`) in the window's
/// registry, see `src/commands/main_commands.dart`; the edits go through
/// the operations of `wo_docx`.
library;

export 'src/agents/agent_link.dart';
export 'src/agents/agent_setup.dart';
export 'src/commands/editor_state.dart';
export 'src/commands/main_commands.dart';
export 'src/commands/program_commands.dart';
export 'src/commands/text_edits.dart';
export 'src/export/pdf_export.dart';
export 'src/main_frame.dart';
export 'src/view/document_view.dart';
export 'src/view/page_painter.dart';
export 'src/window/agents_page.dart';
