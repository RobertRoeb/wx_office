import 'dart:convert';

import 'package:test/test.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';

typedef Json = Map<String, Object?>;

class _Window implements WoAgentWindow {
  _Window(this.agentNumber, this.agentTitle) {
    commands
      ..addAll(woDocumentCommands(WoHistoryHost(WoHistory(document))))
      ..add(WoSimpleCommand(id: 'format.bold', label: 'Bold', execute: () => bold = !bold))
      ..add(WoSimpleCommand(id: 'edit.paste', label: 'Paste', use: WoCommandUse.user, execute: () {}))
      ..add(WoDataCommand(
          id: 'doc.png',
          label: 'Picture',
          access: WoAccess.read,
          specs: const <WoParamSpec>[],
          run: (WoParamReader p) => <String, Object?>{'png': 'AAAA', 'page': 1}))
      ..add(WoDataCommand(
          id: 'file.save_to',
          label: 'Save',
          access: WoAccess.files,
          specs: const <WoParamSpec>[],
          run: (WoParamReader p) => const <String, Object?>{}));
  }

  final WoDocument document = WoDocument.blank();
  bool bold = false;

  @override
  final int agentNumber;

  @override
  final String agentTitle;

  @override
  final WoCommandRegistry commands = WoCommandRegistry();
}

class _Documents implements WoAgentDocuments {
  _Documents(this.windows);

  final List<_Window> windows;

  @override
  bool mayCreate = false;

  @override
  final WoCommandRegistry commands = _Window(0, '').commands;

  @override
  Future<WoAgentWindow> create() async {
    if (windows.length > 2) throw const WoCommandException('too many', WoCommandError.failed);
    windows.add(_Window(windows.length + 5, 'new'));
    return windows.last;
  }
}

