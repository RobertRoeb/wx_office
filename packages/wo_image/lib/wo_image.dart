/// The model of the paint program of wxoffice (pure Dart, no UI): an image
/// of RGBA pixels, the edits that draw on it, their undo history, and PNG.
///
/// ```dart
/// final WoImage image = WoImage(800, 600);
/// final WoImageHistory history = WoImageHistory(image);
/// history.apply(const WoDrawLine(10, 10, 200, 80, colour: WoColour.black, width: 3));
/// history.apply(const WoDrawRectangle(20, 100, 220, 180, colour: WoColour.black, fill: WoColour(61, 125, 202)));
/// history.undo();
/// final Uint8List png = image.writePng();
/// ```
///
/// | Part | Contents |
/// | --- | --- |
/// | image | [WoColour], [WoImageRect], [WoImage] (pixels, PNG) |
/// | edit | [WoImageEdit]: [WoDrawLine], [WoDrawRectangle] |
/// | history | [WoImageHistory]: applies edits, undo and redo, modified flag |
library;

import 'dart:typed_data';

import 'package:image/image.dart' as img;

part 'src/edit.dart';
part 'src/history.dart';
part 'src/image.dart';
