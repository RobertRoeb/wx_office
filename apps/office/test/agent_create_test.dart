// An agent makes a new document while none is open, which the user has allowed
// on the page "AI agents" of the start window. Needs the Flutter port.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:wo_core/wo_core.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wo_writer/wo_writer.dart';
import 'package:wx_dart/wx_dart.dart';

class _App extends WxApp {
  @override
  bool onInit() {
    setAppName('wxoffice');
    WxStartFrame.showStart();
    return true;
  }
}

typedef Json = Map<String, Object?>;

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an agent makes a new document', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 1200));
    final Directory folder = Directory.systemTemp.createTempSync('wo_create_');
    addTearDown(() => folder.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (MethodCall call) async => folder.path);
    _App().run();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final File connection = File('${folder.path}/agent-connection.json');
    final WoAgentLink link = WoAgentLink(folder: folder.path);
    await link.setAccess(WoAccess.read);
    await link.setMayCreate(allowed: true);
    expect(connection.existsSync(), isFalse, reason: 'nothing can make documents yet');
    late WxMainFrame frame;
    link.createDocument = () => frame = WxMainFrame.createForAgent();
    await link.setMayCreate(allowed: true);
    expect(connection.existsSync(), isTrue);

    final Json file = jsonDecode(connection.readAsStringSync()) as Json;
    final Socket socket = await Socket.connect('127.0.0.1', file['port']! as int);
    addTearDown(socket.destroy);
    socket.writeln(jsonEncode(<String, Object?>{'token': file['token']}));
    final StreamIterator<String> lines =
        StreamIterator<String>(const LineSplitter().bind(utf8.decoder.bind(socket)));
    int id = 0;
    Future<Json> call(String name, [Json arguments = const <String, Object?>{}]) async {
      socket.writeln(jsonEncode(<String, Object?>{
        'jsonrpc': '2.0',
        'id': ++id,
        'method': 'tools/call',
        'params': <String, Object?>{'name': name, 'arguments': arguments},
      }));
      while (await lines.moveNext().timeout(const Duration(seconds: 10))) {
        if (lines.current == 'ok') continue;
        final Json message = jsonDecode(lines.current) as Json;
        if (message['id'] != id) continue;
        final Json result = message['result']! as Json;
        final String text = ((result['content']! as List<Object?>).last! as Json)['text']! as String;
        return result['isError'] == true ? <String, Object?>{'error': text} : jsonDecode(text) as Json;
      }
      throw StateError('no answer');
    }

    expect((await call('doc_info'))['error'], startsWith('not_found'));
    final Json made = await call('file_create');
    await tester.pump(const Duration(seconds: 1));
    expect(made['window'], frame.agentNumber);
    // it can write there, although the user lets agents only read elsewhere
    expect((link.access, link.accessOf(frame)), (WoAccess.read, WoAccess.edit));
    final Json read = await call('doc_read');
    final Json first = (read['paragraphs']! as List<Object?>).first! as Json;
    await call('doc_insert_text', <String, Object?>{'paragraph': first['paragraph'], 'text': 'Hello'});
    expect(frame.document.document.text, 'Hello');
    // where there is room for one document only (this port) it is not replaced
    if (woWindowModel != WoWindowModel.windows) {
      expect((await call('file_create'))['error'], startsWith('failed'));
      expect(frame.document.document.text, 'Hello');
    }

    // the user chooses a level for the window: that one counts
    await link.allow(frame);
    expect(link.accessOf(frame), WoAccess.read);
    expect((await call('doc_insert_text', <String, Object?>{'paragraph': first['paragraph'], 'text': 'x'}))['error'],
        startsWith('not_allowed'));

    // the connection stays without a window, and ends when it is not wanted
    link.disallow(frame);
    expect((link.connections, connection.existsSync()), (1, true));
    await link.setMayCreate(allowed: false);
    expect((link.connections, connection.existsSync()), (0, false));
    await tester.pump(const Duration(seconds: 1));
    // (its timers end with it)
    frame.close(true);
  });
}
