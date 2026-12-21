import 'package:test/test.dart';
import 'package:wo_core/wo_core.dart';

void main() {
  test('single parameter codecs', () {
    final WoCommandRegistry registry = WoCommandRegistry();
    String font = '';
    int zoom = 0;
    double size = 0;
    final WoCommand<String> fontName = WoCommand<String>(
        id: 'format.font_name', label: 'Font', codec: const WoStringParamCodec('name'), execute: (String v) => font = v);
    registry.addAll(<WoCommand<Object>>[
      fontName,
      WoCommand<int>(id: 'view.zoom', label: 'Zoom', codec: const WoIntParamCodec('percent'), execute: (int v) => zoom = v),
      WoCommand<double>(
          id: 'format.font_size', label: 'Size', codec: const WoNumberParamCodec('points'), execute: (double v) => size = v),
    ]);
    registry.execute(fontName, 'Carlito');
    expect(font, 'Carlito');
    registry.executeById('format.font_name', <String, Object?>{'name': 'Caladea'});
    registry.executeById('view.zoom', <String, Object?>{'percent': 150});
    registry.executeById('format.font_size', <String, Object?>{'points': 10.5});
    expect((font, zoom, size), ('Caladea', 150, 10.5));
    registry.executeById('format.font_size', <String, Object?>{'points': 12});
    expect(size, 12.0);
    expect(fontName.codec.specs.single.type, WoParamType.string);
    expect(() => registry.executeById('view.zoom', <String, Object?>{'percent': '1'}), throwsA(isA<WoCommandException>()));
  });
}
