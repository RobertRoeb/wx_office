import 'package:test/test.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

class _Host extends WoHistoryHost implements WoSelectionHost {
  _Host(super.history);

  @override
  WoTextSelection? selection;

  @override
  void select(WoTextSelection selection) => this.selection = selection;
}

class _Window implements WoAgentWindow {
  _Window(WoDocument document) : history = WoHistory(document) {
    commands
      ..addAll(woDocumentCommands(_Host(history)))
      ..add(WoDataCommand(
          id: 'doc.page_picture',
          label: 'Picture',
          access: WoAccess.read,
          specs: const <WoParamSpec>[
            WoParamSpec('page', WoParamType.integer),
            WoParamSpec('zoom', WoParamType.integer),
          ],
          run: (WoParamReader p) => <String, Object?>{'png': 'AAAA', 'page': 1}))
      ..add(WoSimpleCommand(id: 'x.turn', label: 'Turn', description: 'to landscape', execute: () {}));
  }

  final WoHistory history;

  @override
  int get agentNumber => 1;

  @override
  String get agentTitle => 'a.docx';

  @override
  final WoCommandRegistry commands = WoCommandRegistry();
}

void main() {
  late _Window window;
  late WoAgentChat chat;
  late WoDemoAgent agent;
  WoGrant grant = WoGrant.edit;

  setUp(() {
    grant = WoGrant.edit;
    window = _Window(WoDocument.blank());
    chat = WoAgentChat(WoMcpTools(windows: () => <WoAgentWindow>[window], grant: () => grant));
    agent = WoDemoAgent();
  });

  List<WoAgentMessage> of(WoAgentMessageKind kind) =>
      chat.messages.where((WoAgentMessage m) => m.kind == kind).toList();
  List<String> texts() => <String>[for (final WoParagraph p in window.history.document.paragraphs) p.text];

  test('every button works in an empty document, and all is undone', () async {
    for (final String request in agent.suggestions.where((String s) => !s.startsWith('Undo'))) {
      await chat.send(agent, request);
      expect(chat.isRunning, isFalse);
      expect(of(WoAgentMessageKind.error), isEmpty, reason: '$request: ${chat.messages.last.text}');
      expect(of(WoAgentMessageKind.tool).where((WoAgentMessage m) => m.isFailed || m.result == null), isEmpty);
    }
    expect(texts().first, 'A weekend at the lake');
    expect(texts(), contains('Boat trip'));
    expect(window.history.document.commentThreads, hasLength(1));
    expect(window.history.document.headings, hasLength(2));
    // text, table, highlighting, comment
    for (int i = 0; i < 4; i++) {
      await chat.send(agent, 'Undo your changes');
    }
    expect(window.history.canUndo, isFalse);
    expect(texts(), <String>['']);
    await chat.send(agent, 'Undo your changes');
    expect(chat.messages.last.text, 'I have changed nothing.');
  });

  test('text and table go behind what is there', () async {
    await chat.send(agent, 'Write an example text');
    final int count = texts().length;
    await chat.send(agent, 'Write an example text');
    expect(texts(), hasLength(2 * count));
    expect(texts().where((String t) => t.isEmpty), isEmpty);
  });

  test('changes of the user are not undone', () async {
    await chat.send(agent, 'Write an example text');
    window.history.apply(WoInsertText(window.history.document.paragraphs.first, 0, 'mine '));
    await chat.send(agent, 'Undo your changes');
    expect(chat.messages.last.text, contains('changed since'));
    expect(texts().first, startsWith('mine '));
    window.history.undo();
    await chat.send(agent, 'Undo your changes');
    expect(texts(), <String>['']);
  });

  test('stopped halfway; what is done can be undone', () async {
    chat = WoAgentChat(WoMcpTools(windows: () => <WoAgentWindow>[window], grant: () => grant), onChanged: () {
      if (of(WoAgentMessageKind.tool).any((WoAgentMessage m) => m.text.startsWith('doc_select') && m.result != null)) {
        chat.stop();
      }
    });
    await chat.send(agent, 'Write an example text');
    expect(chat.messages.last.text, 'Stopped.');
    expect(texts(), <String>['A weekend at the lake']);
    chat = WoAgentChat(WoMcpTools(windows: () => <WoAgentWindow>[window], grant: () => grant));
    await chat.send(agent, 'Undo your changes');
    expect(texts(), <String>['']);
  });

  test('a tool by its name, and what is no tool', () async {
    await chat.send(agent, 'Write an example text');
    await chat.send(agent, 'doc_find {"text": "lake"}');
    expect(chat.messages.last.result, contains('"total":2'));
    await chat.send(agent, 'doc_find {"text": "lake"');
    expect(chat.messages.last.kind, WoAgentMessageKind.agent);
    await chat.send(agent, 'doc_nothing');
    expect(chat.messages.last.isFailed, isTrue);
    await chat.send(agent, 'doc_find {"text": }');
    expect(chat.messages.last.text, contains('not valid JSON'));
    await chat.send(agent, 'Please translate this');
    expect(chat.messages.last.text, contains('no intelligence'));
  });

  test('the level counts here, too', () async {
    grant = WoGrant.read;
    await chat.send(agent, 'Write an example text');
    expect(chat.messages.last.kind, WoAgentMessageKind.error);
    expect(chat.messages.last.text, startsWith('not_allowed'));
    expect(texts(), <String>['']);
  });

  test('find_command looks into the descriptions, styles are named as in the list', () async {
    await chat.send(agent, 'find_command {"text": "landscape"}');
    expect(chat.messages.last.result, contains('x.turn'));
    await chat.send(agent, 'Write an example text');
    await chat.send(agent, 'doc_read {"count": 1}');
    expect(chat.messages.last.result, contains('"Heading 1"'));
  });
}
