// The commands that read the document.

part of '../wo_automation.dart';

class _ReadCommands extends _DocumentCommands {
  _ReadCommands(super.host);

  WoDataCommand _read(String id, String description, List<WoParamSpec> specs,
          Map<String, Object?> Function(WoParamReader p) run) =>
      WoDataCommand(
          id: id,
          label: id,
          description: description,
          specs: specs,
          access: WoAccess.read,
          run: (WoParamReader p) {
            _ensureIds();
            return <String, Object?>{...run(p), 'version': history.version};
          });

  static const WoParamSpec _partSpec = WoParamSpec('part', WoParamType.string,
      required: false,
      values: _parts,
      description: 'The text itself (body, if left out), the headers and footers, the footnotes and endnotes, or the text '
          'in text boxes and other shapes');

  List<WoCommand<Object>> create() => <WoCommand<Object>>[
        _read('doc.info', 'Name, size, page and state of the document', const <WoParamSpec>[], _info),
        _read('doc.outline', 'The headings of the document with their levels', const <WoParamSpec>[],
            (_) => <String, Object?>{
                  'headings': <Object?>[
                    for (final ({WoParagraph paragraph, int level}) h in document.headings)
                      <String, Object?>{'paragraph': _id(h.paragraph), 'level': h.level, 'text': h.paragraph.text},
                  ],
                }),
        _read(
            'doc.read',
            'The text, paragraph by paragraph, with style, list and table cell. In the text \\n is a line break, \\f a '
                'page break and U+FFFC a picture or the reference to a note. If there is more, "next" is the paragraph '
                'to go on from',
            const <WoParamSpec>[
              WoParamSpec('from', WoParamType.string, required: false, description: 'Id of the first paragraph; the first one of the part if left out'),
              WoParamSpec('count', WoParamType.integer, required: false, minimum: 1, maximum: 1000, description: 'How many paragraphs at most, 100 if left out'),
              _partSpec,
            ],
            _readText),
        _read('doc.formatting', 'The formatting of a paragraph and of its text, piece by piece, with its links',
            const <WoParamSpec>[_paragraphSpec], _formatting),
        _read(
            'doc.find',
            'The places where a text is found',
            const <WoParamSpec>[
              WoParamSpec('text', WoParamType.string, description: 'The text to look for, within a paragraph'),
              WoParamSpec('matchCase', WoParamType.boolean, required: false, description: 'Upper and lower case must be the same'),
              WoParamSpec('wholeWords', WoParamType.boolean, required: false, description: 'Only whole words'),
              WoParamSpec('limit', WoParamType.integer, required: false, minimum: 1, maximum: 1000, description: 'How many places at most, 100 if left out'),
              _partSpec,
            ],
            _findText),
        _read('doc.tables', 'The tables of the body: size and the paragraphs of their cells', const <WoParamSpec>[],
            (_) => _tables()),
        _read('doc.notes', 'The footnotes and endnotes', const <WoParamSpec>[], (_) => _notes()),
        _read('doc.comments', 'The comments with their answers', const <WoParamSpec>[], (_) => _comments()),
        _read('doc.styles', 'The names of the paragraph styles for doc.set_style', const <WoParamSpec>[],
            (_) => <String, Object?>{
                  'inDocument': <String>[for (final String name in document.formats.paragraphStyleNames) _shownStyle(name)],
                  'builtIn': woBuiltInParagraphStyles,
                }),
      ];

  Map<String, Object?> _info(WoParamReader p) {
    final WoSectionProperties page = document.sections.first.properties;
    double? length(int? twips) => twips == null ? null : _points(twips);
    return <String, Object?>{
      for (final MapEntry<String, Object?> e in host.documentInfo.entries)
        // (the folders of the user are only for programs that work with files)
        if (e.key != 'location' || (p.grant?.access.includes(WoAccess.files) ?? true)) e.key: e.value,
      'paragraphs': document.paragraphs.length,
      'sections': document.sections.length,
      'comments': document.commentThreads.length,
      'notes': document.noteReferences.length,
      'modified': history.isModified,
      'page': <String, Object?>{
        'width': ?length(page.pageWidth),
        'height': ?length(page.pageHeight),
        'marginTop': ?length(page.marginTop),
        'marginBottom': ?length(page.marginBottom),
        'marginLeft': ?length(page.marginLeft),
        'marginRight': ?length(page.marginRight),
      },
    };
  }

