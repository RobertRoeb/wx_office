// Chooses the wxDart port of the app: writes pubspec_overrides.yaml in the
// app and in every package that uses wxDart, and runs "flutter pub get"
// there.
//
// Usage (in apps/office/):  dart tool/port.dart web|flutter|native [--pub]
//
// The port comes from the sources in ../../../wx_dart/ports if there is a
// checkout of wx_dart next to this repository, otherwise (or with --pub)
// from pub.dev, see ../../wx_dart_port/README.md. For a checkout without
// ports/ the package of wxDart Native is made here, in wx_dart_port/build/,
// as a copy: run this again after a change in wx_dart.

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
    Directory('${app.path}/../../packages/wo_draw'),
  ];
  final String sources = '../../../wx_dart/ports/$port';
  final bool useSources = !args.contains('--pub') &&
      File('${app.path}/$sources/pubspec.yaml').existsSync();

  final bool makeNative = !args.contains('--pub') &&
      !useSources &&
      port == 'native' &&
      File('${app.path}/../../../wx_dart/lib/wx_dart_native.dart').existsSync();

  final String dependency;
  if (makeNative) {
    _makeNativePackage(Directory('${app.path}/../../wx_dart_port/build/native'),
        Directory('${app.path}/../../../wx_dart/lib'));
    dependency = '\n    path: ../../wx_dart_port/build/native';
  } else if (useSources) {
    dependency = '\n    path: $sources';
  } else if (port == 'flutter') {
    // published under the name wx_dart; the version is the one of wx_dart_port
    final String web = File('${app.path}/../../wx_dart_port/web/pubspec.yaml').readAsStringSync();
    dependency = ' ${RegExp(r'wx_dart_web: *(\S+)').firstMatch(web)!.group(1)}';
  } else {
    dependency = '\n    path: ../../wx_dart_port/$port';
  }
  stdout.writeln('wxDart port: $port, from ${useSources ? 'the sources in $sources' : makeNative ? 'the sources in ../../../wx_dart/lib' : 'pub.dev'}');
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

/// Writes the package wx_dart of wxDart Native to [package], for the sources in
/// [lib], which are copied: after a change there, choose the port again.
///
/// The pubspec.yaml of the checkout itself is that of wxDart Flutter: with it,
/// the plugins of that port (such as flutter_angle) and their libraries would
/// get into the app.
void _makeNativePackage(Directory package, Directory lib) async {
  Directory('${package.path}/lib').createSync(recursive: true);
  File('${package.path}/pubspec.yaml').writeAsStringSync('# Written by apps/office/tool/port.dart, not committed.\n'
      'name: wx_dart\n'
      'description: "wxDart Native from the sources in ../wx_dart."\n'
      'version: 0.0.1\n'
      'publish_to: none\n'
      'environment:\n'
      '  sdk: ^3.11.0\n'
      'dependencies:\n'
      '  flutter:\n'
      '    sdk: flutter\n'
      '  ffi: ^2.2.0\n');
  final Directory target = Directory('${package.path}/lib');
  if (target.existsSync()) target.deleteSync(recursive: true);
  target.createSync();
  // the files of the ports are parts of a library with the name wx_dart.dart
  final String library = File('${lib.path}/wx_dart_native.dart').readAsStringSync();
  File('${target.path}/wx_dart.dart').writeAsStringSync(library);
  // the folders the library uses, such as common/ and native/
  final Set<String> folders = <String>{
    for (final RegExpMatch m in RegExp(r"^(?:part|import|export) '(\w+)/", multiLine: true).allMatches(library)) m[1]!,
  };
  for (final String folder in folders) {
    for (final File f in Directory('${lib.path}/$folder').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final File copy = File('${target.path}/${f.path.substring(lib.path.length + 1)}');
      copy.parent.createSync(recursive: true);
      f.copySync(copy.path);
    }
  }
}
