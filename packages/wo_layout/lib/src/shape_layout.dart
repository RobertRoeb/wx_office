// The text in shapes and text boxes.

part of 'page_layout.dart';

/// The text of a shape, laid out in its box ([part]).
class WoPlacedShapeText {
  WoPlacedShapeText._(this.part, this.content);

  /// The part of the shape with the text: where the box is.
  final WoShapePart part;

  /// The text: places count from the top left corner of the box, before it is
  /// turned.
  final WoPlacedContent content;

  /// How the text is meant.
  WoShapeText get text => part.text!;
}

// What the layout of the texts in a shape depends on, and its result once it
// was asked for.
class _ShapeTexts {
  _ShapeTexts(this.document, this.shape, this.numbers, {required this.showRevisions});

  final WoDocument document;
  final WoShape shape;
  final WoPageNumbers? numbers;
  final bool showRevisions;

  late final List<WoPlacedShapeText> texts = <WoPlacedShapeText>[
    for (final WoShapePart part in shape.parts)
      if (part.text != null) WoPlacedShapeText._(part, _layOut(part, part.text!)),
  ];

  WoPlacedContent _layOut(WoShapePart part, WoShapeText text) {
    final _HeaderFooterLayouter layouter = _HeaderFooterLayouter(
        document,
        (WoParagraph paragraph, int width, {bool inTable = false}) => woLayoutDocumentParagraph(document, paragraph, width,
            inTable: inTable, showRevisions: showRevisions,
            previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next),
        null, 0, showRevisions: showRevisions);
    const WoPageNumbers none = (page: 0, format: null, pages: 0, sectionPages: 0, section: 0);
    final _StoryPart story = _StoryPart(text, withFields: numbers != null);
    final int width = max(1, part.width.floor()), high = max(1, part.height.floor());
    // floating objects in the text have their places in the box
    final _PageBox? box = story.hasFloats
        ? (width: width, height: high, left: 0, top: 0, right: width, bottom: high, isOdd: true)
        : null;
    final WoPlacedContent content = layouter._layoutAt(
        story,
        (
          part: '', footer: false, left: 0, width: width, distance: 0, pageHeight: 0,
          numbers: numbers ?? none, page: box, //
        ),
        0);
    final int height = part.height.round();
    final int free = height - content._height;
    final WoPlacedContent result = free <= 0 || text.anchor == 't' ? content : content._moved(text.anchor == 'b' ? free : free ~/ 2);
    result._part = null;
    // what does not fit is not shown, but for the first line
    final int bottom = height + text.room;
    for (int i = result.lines.length - 1; i > 0; i--) {
      if (result.lines[i].y + result.lines[i].line.height > bottom) result.lines.removeAt(i);
    }
    result.cells.removeWhere((WoPlacedCell c) => c.y >= bottom);
    return result;
  }
}

final Expando<_ShapeTexts> _shapeTexts = Expando<_ShapeTexts>();

/// Notes how the texts of [shape] are to be laid out when they are asked for
/// ([WoShapeTexts.shapeTexts]); called by [woLayoutDocumentParagraph].
void woPrepareShape(WoDocument document, WoShape shape, WoPageNumbers? numbers, {required bool showRevisions}) =>
    _shapeTexts[shape] = _ShapeTexts(document, shape, numbers, showRevisions: showRevisions);

/// The texts in shapes.
extension WoShapeTexts on WoLayoutBox {
  /// The texts in the shape that the box stands for, the lowest first; empty
  /// if it is none.
  List<WoPlacedShapeText> get shapeTexts {
    final WoShape? shape = object?.shape;
    return (shape == null ? null : _shapeTexts[shape]?.texts) ?? const <WoPlacedShapeText>[];
  }
}

/// The shapes of content that is placed.
extension WoShapesOfContent on WoPlacedContent {
  /// This content and the texts in its shapes, also those in shapes in them.
  Iterable<WoPlacedContent> get withShapeTexts sync* {
    yield this;
    for (final WoLayoutBox box in shapes) {
      for (final WoPlacedShapeText text in box.shapeTexts) {
        yield* text.content.withShapeTexts;
      }
    }
  }

  /// The boxes of the shapes in the lines and of the floating ones.
  Iterable<WoLayoutBox> get shapes => <WoLayoutBox>[
        for (final WoPlacedLine line in lines)
          for (final WoLayoutBox box in line.line.boxes)
            if (box.object?.shape != null && !box.object!.isFloating) box,
        for (final WoPlacedFloat float in floats)
          if (float.object.shape != null) float.box,
      ];
}

// The names of the page number fields in [paragraph], also in its shapes.
Iterable<String> _pageFieldsOf(WoParagraph paragraph) sync* {
  for (final WoField f in paragraph.fields) {
    if (f.isPageNumber) yield f.name;
  }
  if (!paragraph.text.contains(woObjectCharacter)) return;
  for (final WoRun run in paragraph.runs) {
    for (final WoObject o in run.objects) {
      for (final WoShapePart part in o.shape?.parts ?? const <WoShapePart>[]) {
        for (final WoParagraph p in part.text?.paragraphs ?? const <WoParagraph>[]) {
          yield* _pageFieldsOf(p);
        }
      }
    }
  }
}
