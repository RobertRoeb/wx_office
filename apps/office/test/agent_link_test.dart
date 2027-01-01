// An agent works in a real main window, through the helper program if it is
// built (helper_mcp/build/wxoffice-mcp), else directly. Needs the Flutter port.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

late WxMainFrame frame;

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    frame = WxMainFrame()..show();
    return true;
  }
}

typedef Json = Map<String, Object?>;

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an agent works in the window', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_agent_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final File connection = File('${folder.path}/agent-connection.json');
    final WoAgentLink link = WoAgentLink(folder: folder.path);
    expect(link.isPossible, isTrue);
    expect(connection.existsSync(), isFalse);
    await link.allow(frame);
    // rw------- (on Windows the folder is readable for the user alone)
    if (!Platform.isWindows) expect(connection.statSync().mode & 0x1ff, 0x180);
    final Json file = jsonDecode(connection.readAsStringSync()) as Json;

    // ---- who has not the token ----
    for (final String first in <String>['{"token":"x"}\n', 'GET / HTTP/1.1\r\n', 'x' * 1000]) {
      final Socket stranger = await Socket.connect('127.0.0.1', file['port']! as int);
      stranger.write('$first{"jsonrpc":"2.0","id":1,"method":"tools/list"}\n');
      final List<int> answer = <int>[];
      await stranger.listen(answer.addAll, onError: (Object _) {}).asFuture<void>().catchError((Object _) {});
      expect(answer, isEmpty);
      stranger.destroy();
    }
    expect(link.connections, 0);

    // ---- the agent ----
    final StreamController<Json> messages = StreamController<Json>();
    final StreamIterator<Json> incoming = StreamIterator<Json>(messages.stream);
    final void Function(String line) write;
    final String helper = File('../../helper_mcp/build/wxoffice-mcp${Platform.isWindows ? '.exe' : ''}').absolute.path;
    void receive(Stream<List<int>> stream) => stream
        // (a socket is a stream of Uint8List, which the decoder does not take)
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((String line) => line != 'ok')
        .listen((String line) => messages.add(jsonDecode(line) as Json));
    if (File(helper).existsSync()) {
      final Process process = await Process.start(helper, <String>['--data', folder.path]);
      addTearDown(process.kill);
      receive(process.stdout);
      write = process.stdin.writeln;
    } else {
      markTestSkipped('helper program not built: directly');
      final Socket socket = await Socket.connect('127.0.0.1', file['port']! as int);
      socket.writeln(jsonEncode(<String, Object?>{'token': file['token']}));
      receive(socket);
      write = socket.writeln;
    }
    int id = 0;
    Future<Json> request(String method, [Json params = const <String, Object?>{}]) async {
      write(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'id': ++id, 'method': method, 'params': params}));
      while (await incoming.moveNext().timeout(const Duration(seconds: 10))) {
        if (incoming.current['id'] == id) return incoming.current['result']! as Json;
      }
      throw StateError('no answer');
    }

    Future<List<Json>> run(String name, [Json arguments = const <String, Object?>{}, bool failed = false]) async {
      final Json result = await request('tools/call', <String, Object?>{'name': name, 'arguments': arguments});
      expect(result['isError'] ?? false, failed, reason: '$result');
      return (result['content']! as List<Object?>).cast<Json>();
    }

    Future<Json> call(String name, [Json arguments = const <String, Object?>{}]) async =>
        jsonDecode((await run(name, arguments)).last['text']! as String) as Json;
    Future<List<String>> tools() async => <String>[
          for (final Object? t in (await request('tools/list'))['tools']! as List<Object?>) (t! as Json)['name']! as String,
        ];

    expect(await tools(), containsAll(<String>['doc_info', 'doc_insert_text', 'doc_page_picture', 'run_command']));
    expect(link.connections, 1);
    final WoDocument document = frame.document.document;
    await call('doc_insert_text', <String, Object?>{'paragraph': document.paragraphs.first.paraId, 'text': 'Größe 🙂'});
    expect(document.text, 'Größe 🙂');
    await call('run_command', <String, Object?>{'command': 'edit.undo'});
    expect(document.text, '');
    await call('run_command', <String, Object?>{'command': 'edit.redo'});

    // a picture of the page: A4 with something dark on it, the view keeps its zoom
    final int zoom = frame.state.zoom;
    final List<Json> parts = await run('doc_page_picture', <String, Object?>{'page': 1, 'zoom': 50});
    final img.Image picture = img.decodePng(base64Decode(parts.first['data']! as String))!;
    expect((picture.width, picture.height), (397, 561));
    expect(picture.where((img.Pixel p) => p.r < 128), isNotEmpty);
    expect((picture.getPixel(0, 0).r, picture.getPixel(396, 560).r), (255, 255));
    expect(frame.state.zoom, zoom);
    await run('doc_page_picture', <String, Object?>{'page': 9}, true);

    // ---- the level ----
    await run('file_save_to', <String, Object?>{'path': '${folder.path}/a.docx'}, true);
    await link.setAccess(WoAccess.read);
    expect(await tools(), isNot(contains('doc_insert_text')));
    await run('doc_insert_text', <String, Object?>{'paragraph': document.paragraphs.first.paraId, 'text': 'x'}, true);
    await link.setAccess(WoAccess.files, folders: <String>['${folder.path}/files']);
    await call('file_save_to', <String, Object?>{'path': '${folder.path}/files/a.docx'});
    expect(File('${folder.path}/files/a.docx').existsSync(), isTrue);
    await run('file_save_to', <String, Object?>{'path': '${folder.path}/b.docx'}, true);
    expect((await call('list_windows'))['windows'], hasLength(1));

    // ---- the end ----
    link.disallow(frame);
    expect(connection.existsSync(), isFalse);
    expect(link.connections, 0);
    if (File(helper).existsSync()) {
      await run('doc_info', const <String, Object?>{}, true);
      // the tools are known while wxoffice is away
      expect(await tools(), contains('doc_info'));
      // and the agent goes on when the user allows it again
      await link.allow(frame);
      await call('doc_info');
      link.disallow(frame);
    }
    await tester.pump(const Duration(seconds: 1));
    // (its timers end with it)
    frame.close(true);
  });
}