  // The table cells of the paragraphs of the body, all from 1; of a table in a
  // table the inner one.
  Map<WoParagraph, Map<String, Object?>> _cells() {
    final Map<WoParagraph, Map<String, Object?>> result = <WoParagraph, Map<String, Object?>>{};
    int tables = 0;
    void visit(Iterable<WoBlock> blocks) {
      for (final WoBlock block in blocks) {
        if (block is WoContentControl) visit(block.content.blocks);
        if (block is! WoTable) continue;
        final int number = ++tables;
        final List<WoTableRow> rows = block.rows;
        for (int r = 0; r < rows.length; r++) {
          int column = rows[r].gridBefore + 1;
          for (final WoTableCell cell in rows[r].cells) {
            for (final WoBlock inner in cell.blocks) {
              if (inner is WoParagraph) {
                result[inner] = <String, Object?>{'table': number, 'row': r + 1, 'column': column};
              }
            }
            visit(cell.blocks);
            column += cell.gridSpan;
          }
        }
      }
    }

    visit(document.body.blocks);
    return result;
  }

  Map<String, Object?> _readText(WoParamReader p) {
    final String part = p.optionalString('part') ?? 'body';
    final int count = p.optionalInteger('count') ?? 100;
    final List<WoParagraph> all = _paragraphsOf(part).toList();
    int from = 0;
    final String? id = p.optionalString('from');
    if (id != null) {
      from = all.indexWhere((WoParagraph q) => q.paraId == id.trim().toUpperCase());
      if (from < 0) throw WoCommandException('there is no paragraph "$id" in the $part', WoCommandError.notFound);
    }
    final int to = from + count < all.length ? from + count : all.length;
    final Map<WoParagraph, Map<String, Object?>> cells =
        part == 'body' ? _cells() : const <WoParagraph, Map<String, Object?>>{};
    return <String, Object?>{
      'paragraphs': <Object?>[
        for (final WoParagraph q in all.sublist(from, to))
          <String, Object?>{
            'paragraph': _id(q),
            'text': q.text,
            'style': ?_styleName(q),
            'list': ?_list(q),
            'cell': ?cells[q],
          },
      ],
      if (to < all.length) 'next': _id(all[to]),
      'total': all.length,
    };
  }

  // Word writes "heading 1" into the file and shows "Heading 1", as doc.styles
  // does.
  static String _shownStyle(String name) => woBuiltInParagraphStyles
      .firstWhere((String s) => s.toLowerCase() == name.toLowerCase(), orElse: () => name);

  String? _styleName(WoParagraph p) {
    final String? name = document.formats.paragraphStyleName(p);
    return name == null ? null : _shownStyle(name);
  }

  Map<String, Object?>? _list(WoParagraph p) {
    final WoListKind? kind = woListKindOf(document, p);
    if (kind == null) return null;
    return <String, Object?>{
      'kind': kind.name,
      'level': document.formats.listOf(p)!.level + 1,
      'label': ?document.listLabel(p)?.text,
    };
  }

  Map<String, Object?> _formatting(WoParamReader p) {
    final WoParagraph q = _find(p.string('paragraph'));
    final WoParagraphFormat f = document.formats.paragraphFormat(q);
    final List<Map<String, Object?>> pieces = <Map<String, Object?>>[];
    int at = 0;
    Map<String, Object?>? last;
    WoRunFormat? lastFormat;
    for (final WoRun run in q.runs) {
      final String text = run.text;
      if (text.isEmpty) continue;
      final WoRunFormat format = document.formats.runFormat(q, run);
      if (last != null && format == lastFormat) {
        last['end'] = at + text.length;
      } else {
        pieces.add(last = <String, Object?>{'start': at, 'end': at + text.length, ..._characterJson(format)});
        lastFormat = format;
      }
      at += text.length;
    }
    return <String, Object?>{
      'paragraph': _id(q),
      'style': ?_styleName(q),
      'list': ?_list(q),
      'alignment': f.alignment == 'both' ? 'justify' : f.alignment,
      'indentLeft': _points(f.indentLeft),
      'indentRight': _points(f.indentRight),
      'indentFirstLine': _points(f.indentFirstLine),
      'spaceBefore': _points(f.spaceBefore),
      'spaceAfter': _points(f.spaceAfter),
      if (f.lineRule == 'auto') 'lineSpacing': f.lineSpacing / 240 else 'lineHeight': _points(f.lineSpacing),
      'shading': ?f.shading,
      'keepWithNext': f.keepWithNext,
      'keepLines': f.keepLines,
      'pageBreakBefore': f.pageBreakBefore,
      'widowControl': f.widowControl,
      'text': pieces,
      'links': <Object?>[
        for (final WoLink link in document.linksOf(q))
          <String, Object?>{'start': link.start, 'end': link.end, 'url': ?link.url, 'bookmark': ?link.anchor},
      ],
    };
  }

