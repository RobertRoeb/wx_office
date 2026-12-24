// The notice about the storage of browsers: only for Safari, so never here.
// Needs the Flutter port (see pdf_export_test.dart).

import 'package:flutter_test/flutter_test.dart';
import 'package:wo_shell/src/window/recovery_place_io.dart';
import 'package:wo_shell/src/window/settings.dart';

void main() {
  test('no browser deletes files here', () => expect(woBrowserForgets, isFalse));

  test('a setting that was never set is null', () async {
    expect(await woReadSetting('no such setting'), isNull);
  });
}
