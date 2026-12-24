// Footnotes and endnotes: their text, their references and numbers.

part of '../../wo_docx.dart';

const String _relFootnotes = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes';
const String _relEndnotes = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/endnotes';

/// The two kinds of notes.
enum WoNoteKind {
  /// At the bottom of the page.
  footnote,

  /// At the end of the document or of the section.
  endnote,
}

/// The text of a footnote or endnote, or a separator between the text of
/// the page and its notes (see [WoDocument.note], [WoDocument.noteSeparator]).
class WoNote extends WoBlockContainer {
  WoNote._(super.document, this.kind, super.container) : super._();

  /// Footnote or endnote.
  final WoNoteKind kind;

  /// Its id, see [WoNoteReference.id].
  String get id => _attrW(_container, 'id') ?? '';
}

/// How the notes of a section are placed and numbered
/// ([WoSectionProperties.noteSettings]).
///
/// - `position`: footnotes `pageBottom` or `beneathText`, endnotes
///   `docEnd` or `sectEnd`;
/// - `format`: the number format (`decimal`, `lowerRoman`, `chicago`, …);
/// - `start`: the first number;
/// - `restart`: `continuous`, `eachSect` or `eachPage`.
typedef WoNoteSettings = ({String position, String format, int start, String restart});

/// A reference to a footnote or endnote in the text of a paragraph
/// ([WoDocument.noteReferencesOf]).
class WoNoteReference {
  WoNoteReference._(this.kind, this.id, this.paragraph, this.offset, this.section, this.settings,
      {required this.isCustom, required int number})
      : _number = number;

  /// Footnote or endnote.
  final WoNoteKind kind;

  /// The id of the note, see [WoDocument.note].
  final String id;

  /// The paragraph of the reference.
  final WoParagraph paragraph;

  /// The place of the reference in the text of [paragraph] (one
  /// [woObjectCharacter]).
  final int offset;

  /// The index of the section it is in.
  final int section;

  /// The settings of the section.
  final WoNoteSettings settings;

  /// Whether the text after the reference is its mark (`*`) instead of a
  /// number. It is not counted.
  final bool isCustom;

  final int _number;

  /// Whether the numbers start again on every page: [mark] is then only a
  /// guess, the layout knows the number ([markFor]).
  bool get isNumberedByPage => settings.restart == 'eachPage' && !isCustom;

  /// What the text shows at the reference: the number in its format, nothing
  /// for a custom mark.
  String get mark => isCustom ? '' : noteMark;

  /// What the note shows as its number. For a custom mark it is the number
  /// that the next note gets, as in Word.
  String get noteMark => markFor(_number);

  /// The mark of the note that is the [index]th one (from 0) counted.
  String markFor(int index) => _noteNumber(settings.start + index, settings.format);
}

String _noteNumber(int n, String format) {
  if (format != 'chicago') return _formatNumber(n, format);
  const List<String> marks = <String>['*', '†', '‡', '§'];
  return n < 1 ? '$n' : marks[(n - 1) % 4] * ((n - 1) ~/ 4 + 1);
}

/// The settings for notes of a section.
extension WoSectionNotes on WoSectionProperties {
  /// How footnotes or endnotes are placed and numbered (`w:footnotePr`,
  /// `w:endnotePr`). As in Word, the settings of the document only give
  /// the position; its number format and start are not used.
  WoNoteSettings noteSettings(WoNoteKind kind) {
    final bool foot = kind == WoNoteKind.footnote;
    final String name = foot ? 'footnotePr' : 'endnotePr';
    final XmlElement? pr = _child(name);
    final String? settingsPart = document.package.partOfType(document.mainPart, woRelSettings);
    final XmlElement? general =
        settingsPart == null ? null : _childW(document.package.xmlOf(settingsPart).rootElement, name);
    String? value(XmlElement? parent, String local) => parent == null ? null : _childValW(parent, local);
    return (
      position: value(pr, 'pos') ?? value(general, 'pos') ?? (foot ? 'pageBottom' : 'docEnd'),
      format: value(pr, 'numFmt') ?? (foot ? 'decimal' : 'lowerRoman'),
      start: _int(value(pr, 'numStart')) ?? 1,
      restart: value(pr, 'numRestart') ?? 'continuous',
    );
  }
}

// The notes of a document as last read: references by paragraph and in the
// order of the document.
class _WoNotes {
  final Map<XmlElement, List<WoNoteReference>> byParagraph = <XmlElement, List<WoNoteReference>>{};
  final List<WoNoteReference> all = <WoNoteReference>[];
  final Map<(WoNoteKind, String), XmlElement> byId = <(WoNoteKind, String), XmlElement>{};
}