  Map<String, Object?> _characterJson(WoRunFormat f) => <String, Object?>{
        'font': f.font,
        'size': f.fontSize / 2,
        'bold': f.bold,
        'italic': f.italic,
        if (f.strike) 'strike': true,
        'underline': ?f.underline,
        'color': ?f.color,
        'highlight': ?f.highlight,
        'verticalAlign': ?f.verticalAlign,
        if (f.hidden) 'hidden': true,
      };

  Map<String, Object?> _findText(WoParamReader p) {
    final String text = p.string('text');
    if (text.isEmpty) throw const WoCommandException('doc.find: the text is empty');
    final int limit = p.optionalInteger('limit') ?? 100;
    final List<WoTextMatch> found = document.find(
        WoSearch(text,
            matchCase: p.optionalBoolean('matchCase') ?? false, wholeWords: p.optionalBoolean('wholeWords') ?? false),
        paragraphs: _paragraphsOf(p.optionalString('part') ?? 'body'));
    return <String, Object?>{
      'total': found.length,
      'matches': <Object?>[
        for (final WoTextMatch m in found.take(limit))
          <String, Object?>{
            'paragraph': _id(m.paragraph),
            'start': m.start,
            'end': m.end,
            'context': m.paragraph.text.substring(
                (m.start - 40).clamp(0, m.start), (m.end + 40).clamp(m.end, m.paragraph.text.length)),
          },
      ],
    };
  }

  Map<String, Object?> _tables() {
    final List<Map<String, Object?>> tables = <Map<String, Object?>>[];
    void visit(Iterable<WoBlock> blocks) {
      for (final WoBlock block in blocks) {
        if (block is WoContentControl) visit(block.content.blocks);
        if (block is! WoTable) continue;
        tables.add(<String, Object?>{
          'table': tables.length + 1,
          'columns': block.gridColumns.length,
          'rows': <Object?>[
            for (final WoTableRow row in block.rows)
              <Object?>[
                for (final WoTableCell cell in row.cells)
                  <String, Object?>{
                    'paragraphs': <String>[for (final WoParagraph q in cell.paragraphs) _id(q)],
                    'text': cell.paragraphs.map((WoParagraph q) => q.text).join('\n'),
                    if (cell.gridSpan > 1) 'columnSpan': cell.gridSpan,
                    if (cell.verticalMerge == 'continue') 'mergedIntoAbove': true,
                  },
              ],
          ],
        });
        for (final WoTableRow row in block.rows) {
          for (final WoTableCell cell in row.cells) {
            visit(cell.blocks);
          }
        }
      }
    }

    visit(document.body.blocks);
    return <String, Object?>{'tables': tables};
  }

  Map<String, Object?> _notes() => <String, Object?>{
        'notes': <Object?>[
          for (final WoNoteReference r in document.noteReferences)
            <String, Object?>{
              'kind': r.kind.name,
              'reference': <String, Object?>{'paragraph': _id(r.paragraph), 'offset': r.offset},
              'paragraphs': <Object?>[
                for (final WoParagraph q in document.note(r.kind, r.id)?.paragraphs ?? const <WoParagraph>[])
                  <String, Object?>{'paragraph': _id(q), 'text': q.text},
              ],
            },
        ],
      };

  Map<String, Object?> _comments() {
    Map<String, Object?> comment(WoComment c) =>
        <String, Object?>{'comment': c.id, 'author': c.author, 'date': ?c.date?.toIso8601String(), 'text': c.text};
    return <String, Object?>{
      'comments': <Object?>[
        for (final WoCommentThread t in document.commentThreads)
          <String, Object?>{
            ...comment(t.comment),
            'resolved': t.isResolved,
            'start': _placeJson(t.start),
            'end': _placeJson(t.end),
            'answers': <Object?>[for (final WoComment r in t.replies) comment(r)],
          },
      ],
    };
  }
}
