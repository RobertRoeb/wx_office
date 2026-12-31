/// The commands of wxoffice for programs: the MCP server, scripts, tests.
///
/// The commands of a window work on its selection; these name their place in the
/// document, change it without the user's selection, and return data. They are
/// [WoDataCommand]s called with [WoCommandRegistry.call]:
///
/// ```dart
/// final WoCommandRegistry registry = WoCommandRegistry()
///   ..addAll(woDocumentCommands(WoHistoryHost(WoHistory(document))));
/// final WoCommandResult found = await registry.call('doc.find', <String, Object?>{'text': 'lake'}, grant: WoGrant.edit);
/// await registry.call('doc.insert_paragraphs',
///     <String, Object?>{'after': '1A2B3C4D', 'text': 'Results', 'style': 'Heading 1'}, grant: WoGrant.edit);
/// ```
///
/// | Term | Meaning |
/// | --- | --- |
/// | paragraph | the id of a paragraph (`w14:paraId`, eight hex digits), which stays while the text around it changes |
/// | offset | a place in the text of a paragraph, in UTF-16 code units, from 0; a picture, a reference to a note or a tab counts as one |
/// | version | a number for the state of the document; an edit that is given an old one is refused (`conflict`) |
/// | lengths | in points |
///
/// The commands that read need [WoAccess.read], the others [WoAccess.edit].
/// [WoMcpTools] offers them to an agent as tools of MCP; [WoAgentChat] is the
/// chat with a [WoAgent] inside of wxoffice, which uses them, too.
/// Every edit is one step for Undo, or changes nothing if it fails.
///
/// The commands of the paint program are in a library of their own,
/// `package:wo_automation/image.dart`, those of the drawing program in
/// `package:wo_automation/drawing.dart`, so that wxDart Web loads them with it.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

part 'src/agent_chat.dart';
part 'src/demo_agent.dart';
part 'src/edit_commands.dart';
part 'src/host.dart';
part 'src/kept_selection.dart';
part 'src/mcp_tools.dart';
part 'src/read_commands.dart';
part 'src/selection_commands.dart';
part 'src/targets.dart';