void main() {
  late List<_Window> windows;
  late WoGrant grant;
  late WoMcpTools tools;

  setUp(() {
    windows = <_Window>[_Window(1, 'a.docx')];
    grant = WoGrant.edit;
    tools = WoMcpTools(windows: () => windows, grant: () => grant);
  });

  Future<Json> request(String method, [Json? params]) async =>
      (await tools.handle(<String, Object?>{'jsonrpc': '2.0', 'id': 7, 'method': method, 'params': ?params}))!;

  Future<Json> call(String name, [Json arguments = const <String, Object?>{}]) async =>
      (await request('tools/call', <String, Object?>{'name': name, 'arguments': arguments}))['result']! as Json;

  List<Json> content(Json result) => (result['content']! as List<Object?>).cast<Json>();
  Json data(Json result) {
    expect(result['isError'], isNull, reason: '$result');
    return jsonDecode(content(result).last['text']! as String) as Json;
  }

  String error(Json result) {
    expect(result['isError'], isTrue);
    return (content(result).single['text']! as String).split(':').first;
  }

  List<String> names() => <String>[for (final Json t in tools.tools) t['name']! as String];

  test('the list follows the level, and is short', () {
    expect(names(), containsAll(<String>['list_windows', 'doc_info', 'doc_insert_text', 'find_command', 'run_command']));
    expect(names(), isNot(contains('file_save_to')));
    expect(names().where((String n) => n.contains('bold')), isEmpty);
    grant = WoGrant.read;
    expect(names(), isNot(contains('doc_insert_text')));
    // nothing for them to find or run
    expect(names(), isNot(anyOf(contains('find_command'), contains('run_command'))));
    grant = const WoGrant(WoAccess.files);
    expect(names(), contains('file_save_to'));
    // names that all agents accept, and schemas that are JSON
    for (final Json tool in tools.tools) {
      expect(tool['name'], matches(RegExp(r'^[a-zA-Z0-9_-]{1,64}$')));
      expect((tool['inputSchema']! as Json)['type'], 'object');
    }
    // they speak of each other by the names an agent knows
    expect(jsonEncode(tools.tools), isNot(matches(RegExp(r'\bdoc\.[a-z]'))));
    windows.clear();
    expect(names(), isEmpty);
  });

  test('tools run commands', () async {
    final String id = windows.first.document.paragraphs.first.paraId!;
    data(await call('doc_insert_text', <String, Object?>{'paragraph': id, 'text': 'Hello'}));
    expect(windows.first.document.text, 'Hello');
    expect(error(await call('doc_insert_text', <String, Object?>{'paragraph': id})), 'invalid_parameters');
    final Json failed = await call('doc_insert_text', <String, Object?>{'paragraph': id});
    expect(content(failed).single['text'], contains('doc_insert_text'));
    expect(error(await call('doc_nothing')), 'unknown_command');
    expect(error(await call('file_save_to')), 'not_allowed');
  });

  test('other commands are found and run', () async {
    final List<Object?> found = data(await call('find_command', <String, Object?>{'text': 'BOLD'}))['commands']! as List<Object?>;
    expect((found.single! as Json)['id'], 'format.bold');
    // not those for the user, and not the tools
    expect(data(await call('find_command', <String, Object?>{'text': 'paste'}))['commands'], isEmpty);
    expect(data(await call('find_command'))['commands'], hasLength(1));
    data(await call('run_command', <String, Object?>{'command': 'format.bold'}));
    expect(windows.first.bold, isTrue);
    expect(error(await call('run_command', <String, Object?>{'command': 'edit.paste'})), 'needs_user');
    expect(error(await call('run_command', <String, Object?>{'command': 'file.save_to'})), 'not_allowed');
    expect(error(await call('run_command')), 'invalid_parameters');
    grant = WoGrant.read;
    expect(error(await call('run_command', <String, Object?>{'command': 'format.bold'})), 'not_allowed');
  });

  test('new documents, also without a window', () async {
    final _Documents documents = _Documents(windows);
    grant = WoGrant.read;
    // (the level of the user for the first window, more for those of the agent)
    tools = WoMcpTools(
        windows: () => windows,
        grant: () => grant,
        grantOf: (WoAgentWindow w) => w.agentTitle == 'new' ? WoGrant.edit : grant,
        documents: documents);
    expect(names(), isNot(contains('file_create')));
    expect(error(await call('file_create')), 'unknown_command');
    documents.mayCreate = true;
    windows.clear();
    // the tools are known before there is a document
    final List<String> before = names();
    expect(before, containsAll(<String>['file_create', 'doc_insert_text', 'run_command']));
    expect(before.where((String n) => n == 'file_create'), hasLength(1));
    expect(before, isNot(contains('file_save_to')));
    expect(data(await call('list_windows'))['windows'], isEmpty);
    expect(error(await call('doc_info')), 'not_found');
    expect(data(await call('file_create')), <String, Object?>{'window': 5, 'document': 'new'});
    expect(names(), before);
    data(await call('doc_insert_text',
        <String, Object?>{'paragraph': windows.first.document.paragraphs.first.paraId, 'text': 'x'}));
    data(await call('run_command', <String, Object?>{'command': 'format.bold'}));

    // the window of the user keeps its level
    windows.insert(0, _Window(1, 'a.docx'));
    expect((data(await call('list_windows'))['windows']! as List<Object?>), <Object?>[
      <String, Object?>{'window': 1, 'document': 'a.docx'},
      <String, Object?>{'window': 5, 'document': 'new', 'access': 'edit'},
    ]);
    expect(error(await call('run_command', <String, Object?>{'command': 'format.bold', 'window': 1})), 'not_allowed');
    expect(data(await call('find_command', <String, Object?>{'window': 1}))['commands'], isEmpty);
    data(await call('run_command', <String, Object?>{'command': 'format.bold', 'window': 5}));
    data(await call('file_create'));
    expect(error(await call('file_create')), 'failed');
    documents.mayCreate = false;
    expect(error(await call('file_create', <String, Object?>{'window': 1})), 'unknown_command');
  });

  test('with several windows one must be named', () async {
    windows.add(_Window(4, 'b.docx'));
    expect(data(await call('list_windows')), <String, Object?>{
      'access': 'edit',
      'windows': <Object?>[
        <String, Object?>{'window': 1, 'document': 'a.docx'},
        <String, Object?>{'window': 4, 'document': 'b.docx'},
      ],
    });
    expect(error(await call('run_command', <String, Object?>{'command': 'format.bold'})), 'invalid_parameters');
    data(await call('run_command', <String, Object?>{'command': 'format.bold', 'window': 4}));
    expect((windows[0].bold, windows[1].bold), (false, true));
    expect(error(await call('doc_info', <String, Object?>{'window': 2})), 'not_found');
    windows.clear();
    expect(error(await call('list_windows')), 'not_allowed');
  });

  test('a picture is content of its own', () async {
    final List<Json> parts = content(await call('doc_png'));
    expect(parts.first, <String, Object?>{'type': 'image', 'data': 'AAAA', 'mimeType': 'image/png'});
    expect(jsonDecode(parts.last['text']! as String), <String, Object?>{'page': 1});
  });

  test('what is not a request to the tools', () async {
    expect(await tools.handle(<String, Object?>{'jsonrpc': '2.0', 'method': 'notifications/initialized'}), isNull);
    expect(((await request('resources/list'))['error']! as Json)['code'], -32601);
    expect(((await request('tools/call', <String, Object?>{'name': 1}))['error']! as Json)['code'], -32602);
  });
}
