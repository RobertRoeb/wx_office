import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:wo_automation/drawing.dart';
import 'package:wo_automation/image.dart';
import 'package:wo_automation/wo_automation.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_drawing/wo_drawing.dart';
import 'package:wo_image/wo_image.dart';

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

class _ImageWindow implements WoAgentImageWindow, WoImageHost {
  _ImageWindow(this.agentNumber, int width, int height) : history = WoImageHistory(WoImage(width, height)) {
    commands
      ..addAll(woImageCommands(this))
      ..add(WoSimpleCommand(id: 'paint.line', label: 'Line', execute: () {}));
  }

  @override
  final WoImageHistory history;

  @override
  final int agentNumber;

  @override
  String get agentTitle => 'Image $agentNumber';

  @override
  Uint8List get agentImage => history.image.writePng();

  @override
  Map<String, Object?> get imageInfo => <String, Object?>{'name': agentTitle};

  @override
  Future<Uint8List> readPictureFile(WoParamReader p) async => throw UnimplementedError();

  @override
  Future<WoImage> decode(Uint8List bytes) async => WoImage.readPng(bytes);

  @override
  final WoCommandRegistry commands = WoCommandRegistry();
}

class _DrawingWindow implements WoAgentDrawingWindow, WoDrawingHost {
  _DrawingWindow(this.agentNumber, int width, int height)
      : history = WoDrawingHistory(WoDrawing(width.toDouble(), height.toDouble())) {
    commands
      ..addAll(woDrawingCommands(this))
      ..add(WoSimpleCommand(id: 'draw.line', label: 'Line', execute: () {}));
  }

  @override
  final WoDrawingHistory history;

  @override
  final int agentNumber;

  @override
  String get agentTitle => 'Drawing $agentNumber';

  @override
  Uint8List get agentDrawing => history.drawing.writeBytes();

  @override
  Map<String, Object?> get drawingInfo => <String, Object?>{'name': agentTitle};

  @override
  List<WoDrawingElement> get selection => const <WoDrawingElement>[];

  @override
  Future<Uint8List> renderDrawing(double zoom) async => WoImage(1, 1).writePng();

  @override
  final WoCommandRegistry commands = WoCommandRegistry();
}

class _Documents implements WoAgentDocuments {
  _Documents(this.windows);

  final List<WoAgentWindow> windows;

  @override
  WoCommandRegistry? imageCommands;

  @override
  WoCommandRegistry? drawingCommands;

  @override
  Future<WoAgentWindow> createDrawing(int width, int height) async {
    windows.add(_DrawingWindow(windows.length + 5, width, height));
    return windows.last;
  }

  @override
  Future<WoAgentWindow> createImage(int width, int height) async {
    windows.add(_ImageWindow(windows.length + 5, width, height));
    return windows.last;
  }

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

  test('documents and images side by side', () async {
    final List<WoAgentWindow> all = <WoAgentWindow>[];
    final _Documents documents = _Documents(all)
      ..mayCreate = true
      ..imageCommands = _ImageWindow(0, 1, 1).commands;
    tools = WoMcpTools(windows: () => all, grant: () => grant, documents: documents);
    // all tools are known before there is a window, and stay the same
    final List<String> before = names();
    expect(before, containsAll(<String>['file_create', 'image_create', 'doc_insert_picture', 'image_draw', 'image_picture']));
    expect(before.toSet(), hasLength(before.length));
    expect(jsonEncode(tools.tools), isNot(matches(RegExp(r'\b(doc|image)\.[a-z]'))));

    expect(data(await call('image_create', <String, Object?>{'width': 40, 'height': 30})),
        <String, Object?>{'window': 5, 'image': 'Image 5'});
    expect(names().toSet(), before.toSet());
    data(await call('file_create'));
    expect(names().toSet(), before.toSet());
    expect(data(await call('list_windows'))['windows'], <Object?>[
      <String, Object?>{'window': 5, 'image': 'Image 5'},
      <String, Object?>{'window': 6, 'document': 'new'},
    ]);
    data(await call('image_draw', <String, Object?>{
      'window': 5,
      'shapes': <Object?>[
        <String, Object?>{'kind': 'rectangle', 'x': 0, 'y': 0, 'x2': 9, 'y2': 9, 'fill': '#ff0000'},
      ],
    }));
    expect((all.first as _ImageWindow).history.image.pixel(3, 3), const WoColour(255, 0, 0));
    expect(content(await call('image_picture', <String, Object?>{'window': 5})).first['type'], 'image');
    // the wrong kind of window
    final Json wrong = await call('doc_info', <String, Object?>{'window': 5});
    expect(content(wrong).single['text'], contains('shows an image'));
    expect(error(await call('image_info', <String, Object?>{'window': 6})), 'unknown_command');
    expect(error(await call('image_create', <String, Object?>{'width': 0})), 'invalid_parameters');
    expect(error(await call('image_create', <String, Object?>{'size': 5})), 'invalid_parameters');

    // without the leave to make new ones only who may work with files can
    documents.mayCreate = false;
    expect(names(), isNot(contains('image_create')));
    expect(error(await call('image_create', <String, Object?>{'window': 5})), 'unknown_command');
    grant = const WoGrant(WoAccess.files);
    expect(names(), contains('image_create'));
  });

  test('drawings beside them', () async {
    final List<WoAgentWindow> all = <WoAgentWindow>[];
    tools = WoMcpTools(
        windows: () => all,
        grant: () => grant,
        documents: _Documents(all)
          ..mayCreate = true
          ..drawingCommands = _DrawingWindow(0, 1, 1).commands);
    final List<String> before = names();
    expect(before, containsAll(<String>['drawing_create', 'drawing_read', 'drawing_insert', 'drawing_arrange']));
    expect(before, isNot(contains('image_create')));
    expect(jsonEncode(tools.tools), isNot(matches(RegExp(r'\b(doc|image|drawing)\.[a-z]'))));
    expect(data(await call('drawing_create')), <String, Object?>{'window': 5, 'drawing': 'Drawing 5'});
    expect(names().toSet(), before.toSet());
    data(await call('drawing_insert', <String, Object?>{'svg': '<rect width="5" height="5"/>'}));
    expect((all.single as _DrawingWindow).history.drawing.width, 800);
    expect(content(await call('drawing_picture')).first['type'], 'image');
    final Json wrong = await call('doc_info');
    expect(content(wrong).single['text'], contains('shows a drawing'));
    expect(error(await call('drawing_create', <String, Object?>{'width': 0})), 'invalid_parameters');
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
