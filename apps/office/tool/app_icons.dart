// Writes the icons of the app for all platforms from one of the drawings in
// art/app_icon/. Needs Google Chrome, which renders the SVG.
//
// Usage (in apps/office/):  dart tool/app_icons.dart quill_scroll|quill_w [--out FOLDER]
//
// With --out only a few sizes are written into that folder, to look at them.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' show decodePng, encodePng;

/// How an icon is cut.
enum Shape {
  /// A square without transparency (iOS).
  square,

  /// The same with a smaller drawing: the edge may be cut off (web apps).
  maskable,

  /// Rounded corners up to the edge.
  rounded,

  /// The rounded plate of macOS with its margin and shadow.
  mac,

  /// The two layers of adaptive icons of Android.
  back,
  art,
}

typedef Icon = ({String file, int size, Shape shape});

Future<void> main(List<String> args) async {
  final Directory app = File.fromUri(Platform.script).parent.parent;
  final int out = args.indexOf('--out');
  final String? name = args.isEmpty ? null : args.first;
  final File drawing = File('${app.path}/../../art/app_icon/$name.svg');
  if (name == null || !drawing.existsSync() || out == args.length - 1) {
    stderr.writeln('Usage: dart tool/app_icons.dart quill_scroll|quill_w [--out FOLDER]');
    exit(64);
  }
  final String svg = drawing.readAsStringSync();
  if (out >= 0) {
    await _write(svg, Directory(args[out + 1]), <Icon>[
      for (final Shape shape in Shape.values) (file: '${name}_${shape.name}.png', size: 512, shape: shape),
      for (final int size in <int>[16, 32, 64]) (file: '${name}_$size.png', size: size, shape: Shape.rounded),
    ]);
    return;
  }

  const String mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
  const String ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  const String android = 'android/app/src/main/res';
  final List<int> windows = <int>[16, 24, 32, 48, 64, 256];
  final Map<String, Uint8List> files = await _write(svg, app, <Icon>[
    for (final int size in <int>[16, 32, 64, 128, 256, 512, 1024])
      (file: '$mac/app_icon_$size.png', size: size, shape: Shape.mac),
    for (final (String points, int scale, int size) in <(String, int, int)>[
      ('20x20', 1, 20), ('20x20', 2, 40), ('20x20', 3, 60), //
      ('29x29', 1, 29), ('29x29', 2, 58), ('29x29', 3, 87),
      ('40x40', 1, 40), ('40x40', 2, 80), ('40x40', 3, 120),
      ('60x60', 2, 120), ('60x60', 3, 180),
      ('76x76', 1, 76), ('76x76', 2, 152),
      ('83.5x83.5', 2, 167),
      ('1024x1024', 1, 1024),
    ])
      (file: '$ios/Icon-App-$points@${scale}x.png', size: size, shape: Shape.square),
    for (final (String density, int size) in <(String, int)>[
      ('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192), //
    ])
      (file: '$android/mipmap-$density/ic_launcher.png', size: size, shape: Shape.rounded),
    (file: '$android/mipmap-xxxhdpi/ic_launcher_background.png', size: 432, shape: Shape.back),
    (file: '$android/mipmap-xxxhdpi/ic_launcher_foreground.png', size: 432, shape: Shape.art),
    (file: 'web/favicon.png', size: 32, shape: Shape.rounded),
    for (final int size in <int>[192, 512]) ...<Icon>[
      (file: 'web/icons/Icon-$size.png', size: size, shape: Shape.rounded),
      (file: 'web/icons/Icon-maskable-$size.png', size: size, shape: Shape.maskable),
    ],
    (file: 'web_html/favicon.png', size: 64, shape: Shape.rounded),
    (file: 'web_html/apple-touch-icon.png', size: 180, shape: Shape.square),
    for (final int size in windows) (file: 'ico:$size', size: size, shape: Shape.rounded),
  ]);
  File('${app.path}/windows/runner/resources/app_icon.ico')
      .writeAsBytesSync(_ico(<int, Uint8List>{for (final int size in windows) size: files['ico:$size']!}));
}

/// Renders [icons] and writes them into [folder] (not those called `ico:…`);
/// gives the PNG files by name.
Future<Map<String, Uint8List>> _write(String svg, Directory folder, List<Icon> icons) async {
  final Directory temp = await Directory.systemTemp.createTemp('app_icons');
  try {
    final List<Object> jobs = <Object>[
      for (final Icon icon in icons)
        <String, Object>{
          'size': icon.size,
          'svg': base64.encode(utf8.encode(_cut(svg, icon.size, icon.shape)))},
    ];
    final File page = File('${temp.path}/page.html')..writeAsStringSync('''
<pre id="out"></pre><script>
Promise.all(${jsonEncode(jobs)}.map(async j => {
  const image = new Image(j.size, j.size);
  image.src = 'data:image/svg+xml;base64,' + j.svg;
  await image.decode();
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = j.size;
  canvas.getContext('2d').drawImage(image, 0, 0, j.size, j.size);
  return canvas.toDataURL('image/png').split(',')[1];
})).then(r => document.getElementById('out').textContent = r.join(' '));
</script>''');
    final ProcessResult result = await Process.run(_chrome(), <String>[
      '--headless=new', '--user-data-dir=${temp.path}/profile', '--virtual-time-budget=20000', '--dump-dom', //
      page.uri.toString(),
    ]);
    // no regular expression: it overflows the stack with megabytes of images
    final String dom = result.stdout as String;
    const String tag = '<pre id="out">';
    final int from = dom.indexOf(tag) + tag.length;
    final int to = dom.indexOf('</pre>', from);
    if (from < tag.length || to <= from) throw StateError('Chrome gave no images: ${result.stderr}');
    final String output = dom.substring(from, to);
    final List<String> images = output.split(' ');
    final Map<String, Uint8List> files = <String, Uint8List>{
      for (int i = 0; i < icons.length; i++) icons[i].file: _png(base64.decode(images[i]), icons[i].shape),
    };
    for (final MapEntry<String, Uint8List> file in files.entries) {
      if (file.key.startsWith('ico:')) continue;
      File('${folder.path}/${file.key}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(file.value);
    }
    stdout.writeln('${files.length} images');
    return files;
  } finally {
    await temp.delete(recursive: true);
  }
}

/// The PNG file [bytes] without an alpha channel for the shapes that have no
/// transparency: the App Store refuses it.
Uint8List _png(Uint8List bytes, Shape shape) => switch (shape) {
      Shape.square || Shape.maskable || Shape.back => encodePng(decodePng(bytes)!.convert(numChannels: 3)),
      _ => bytes,
    };

String _chrome() => switch (Platform.operatingSystem) {
      'macos' => '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      'windows' => r'C:\Program Files\Google\Chrome\Application\chrome.exe',
      _ => 'google-chrome',
    };

/// The drawing (100 x 100, groups `back` and `art`) in [shape]; up to 32
/// pixels with its elements of the class `small` in place of `large`.
String _cut(String svg, int size, Shape shape) {
  final int start = svg.indexOf('<defs>');
  final int end = svg.lastIndexOf('</svg>');
  final String hidden = size <= 32 ? 'large' : 'small';
  final String only = switch (shape) {
    Shape.back => '#art{display:none}',
    Shape.art => '#back{display:none}',
    _ => '',
  };
  final String body = svg.substring(start, end);
  const String round = '<clipPath id="round"><rect width="100" height="100" rx="22.5"/></clipPath>';
  final String content = switch (shape) {
    Shape.square || Shape.back => body,
    Shape.maskable => body.replaceFirst('<g id="art"', '<g transform="translate(9 9) scale(.82)"><g id="art"').replaceFirst(
        RegExp(r'</g>\s*$'), '</g></g>'),
    // the outer third of the layers may be cut off
    Shape.art => '<g transform="translate(16 16) scale(.68)">$body</g>',
    Shape.rounded => '$round<g clip-path="url(#round)">$body</g>',
    Shape.mac => '$round<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">'
        '<feDropShadow dx="0" dy="1.2" stdDeviation="1.2" flood-opacity=".3"/></filter>'
        '<g transform="translate(9.8 9.8) scale(.804)"><g filter="url(#shadow)">'
        '<g clip-path="url(#round)">$body</g></g></g>',
  };
  return '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" viewBox="0 0 100 100">'
      '<style>.$hidden{display:none}$only</style>$content</svg>';
}

/// An .ico file with PNG images.
Uint8List _ico(Map<int, Uint8List> images) {
  final BytesBuilder out = BytesBuilder();
  final ByteData head = ByteData(6 + 16 * images.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, images.length, Endian.little);
  int entry = 6;
  int offset = head.lengthInBytes;
  for (final MapEntry<int, Uint8List> image in images.entries) {
    head
      ..setUint8(entry, image.key & 0xFF) // 0: 256
      ..setUint8(entry + 1, image.key & 0xFF)
      ..setUint16(entry + 4, 1, Endian.little)
      ..setUint16(entry + 6, 32, Endian.little)
      ..setUint32(entry + 8, image.value.length, Endian.little)
      ..setUint32(entry + 12, offset, Endian.little);
    entry += 16;
    offset += image.value.length;
  }
  out.add(head.buffer.asUint8List());
  images.values.forEach(out.add);
  return out.takeBytes();
}
