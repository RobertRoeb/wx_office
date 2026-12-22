// Chooses the wxDart port of the app: writes pubspec_overrides.yaml in the
// app and in every package that uses wxDart, and runs "flutter pub get"
// there.
//
// Usage (in apps/office/):  dart tool/port.dart web|flutter|native [--pub]
//
// The port comes from the sources in ../../../wx_dart/ports if there is a
// checkout of wx_dart next to this repository, otherwise (or with --pub)
// from pub.dev, see ../../wx_dart_port/README.md.

import 'dart:io';

Future<void> main(List<String> args) async {
  final List<String> ports = args.where((String a) => a != '--pub').toList();
  if (ports.length != 1 || !<String>['web', 'flutter', 'native'].contains(ports.single)) {
    stderr.writeln('Usage: dart tool/port.dart web|flutter|native [--pub]');
    exit(64);
  }
  final String port = ports.single;
  final Directory app = File.fromUri(Platform.script).parent.parent;
  // the app and the packages that use wxDart are all two folders deep, so
  // the same relative paths work for each of them
  final List<Directory> folders = <Directory>[
    app,
    Directory('${app.path}/../../packages/wo_shell'),
    Directory('${app.path}/../../packages/wo_writer'),
    Directory('${app.path}/../../packages/wo_paint'),
  ];
  final String sources = '../../../wx_dart/ports/$port';
  final bool useSources = !args.contains('--pub') &&
      File('${app.path}/$sources/pubspec.yaml').existsSync();

  final String dependency;
  if (useSources) {
    dependency = '\n    path: $sources';
  } else if (port == 'flutter') {
    // published under the name wx_dart; the version is the one of wx_dart_port
    final String web = File('${app.path}/../../wx_dart_port/web/pubspec.yaml').readAsStringSync();
    dependency = ' ${RegExp(r'wx_dart_web: *(\S+)').firstMatch(web)!.group(1)}';
  } else {
    dependency = '\n    path: ../../wx_dart_port/$port';
  }
  stdout.writeln('wxDart port: $port, from ${useSources ? 'the sources in $sources' : 'pub.dev'}');
  for (final Directory folder in folders) {
    File('${folder.path}/pubspec_overrides.yaml').writeAsStringSync(
        '# Written by apps/office/tool/port.dart, not committed.\n'
        'dependency_overrides:\n'
        '  wx_dart:$dependency\n');
    final Process pub = await Process.start('flutter', <String>['pub', 'get'],
        workingDirectory: folder.path, runInShell: true, mode: ProcessStartMode.inheritStdio);
    final int code = await pub.exitCode;
    if (code != 0) {
      exitCode = code;
      return;
    }
  }
}
