// The text in shapes and text boxes.

part of 'page_layout.dart';

/// The text of a shape, laid out in its box ([part]).
class WoPlacedShapeText {
  WoPlacedShapeText._(this.part, this.whole, this.content);

  /// The part of the shape with the text: where the box is.
  final WoShapePart part;

  /// The text: places count from the top left corner of the box, before it is
  /// turned.
  final WoPlacedContent content;

  /// The same with what does not fit, which is not shown, but for text that is
  /// being edited.
  final WoPlacedContent whole;

  /// The height that the text needs, in twips.
  int get height => whole._height;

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
      if (part.text != null) _layOut(part, part.text!),
  ];

  WoPlacedShapeText _layOut(WoShapePart part, WoShapeText text) {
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
    final WoPlacedContent whole = free <= 0 || text.anchor == 't' ? content : content._moved(text.anchor == 'b' ? free : free ~/ 2);
    whole._part = null;
    // what does not fit is not shown, but for the first line
    final int bottom = height + text.room;
    if (whole.lines.skip(1).every((WoPlacedLine l) => l.y + l.line.height <= bottom) &&
        whole.cells.every((WoPlacedCell c) => c.y < bottom)) {
      return WoPlacedShapeText._(part, whole, whole);
    }
    final WoPlacedContent result = whole._moved(0);
    for (int i = result.lines.length - 1; i > 0; i--) {
      if (result.lines[i].y + result.lines[i].line.height > bottom) result.lines.removeAt(i);
    }
    result.cells.removeWhere((WoPlacedCell c) => c.y >= bottom);
    return WoPlacedShapeText._(part, whole, result);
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

/// A shape on a page: its box in the text of [paragraph], with the top left
/// corner at [x], [y] (twips).
typedef WoPlacedShape = ({WoParagraph paragraph, WoLayoutBox box, int x, int y, bool behindText});

/// A text box on a page, for the caret ([WoTextMap.textBox]): its text, whose
/// box has its middle at [x], [y] (twips), and how far it is turned there
/// (degrees, clockwise).
class WoPlacedTextBox {
  WoPlacedTextBox._(this.shape, this.text, this.area);

  /// The shape with the text.
  final WoPlacedShape shape;

  /// The text, in its own box.
  final WoPlacedShapeText text;

  /// The part of the shape that shows the text: its outline, or the box of the
  /// text if it has none.
  final WoShapePart area;

  /// The middle of the box with the text on the page.
  double get x => shape.x + text.part.centerX;

  /// See [x].
  double get y => shape.y + text.part.centerY;

  /// How far the text is turned around its middle, clockwise, in degrees.
  double get rotation => text.part.rotation;

  /// The text on the page, as it is before it is turned.
  late final WoPlacedContent content = text.whole._moved((y - text.part.height / 2).round(), dx: (x - text.part.width / 2).round());

  /// The place on the page, before the text is turned, that is shown at ([px],
  /// [py]).
  ({int x, int y}) toText(num px, num py) => _turn(px, py, -rotation);

  /// Where the place ([px], [py]) of the text, as it is before it is turned, is shown.
  ({int x, int y}) toPage(num px, num py) => _turn(px, py, rotation);

  ({int x, int y}) _turn(num px, num py, double by) => _turnAround(x, y, px, py, by);

  /// Whether the point of the page is in the shape.
  bool contains(int px, int py) {
    bool isIn(WoShapePart part) {
      final ({int x, int y}) at = _turnAround(shape.x + part.centerX, shape.y + part.centerY, px, py, -part.rotation);
      return (at.x - shape.x - part.centerX).abs() <= part.width / 2 && (at.y - shape.y - part.centerY).abs() <= part.height / 2;
    }

    return isIn(area) || isIn(text.part);
  }
}

({int x, int y}) _turnAround(double x, double y, num px, num py, double by) {
  if (by % 360 == 0) return (x: px.round(), y: py.round());
  final double a = by * pi / 180, dx = px - x, dy = py - y;
  return (x: (x + dx * cos(a) - dy * sin(a)).round(), y: (y + dx * sin(a) + dy * cos(a)).round());
}

/// The edit that makes the shape of a text box as high as the text at [caret]
/// needs, if it is one that follows its text
/// ([WoTextBoxes.fittedHeightOf]); null if it is right, and for other text.
WoEdit? woFitTextBox(WoDocument document, WoTextPoint caret) {
  final WoTextBox? box = document.textBoxOf(caret.paragraph);
  final double? now = box == null ? null : document.fittedHeightOf(box);
  if (box == null || now == null) return null;
  final WoTextPoint? at = document.shapeOf(box);
  final WoShape? shape = at == null ? null : document.objectAt(at.paragraph, at.offset)?.shape;
  final WoShapePart? part = shape?.parts.where((WoShapePart p) => p.text?.isTextOf(box) ?? false).firstOrNull;
  if (shape == null || part == null) return null;
  final int text = _ShapeTexts(document, shape, null, showRevisions: true)._layOut(part, part.text!).height;
  final int height = document.fittedHeightFor(box, text)!;
  // (less is a matter of rounding)
  return (height - now).abs() < 4 ? null : WoFitTextBox(caret, height);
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

  /// The shapes with their places, the lowest first: those behind the text, those
  /// in the lines and those in front of it. With [of] only those of that
  /// paragraph.
  Iterable<WoPlacedShape> placedShapes({WoParagraph? of}) sync* {
    Iterable<WoPlacedShape> floating({required bool behindText}) => floats.isEmpty
        ? const <WoPlacedShape>[]
        : <WoPlacedShape>[
            for (final WoPlacedFloat f in woFloatsInOrder(this, behindText: behindText))
              if (f.object.shape != null && (of == null || f.paragraph == of))
                (paragraph: f.paragraph, box: f.box, x: f.x, y: f.y, behindText: behindText),
          ];
    yield* floating(behindText: true);
    for (final WoPlacedLine placed in lines) {
      if (placed.clipped || of != null && placed.paragraph != of) continue;
      for (final WoLayoutBox box in placed.line.boxes) {
        if (box.object?.shape == null || box.object!.isFloating || box.objectHeight <= 0) continue;
        yield (
          paragraph: placed.paragraph,
          box: box,
          x: placed.x + box.x,
          y: placed.y + placed.line.baseline - box.baselineShift - box.objectHeight,
          behindText: false,
        );
      }
    }
    yield* floating(behindText: false);
  }

  /// The text boxes, the lowest first (not those in text boxes). With [of]
  /// only those attached to that paragraph.
  Iterable<WoPlacedTextBox> textBoxes({WoParagraph? of}) sync* {
    for (final WoPlacedShape shape in placedShapes(of: of)) {
      for (final WoPlacedShapeText text in shape.box.shapeTexts) {
        // the outline comes directly before its text
        final List<WoShapePart> parts = shape.box.object!.shape!.parts;
        final int i = parts.indexWhere((WoShapePart p) => identical(p, text.part));
        final WoShapePart? before = i > 0 ? parts[i - 1] : null;
        yield WoPlacedTextBox._(shape, text, before == null || before.text != null ? text.part : before);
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
