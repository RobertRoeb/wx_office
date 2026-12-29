// The settings, the documents opened last, and the notice about the storage of
// browsers: only for Safari, so never here. Needs the Flutter port (see
// pdf_export_test.dart).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_shell/src/window/recovery_place_io.dart';
import 'package:wo_shell/wo_shell.dart';
import 'package:wx_dart/wx_dart.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('wo_settings_'));
  tearDown(() => folder.deleteSync(recursive: true));

  WxLocalFileStore store(String name) => WxLocalFileStore(root: '${folder.path}${Platform.pathSeparator}$name');
  WoSettings settings({bool withPrevious = false}) => WoSettings(
      store: () => store('new'),
      file: '/settings.json',
      previous: withPrevious ? () => WxFileStoreFile(store('old'), '/settings.json') : null);
  File file(String name) => File('${folder.path}/$name/settings.json');

  // see flutter_test_config.dart
  test('the tests keep away from the folders of the user', () {
    final String temp = Directory.systemTemp.path;
    expect(woDataFolder(), startsWith(temp));
    expect(woSettingsFolder(), startsWith(temp));
  });

  test('no browser deletes files here', () => expect(woBrowserForgets, isFalse));

  test('a setting that was never set is null', () async {
    expect(await woReadSetting('no such setting'), isNull);
  });

  test('values of all types, also from two instances', () async {
    final WoSettings a = settings();
    final WoSettings b = settings();
    expect(await a.read('x'), isNull);
    await a.write('x', 1);
    await b.write('y', <Object?>['a', <String, Object?>{'b': true}]);
    // not awaited one by one: none is lost
    await Future.wait(<Future<void>>[
      for (int i = 0; i < 10; i++) a.update('x', (Object? old) => (old! as int) + 1),
    ]);
    expect(await b.read('x'), 11);
    expect(await a.read('y'), <Object?>['a', <String, Object?>{'b': true}]);
    await a.write('x', null);
    expect(file('new').readAsStringSync(), '{"y":["a",{"b":true}]}');
  });

  test('a damaged file is replaced', () async {
    file('new')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"x":');
    final WoSettings s = settings();
    expect(await s.read('x'), isNull);
    await s.write('x', 2);
    expect(await s.read('x'), 2);
  });

  test('the settings move from their previous place', () async {
    file('old')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"userName":"Ada"}');
    final WoSettings s = settings(withPrevious: true);
    expect(await s.read('userName'), 'Ada');
    await s.write('x', 1);
    expect(file('new').readAsStringSync(), '{"userName":"Ada","x":1}');
    expect(file('old').existsSync(), isFalse);
  });

  test('the folder on Linux', () {
    String? at(Map<String, String> environment) => woSettingsFolder(environment: environment, isLinux: true);
    expect(at(<String, String>{'HOME': '/home/a'}), '/home/a/.config/wxoffice');
    expect(at(<String, String>{'HOME': '/home/a', 'XDG_CONFIG_HOME': '/c'}), '/c/wxoffice');
    expect(at(<String, String>{'HOME': '/home/a', 'XDG_CONFIG_HOME': 'relative'}), '/home/a/.config/wxoffice');
    expect(at(<String, String>{}), isNull);
  });

  test('the lock lets one after the other', () async {
    final List<int> order = <int>[];
    await Future.wait(<Future<void>>[
      for (int i = 0; i < 3; i++)
        woWithSettingsLock(() async {
          order.add(i);
          await Future<void>.delayed(const Duration(milliseconds: 20));
          order.add(i);
        }),
    ]);
    expect(order[0], order[1]);
    expect(order[2], order[3]);
  }, skip: !Platform.isWindows); // elsewhere a lock belongs to the process

  test('recent documents', () async {
    final WoRecentFiles recent = WoRecentFiles(settings());
    final String s = Platform.pathSeparator;
    String path(int i) => '${folder.path}${s}a $i.docx';
    for (int i = 0; i < WoRecentFiles.limit + 2; i++) {
      await recent.add(WxLocalFileStore.fileOf(path(i)));
    }
    expect(recent.files.length, WoRecentFiles.limit);
    // the same file in the store of another folder
    await recent.add(WxFileStoreFile(WxLocalFileStore(root: folder.parent.path), '/${folder.path.split(s).last}/a 5.docx'));
    expect(recent.files.length, WoRecentFiles.limit);
    final WoRecentFile first = recent.files.first;
    expect((first.path, first.name, first.folder), (path(5), 'a 5.docx', folder.path));
    File(path(5)).writeAsStringSync('five');
    expect(await first.file.readAsString(), 'five');

    // another instance
    final WoRecentFiles other = WoRecentFiles(settings());
    await other.load();
    expect(other.files.first.path, path(5));
    await other.remove(other.files.first);
    await recent.load();
    expect(recent.files.first.path, path(21));
    await recent.clear();
    expect(recent.files, isEmpty);
  });

  test('a file without a path is not remembered', () {
    expect(WoRecentFile.of(WxFileStoreFile(_Cloud(), '/a.docx')), isNull);
    expect(WoRecentFile.fromJson('nonsense'), isNull);
  });
}

class _Cloud extends WxFileStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
