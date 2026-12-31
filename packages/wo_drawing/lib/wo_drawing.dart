/// The model of the drawing program of wxoffice (pure Dart, no UI): an SVG
/// drawing, the edits that change it, their undo history, and what lies at a
/// point.
///
/// ```dart
/// final WoDrawing drawing = WoDrawing(400, 300);
/// final WoDrawingHistory history = WoDrawingHistory(drawing);
/// final WoDrawingElement box = WoDrawingElement.rectangle(20, 20, 100, 60, style: <String, String>{'fill': '#3d7dca'});
/// history.apply(WoInsertElements(<WoDrawingElement>[box]));
/// history.apply(WoTransformElements(<WoDrawingElement>[box], WoDrawingMatrix.translation(30, 0)));
/// drawing.elementAt(60, 40); // box
/// history.undo();
/// final String svg = drawing.write();
/// ```
///
/// The model is the tree of the SVG file. What this package does not know stays
/// in it, and an edit changes only the attributes it has to, so that files of
/// other programs are kept.
///
/// | Part | Contents |
/// | --- | --- |
/// | geometry | [WoDrawingPoint], [WoDrawingRect], [WoDrawingMatrix] |
/// | path | [WoDrawingPath]: reading and writing path data, bounds, what is inside |
/// | style | [WoDrawingStyle]: how an element is painted, [WoDrawingPaint], colours of CSS |
/// | element | [WoDrawingElement], [WoDrawingKind] |
/// | drawing | [WoDrawing]: reading, writing, bounds, hit testing; [WoDrawingItem]: what is painted |
/// | edit | [WoDrawingEdit]: [WoInsertElements], [WoDeleteElements], [WoTransformElements], [WoSetStyle], [WoSetAttributes], [WoSetText], [WoResizeDrawing], [WoDrawingEditGroup] |
/// | arrange | [WoOrderElements], [WoGroupElements], [WoUngroupElements], [WoAlignElements], [WoDistributeElements] |
/// | gradient | [WoDrawingGradient], [WoSetGradient] |
/// | clipboard | [woCopyElements], [woPasteElements]: elements as a drawing of their own |
/// | history | [WoDrawingHistory]: applies edits, undo and redo, modified flag, [WoDrawingHistory.preview] |
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:wo_image/wo_image.dart' show WoColour;
import 'package:xml/xml.dart';

export 'package:wo_image/wo_image.dart' show WoColour;

part 'src/arrange.dart';
part 'src/clipboard.dart';
part 'src/drawing.dart';
part 'src/edit.dart';
part 'src/element.dart';
part 'src/geometry.dart';
part 'src/gradient.dart';
part 'src/history.dart';
part 'src/path.dart';
part 'src/style.dart';