// Whether a paragraph has references to notes. An edit replaces the
// paragraphs it changes, so this stays true for an element.
final Expando<bool> _hasNotes = Expando<bool>('has notes');

/// The footnotes and endnotes of a document.
extension WoDocumentNotes on WoDocument {
  String? _notesPart(WoNoteKind kind) {
    final String? part = package.partOfType(mainPart, kind == WoNoteKind.footnote ? _relFootnotes : _relEndnotes);
    return part != null && package.hasPart(part) ? part : null;
  }

  Iterable<XmlElement> _notesOf(WoNoteKind kind) {
    final String? part = _notesPart(kind);
    return part == null ? const <XmlElement>[] : _childrenW(package.xmlOf(part).rootElement, kind.name);
  }

  /// The note with [id] (see [WoNoteReference.id]), null if the document
  /// does not have it.
  WoNote? note(WoNoteKind kind, String id) {
    final XmlElement? e = _readNotes().byId[(kind, id)];
    return e == null ? null : WoNote._(this, kind, e);
  }

  /// What stands above the notes, usually a short line; with [continued]
  /// above endnotes that go on from the page before. Null if the document
  /// does not define it.
  WoNote? noteSeparator(WoNoteKind kind, {bool continued = false}) {
    final String type = continued ? 'continuationSeparator' : 'separator';
    for (final XmlElement e in _notesOf(kind)) {
      if (_attrW(e, 'type') == type) return WoNote._(this, kind, e);
    }
    return null;
  }

  /// The references to notes in the body, in the order of the document.
  List<WoNoteReference> get noteReferences => _readNotes().all;

  /// The references to notes in [paragraph], first to last.
  List<WoNoteReference> noteReferencesOf(WoParagraph paragraph) =>
      _readNotes().byParagraph[paragraph._element] ?? const <WoNoteReference>[];

  _WoNotes _readNotes() {
    final _WoNotes? cached = _notes;
    if (cached != null && _notesAt == _changes) return cached;
    final _WoNotes notes = _WoNotes();
    for (final WoNoteKind kind in WoNoteKind.values) {
      for (final XmlElement e in _notesOf(kind)) {
        notes.byId[(kind, _attrW(e, 'id') ?? '')] = e;
      }
    }
    if (_notesPart(WoNoteKind.footnote) != null || _notesPart(WoNoteKind.endnote) != null) {
      final List<WoSection> list = sections;
      int section = 0;
      Map<WoNoteKind, WoNoteSettings>? settings;
      final Map<WoNoteKind, int> counted = <WoNoteKind, int>{for (final WoNoteKind k in WoNoteKind.values) k: 0};
      // the count where the section starts
      Map<WoNoteKind, int> before = <WoNoteKind, int>{...counted};
      for (final WoParagraph p in paragraphs) {
        if (_hasNotes[p._element] ??= _containsNotes(p._element)) {
          settings ??= <WoNoteKind, WoNoteSettings>{
            for (final WoNoteKind k in WoNoteKind.values) k: list[section].properties.noteSettings(k),
          };
          int offset = 0;
          for (final WoRun run in p.runs) {
            for (final XmlElement e in run._element.childElements) {
              final WoNoteKind? kind = _isW(e, 'footnoteReference')
                  ? WoNoteKind.footnote
                  : _isW(e, 'endnoteReference')
                      ? WoNoteKind.endnote
                      : null;
              if (kind != null) {
                final String? custom = _attrW(e, 'customMarkFollows');
                final WoNoteReference reference = WoNoteReference._(
                    kind, _attrW(e, 'id') ?? '', p, offset, section, settings[kind]!,
                    isCustom: custom != null && !const <String>{'0', 'false', 'off'}.contains(custom),
                    number: counted[kind]! - (settings[kind]!.restart == 'continuous' ? 0 : before[kind]!));
                notes.all.add(reference);
                (notes.byParagraph[p._element] ??= <WoNoteReference>[]).add(reference);
                if (!reference.isCustom) counted[kind] = counted[kind]! + 1;
              }
              offset += WoRun._textOfElement(e).length;
            }
          }
        }
        if (identical(p._element.parent, _body) && section + 1 < list.length) {
          final XmlElement? pPr = _childW(p._element, 'pPr');
          if (pPr != null && _childW(pPr, 'sectPr') != null) {
            section++;
            settings = null;
            // notes of sections that start again count for later ones, too
            before = <WoNoteKind, int>{...counted};
          }
        }
      }
    }
    _notes = notes;
    _notesAt = _changes;
    return notes;
  }
}

bool _containsNotes(XmlElement element) {
  for (final XmlElement e in element.childElements) {
    if (_isW(e, 'footnoteReference') || _isW(e, 'endnoteReference')) return true;
    if (!_isW(e, 't') && _containsNotes(e)) return true;
  }
  return false;
}
