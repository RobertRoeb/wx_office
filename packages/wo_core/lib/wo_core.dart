/// Platform independent core of wxoffice: the command layer and translatable
/// strings. Pure Dart, no UI.
///
/// Every action is a [WoCommand] with a unique id and typed parameters,
/// registered in a [WoCommandRegistry] and executed through it, by the
/// ribbon, keyboard shortcuts, tests and later the MCP server:
///
/// ```dart
/// final WoCommandRegistry registry = WoCommandRegistry();
/// registry.add(WoSimpleCommand(
///   id: 'view.status_bar',
///   label: woTrMark('Status bar'),
///   execute: () => frame.toggleStatusBar(),
///   isChecked: () => frame.hasStatusBar,
/// ));
/// registry.executeById('view.status_bar');
/// ```
///
/// Programs call commands with [WoCommandRegistry.call], which returns data or
/// an error ([WoCommandResult]) and never throws; [WoDataCommand] is a command
/// made for them. [WoCommand.toJson] describes a command with the JSON schema
/// of its parameters.
///
/// Every user-visible string goes through [woTr].
library;

import 'dart:async';

export 'src/strings.dart';

import 'src/strings.dart';

part 'src/access.dart';
part 'src/command.dart';
part 'src/params.dart';
part 'src/registry.dart';
part 'src/result.dart';
part 'src/shortcut.dart';
