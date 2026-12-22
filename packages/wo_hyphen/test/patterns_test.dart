@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:wo_hyphen/wo_hyphen.dart';

WoHyphenator load(String id) => WoHyphenator.parse(File('data/hyph-$id.woh').readAsStringSync());

void main() {
  test('all bundled pattern files read, with their licence', () {
    for (final String id in woHyphenationPatternIds) {
      final String text = File('data/hyph-$id.woh').readAsStringSync();
      expect(text, contains('% licence:'), reason: id);
      expect(load(id).id, id);
    }
  });

  test('the copy in the app is up to date (see data/README.md)', () {
    Map<String, String> files(String dir) => <String, String>{
          for (final File f in Directory(dir).listSync().whereType<File>())
            if (RegExp(r'\.(woh|md)$').hasMatch(f.path)) f.uri.pathSegments.last: f.readAsStringSync(),
        };
    expect(files('../../apps/office/lib/assets/hyphen'), files('data'));
  });

  test('German', () {
    final WoHyphenator h = load('de-1996');
    expect((h.leftMin, h.rightMin), (2, 2));
    expect(<String>['Silbentrennung', 'Donaudampfschifffahrt', 'Textverarbeitung', 'Übergröße', 'Zucker', 'Abend']
        .map(h.hyphenate), <String>[
      'Sil-ben-tren-nung', 'Do-nau-dampf-schiff-fahrt', 'Text-ver-ar-bei-tung', 'Über-grö-ße', 'Zu-cker', 'Abend',
    ]);
  });

  test('English and French', () {
    final WoHyphenator us = load('en-us');
    expect((us.leftMin, us.rightMin), (2, 3));
    expect(<String>['hyphenation', 'associate', 'table'].map(us.hyphenate),
        <String>['hy-phen-ation', 'as-so-ciate', 'ta-ble']);
    expect(load('en-gb').hyphenate('organisation'), 'or-gan-isa-tion');
    expect(load('fr').hyphenate('développement'), 'dé-ve-lop-pe-ment');
  });
}
