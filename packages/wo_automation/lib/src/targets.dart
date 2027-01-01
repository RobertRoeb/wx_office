// Finding the places that the parameters name.

part of '../wo_automation.dart';

const WoParamSpec _paragraphSpec =
    WoParamSpec('paragraph', WoParamType.string, description: 'Id of the paragraph, from doc.read, doc.find or doc.outline');
const WoParamSpec _startSpec = WoParamSpec('start', WoParamType.integer,
    required: false, minimum: 0, description: 'Offset where the text begins; the start of the paragraph if left out');
const WoParamSpec _endSpec = WoParamSpec('end', WoParamType.integer,
    required: false, minimum: 0, description: 'Offset where the text ends; the end of the (last) paragraph if left out');
const WoParamSpec _endParagraphSpec = WoParamSpec('endParagraph', WoParamType.string,
    required: false, description: 'Id of the last paragraph, for several paragraphs');
const WoParamSpec _versionSpec = WoParamSpec('version', WoParamType.integer,
    required: false,
    description: 'The version the offsets were read from; the edit is refused if the document has changed since');

const List<String> _parts = <String>['body', 'headers', 'notes', 'textBoxes'];

// The paragraphs of [part] of [document] in reading order: body, headers (with
// footers), notes or the text boxes in the body and the headers.
Iterable<WoParagraph> _partParagraphs(WoDocument document, String part) sync* {
  switch (part) {
    case 'headers':
      final Set<String> seen = <String>{};
      for (final WoSection section in document.sections) {
        for (final String name in <String>[
          ...section.properties.headerParts.values,
          ...section.properties.footerParts.values,
        ]) {
          if (seen.add(name)) yield* document.headerFooter(name)?.paragraphs ?? const <WoParagraph>[];
        }
      }
    case 'notes':
      final Set<(WoNoteKind, String)> seen = <(WoNoteKind, String)>{};
      for (final WoNoteReference r in document.noteReferences) {
        if (seen.add((r.kind, r.id))) yield* document.note(r.kind, r.id)?.paragraphs ?? const <WoParagraph>[];
      }
    case 'textBoxes':
      for (final String around in const <String>['body', 'headers']) {
        yield* document
            .withTextBoxes(_partParagraphs(document, around))
            .where((WoParagraph p) => document.textBoxOf(p) != null);
      }
    default:
      yield* document.paragraphs;
  }
}

/// The document commands share: looking up paragraphs, checking places.
abstract class _DocumentCommands {
  _DocumentCommands(this.host);

  final WoAutomationHost host;

  WoHistory get history => host.history;
  WoDocument get document => history.document;

  Iterable<WoParagraph> _paragraphsOf(String part) => _partParagraphs(document, part);

  // Gives every paragraph an id if one is missing or used twice. That is no
  // edit: it cannot be seen, and saving a changed document does it too.
  void _ensureIds() {
    final Set<String> ids = <String>{};
    for (final String part in _parts) {
      for (final WoParagraph p in _paragraphsOf(part)) {
        final String? id = p.paraId;
        if (id != null && woIsValidParaId(id) && ids.add(id)) continue;
        document.ensureParaIds();
        return;
      }
    }
  }

  WoParagraph _find(String id) {
    final String wanted = id.trim().toUpperCase();
    for (final String part in _parts) {
      for (final WoParagraph p in _paragraphsOf(part)) {
        if (p.paraId == wanted) return p;
      }
    }
    throw WoCommandException('there is no paragraph "$id"', WoCommandError.notFound);
  }

  int _offset(WoParagraph paragraph, String name, int? offset, int fallback) {
    final int at = offset ?? fallback;
    if (at >= 0 && at <= paragraph.text.length) return at;
    throw WoCommandException('$name $at is behind the end of the paragraph (${paragraph.text.length})');
  }

  WoTextPoint _point(WoParamReader p, {String paragraph = 'paragraph', String offset = 'offset', int? fallback}) {
    final WoParagraph at = _find(p.string(paragraph));
    return (paragraph: at, offset: _offset(at, offset, p.optionalInteger(offset), fallback ?? at.text.length));
  }

  // paragraph, start, endParagraph, end
  (WoTextPoint, WoTextPoint) _range(WoParamReader p) {
    final WoTextPoint start = _point(p, offset: 'start', fallback: 0);
    final String? last = p.optionalString('endParagraph');
    final WoParagraph endParagraph = last == null ? start.paragraph : _find(last);
    final int end = _offset(endParagraph, 'end', p.optionalInteger('end'), endParagraph.text.length);
    if (start.paragraph == endParagraph && end < start.offset) {
      throw WoCommandException('end $end is before start ${start.offset}');
    }
    return (start, (paragraph: endParagraph, offset: end));
  }

  // The first and the last paragraph of the range.
  (WoTextPoint, WoTextPoint) _wholeParagraphs(WoParamReader p) {
    final WoParagraph first = _find(p.string('paragraph'));
    final String? last = p.optionalString('endParagraph');
    final WoParagraph end = last == null ? first : _find(last);
    return ((paragraph: first, offset: 0), (paragraph: end, offset: end.text.length));
  }

  String _id(WoParagraph paragraph) {
    if (paragraph.paraId == null) document.ensureParaIds();
    return paragraph.paraId ?? '';
  }

  Map<String, Object?> _placeJson(WoTextPoint point) =>
      <String, Object?>{'paragraph': _id(point.paragraph), 'offset': point.offset};
}

double _points(int twips) => twips / 20;
int _twips(double points) => (points * 20).round();
