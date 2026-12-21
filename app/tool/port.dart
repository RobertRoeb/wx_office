// Chooses the wxDart port of the app: writes pubspec_overrides.yaml and runs
// "flutter pub get".
//
// Usage (in app/):  dart tool/port.dart web|flutter|native [--pub]
//
// The port comes from the sources in ../../wx_dart/ports if there is a
// checkout of wx_dart next to this repository, otherwise (or with --pub)
// from pub.dev, see ../wx_dart_port/README.md.

import 'dart:io';

Future<void> main(List<String> args) async {
  final List<String> ports = args.where((String a) => a != '--pub').toList();
  if (ports.length != 1 || !<String>['web', 'flutter', 'native'].contains(ports.single)) {
    stderr.writeln('Usage: dart tool/port.dart web|flutter|native [--pub]');
    exit(64);
  }
  final String port = ports.single;
  final Directory app = File.fromUri(Platform.script).parent.parent;
  final String sources = '../../wx_dart/ports/$port';
  final bool useSources = !args.contains('--pub') &&
      File('${app.path}/$sources/pubspec.yaml').existsSync();

  final String dependency;
  if (useSources) {
    dependency = '\n    path: $sources';
  } else if (port == 'flutter') {
    // published under the name wx_dart; the version is the one of wx_dart_port
    final String web = File('${app.path}/../wx_dart_port/web/pubspec.yaml').readAsStringSync();
    dependency = ' ${RegExp(r'wx_dart_web: *(\S+)').firstMatch(web)!.group(1)}';
  } else {
    dependency = '\n    path: ../wx_dart_port/$port';
  }
  File('${app.path}/pubspec_overrides.yaml').writeAsStringSync(
      '# Written by tool/port.dart, not committed.\n'
      'dependency_overrides:\n'
      '  wx_dart:$dependency\n');
  stdout.writeln('wxDart port: $port, from ${useSources ? 'the sources in $sources' : 'pub.dev'}');

  final Process pub = await Process.start('flutter', <String>['pub', 'get'],
      workingDirectory: app.path, runInShell: true, mode: ProcessStartMode.inheritStdio);
  exitCode = await pub.exitCode;
}
