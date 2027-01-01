// The commands that change the document.

part of '../wo_automation.dart';

const List<String> _highlights = <String>[
  'none', 'yellow', 'green', 'cyan', 'magenta', 'blue', 'red', 'darkBlue', 'darkCyan', 'darkGreen', //
  'darkMagenta', 'darkRed', 'darkYellow', 'darkGray', 'lightGray', 'black', 'white',
];

class _EditCommands extends _DocumentCommands {
  _EditCommands(super.host);

  // A command that changes the document in one undo step named [label]; [run]
  // applies the edits with [WoHistory.apply].
  WoDataCommand _edit(String id, String label, String description, List<WoParamSpec> specs,
          Map<String, Object?> Function(WoParamReader p) run) =>
      WoDataCommand(
          id: id,
          label: label,
          description: description,
          specs: <WoParamSpec>[...specs, _versionSpec],
          run: (WoParamReader p) => _change(label, p, () => run(p)));

  // Runs [run] as one undo step, if the document is that of the parameter
  // "version".
  Map<String, Object?> _change(String label, WoParamReader p, Map<String, Object?> Function() run) {
    final int? version = p.optionalInteger('version');
    if (version != null && version != history.version) {
      throw WoCommandException('the document has changed (version ${history.version}, not $version): read it again',
          WoCommandError.conflict);
    }
    _ensureIds();
    Map<String, Object?> result = const <String, Object?>{};
    try {
      host.edit(() => result = history.transact(label, run));
    } on WoDocxException catch (e) {
      throw WoCommandException('${p.commandId}: ${e.message}', WoCommandError.failed);
    }
    return <String, Object?>{...result, 'version': history.version};
  }

  WoDataCommand _step(String id, String label, String description,
          {required bool Function(WoHistory history) history, required void Function(WoHistory history) run}) =>
      WoDataCommand(
          id: id,
          label: label,
          description: description,
          specs: const <WoParamSpec>[],
          isEnabled: () => history(host.history),
          run: (WoParamReader p) {
            host.edit(() => run(host.history));
            return <String, Object?>{'version': host.history.version};
          });

  static const WoParamSpec _authorSpec = WoParamSpec('author', WoParamType.string,
      required: false, description: 'Who writes it; the user if left out');

  static const WoParamSpec _commentSpec =
      WoParamSpec('comment', WoParamType.string, description: 'Id of the comment, from doc.comments');

  List<WoCommand<Object>> create() => <WoCommand<Object>>[
        // ---- Undo ----
        _step('doc.undo', woTrMark('Undo'), 'Undoes the last change of the document, whoever made it', history: (WoHistory h) => h.canUndo, run: (WoHistory h) => h.undo()),
        _step('doc.redo', woTrMark('Redo'), 'Does the change undone last again', history: (WoHistory h) => h.canRedo, run: (WoHistory h) => h.redo()),

        // ---- Text ----
        _edit(
            'doc.insert_text',
            woTrMark('Insert text'),
            'Inserts text in a paragraph, with the formatting of the text before it. A line feed begins a new '
                'paragraph. Returns the place behind the text',
            const <WoParamSpec>[
              _paragraphSpec,
              WoParamSpec('offset', WoParamType.integer, required: false, minimum: 0, description: 'Where the text goes; the end of the paragraph if left out'),
              WoParamSpec('text', WoParamType.string),
            ],
            (WoParamReader p) => <String, Object?>{'end': _placeJson(_insert(_point(p), p.string('text')))}),
        _edit(
            'doc.insert_paragraphs',
            woTrMark('Insert text'),
            'Inserts new paragraphs, one for every line of the text, after or before a paragraph. Without a style '
                'they get that of the paragraph before them, or the one that follows it (Normal after a heading). '
                'Returns their ids',
            const <WoParamSpec>[
              WoParamSpec('after', WoParamType.string, required: false, description: 'Id of the paragraph before them'),
              WoParamSpec('before', WoParamType.string, required: false, description: 'Id of the paragraph after them; give this or "after"'),
              WoParamSpec('text', WoParamType.string),
              WoParamSpec('style', WoParamType.string, required: false, description: 'Name of a paragraph style, see doc.styles'),
            ],
            _insertParagraphs),
        _edit(
            'doc.replace_text',
            woTrMark('Replace'),
            'Replaces text; the new text has the formatting of the first character it replaces. Without start and '
                'end the whole text of the paragraph. A line feed begins a new paragraph; an empty text deletes',
            const <WoParamSpec>[_paragraphSpec, _startSpec, _endSpec, WoParamSpec('text', WoParamType.string)],
            _replaceText),
        _edit(
            'doc.replace_all',
            woTrMark('Replace all'),
            'Replaces a text wherever it is found in the body and its text boxes. Returns how often',
            const <WoParamSpec>[
              WoParamSpec('text', WoParamType.string, description: 'The text to look for'),
              WoParamSpec('replacement', WoParamType.string, description: 'What replaces it; may be empty'),
              WoParamSpec('matchCase', WoParamType.boolean, required: false, description: 'Upper and lower case must be the same; without it the new text takes over capitals'),
              WoParamSpec('wholeWords', WoParamType.boolean, required: false, description: 'Only whole words'),
            ],
            _replaceAll),
        _edit(
            'doc.delete_text',
            woTrMark('Delete'),
            'Deletes text; over several paragraphs what is left of the first and the last is joined',
            const <WoParamSpec>[_paragraphSpec, _startSpec, _endParagraphSpec, _endSpec],
            (WoParamReader p) {
              final (WoTextPoint start, WoTextPoint end) = _range(p);
              return start == end ? _placeJson(start) : _placeJson(history.apply(WoDeleteText(start, end)).caret);
            }),
        _edit('doc.delete_paragraphs', woTrMark('Delete'),
            'Deletes whole paragraphs and what is between them', const <WoParamSpec>[_paragraphSpec, _endParagraphSpec],
            (WoParamReader p) {
          final (WoTextPoint first, WoTextPoint last) = _wholeParagraphs(p);
          history.apply(WoDeleteParagraphs(first.paragraph, last.paragraph));
          return const <String, Object?>{};
        }),

        // ---- Formatting ----
        _edit(
            'doc.format_text',
            woTrMark('Formatting'),
            'Formats text; what is left out stays as it is. Without start and end the whole paragraph',
            const <WoParamSpec>[
              _paragraphSpec, _startSpec, _endParagraphSpec, _endSpec, //
              WoParamSpec('bold', WoParamType.boolean, required: false),
              WoParamSpec('italic', WoParamType.boolean, required: false),
              WoParamSpec('strike', WoParamType.boolean, required: false),
              WoParamSpec('underline', WoParamType.string, required: false, values: <String>['none', 'single', 'double', 'dotted', 'dash', 'wave']),
              WoParamSpec('verticalAlign', WoParamType.string, required: false, values: <String>['baseline', 'superscript', 'subscript']),
              WoParamSpec('font', WoParamType.string, required: false, description: 'Name of the font'),
              WoParamSpec('size', WoParamType.number, required: false, minimum: 1, maximum: 1638, description: 'Font size in points'),
              WoParamSpec('color', WoParamType.string, required: false, description: '#RRGGBB, or auto'),
              WoParamSpec('highlight', WoParamType.string, required: false, values: _highlights),
            ],
            _formatText),
        _edit(
            'doc.format_paragraphs',
            woTrMark('Paragraph formatting'),
            'Formats paragraphs; what is left out stays as it is. Lengths in points',
            const <WoParamSpec>[
              _paragraphSpec, _endParagraphSpec, //
              WoParamSpec('alignment', WoParamType.string, required: false, values: <String>['left', 'center', 'right', 'justify']),
              WoParamSpec('indentLeft', WoParamType.number, required: false, minimum: -1584, maximum: 1584),
              WoParamSpec('indentRight', WoParamType.number, required: false, minimum: -1584, maximum: 1584),
              WoParamSpec('indentFirstLine', WoParamType.number, required: false, minimum: -1584, maximum: 1584, description: 'Relative to the left indent; negative for a hanging indent'),
              WoParamSpec('spaceBefore', WoParamType.number, required: false, minimum: 0, maximum: 1584),
              WoParamSpec('spaceAfter', WoParamType.number, required: false, minimum: 0, maximum: 1584),
              WoParamSpec('lineSpacing', WoParamType.number, required: false, minimum: 0.1, maximum: 100, description: 'In lines, e.g. 1.5'),
              WoParamSpec('shading', WoParamType.string, required: false, description: 'Background: #RRGGBB, or none'),
              WoParamSpec('keepWithNext', WoParamType.boolean, required: false, description: 'On the page of the next paragraph'),
              WoParamSpec('keepLines', WoParamType.boolean, required: false, description: 'All lines on one page'),
              WoParamSpec('pageBreakBefore', WoParamType.boolean, required: false, description: 'Begins on a new page'),
              WoParamSpec('widowControl', WoParamType.boolean, required: false, description: 'No single line alone on a page'),
            ],
            _formatParagraphs),
        _edit(
            'doc.set_style',
            woTrMark('Style'),
            'Gives paragraphs a paragraph style',
            const <WoParamSpec>[
              _paragraphSpec, _endParagraphSpec, //
              WoParamSpec('style', WoParamType.string, description: 'Name of the style, see doc.styles; e.g. Heading 1'),
            ], (WoParamReader p) {
          final (WoTextPoint start, WoTextPoint end) = _wholeParagraphs(p);
          return _changed(history.apply(WoSetParagraphStyle(start, end, p.string('style'))));
        }),
        _edit(
            'doc.set_list',
            woTrMark('List'),
            'Makes paragraphs a list, or takes them out of one. Goes on with the list directly before them',
            const <WoParamSpec>[
              _paragraphSpec, _endParagraphSpec, //
              WoParamSpec('kind', WoParamType.string, values: <String>['bullet', 'number', 'none']),
              WoParamSpec('level', WoParamType.integer, required: false, minimum: 1, maximum: 9, description: 'The level of all of them; what they have if left out'),
            ],
            _setList),
        _edit(
            'doc.set_link',
            woTrMark('Link'),
            'Makes text a link to an address or to a heading; with neither removes the links there',
            const <WoParamSpec>[
              _paragraphSpec, _startSpec, _endSpec, //
              WoParamSpec('url', WoParamType.string, required: false, description: 'https, http, mailto, tel or ftp'),
              WoParamSpec('heading', WoParamType.string, required: false, description: 'Id of a paragraph of the document to go to'),
              WoParamSpec('text', WoParamType.string, required: false, description: 'New text of the link'),
            ],
            _setLink),

        // ---- Pictures ----
        WoDataCommand(
            id: 'doc.insert_picture',
            label: woTrMark('Picture'),
            description: 'Inserts a picture (PNG, JPEG, GIF, BMP${_pictures == null ? '' : ', SVG'}) into the text, or with "after" in a new paragraph of '
                'its own. ${_pictures == null ? 'The picture is given as "data"' : 'Give one of "svg", "imageWindow", "path" '
                    'and "data"; best for diagrams, charts, icons and logos is "svg", which stays sharp at any size, and '
                    '"imageWindow" for what was made with the image_ or drawing_ tools'}. Without width and '
                'height it has its natural size; it never gets wider than the text. Returns its place and size',
            specs: <WoParamSpec>[
              const WoParamSpec('paragraph', WoParamType.string, required: false, description: 'Id of the paragraph it is inserted into; give this or "after"'),
              const WoParamSpec('offset', WoParamType.integer, required: false, minimum: 0, description: 'Where in the paragraph; its end if left out'),
              const WoParamSpec('after', WoParamType.string, required: false, description: 'Id of the paragraph after which it gets a paragraph of its own'),
              if (_pictures != null) ...const <WoParamSpec>[
                WoParamSpec('svg', WoParamType.string, required: false, description: 'The text of an SVG drawing, with a viewBox. Everybody sees it alike with paths, '
                    'basic shapes, groups, use, transformations, gradients, clipPath, opacity and dashes. With text, filters, masks, '
                    'patterns or markers it is shown as an image made of it: better draw arrow heads as paths and put text into the document'),
                WoParamSpec('imageWindow', WoParamType.integer, required: false, description: 'Number of a window with an image or a drawing (list_windows), as it is now'),
                WoParamSpec('path', WoParamType.string, required: false, description: 'Absolute path of an image file, in a folder that the user allows'),
                WoParamSpec('place', WoParamType.string, required: false, description: 'Where the path is, as with file.open_path; this computer if left out'),
              ],
              const WoParamSpec('data', WoParamType.string, required: false, description: 'The image file in base64; for small pictures'),
              const WoParamSpec('width', WoParamType.number, required: false, minimum: 1, maximum: 1584, description: 'Width in points; if only one of width and height is given, the other follows from it'),
              const WoParamSpec('height', WoParamType.number, required: false, minimum: 1, maximum: 1584),
              const WoParamSpec('description', WoParamType.string, required: false, description: 'What the picture shows, for people who cannot see it (alternative text)'),
              _versionSpec,
            ],
            run: _insertPicture),

        _edit(
            'doc.insert_caption',
            woTrMark('Caption'),
            'Gives a picture or table a numbered caption ("Figure 1: text"), in the style Caption, and puts the numbers of '
                'the others right. Never type the number of a caption yourself. The caption is a paragraph of its own; that of a floating picture is in '
                'a text box below it, which does not move with the picture. Returns the paragraph of the caption',
            const <WoParamSpec>[
              WoParamSpec('paragraph', WoParamType.string, description: 'Id of the paragraph with the picture, or of one in the table'),
              WoParamSpec('offset', WoParamType.integer, required: false, minimum: 0, description: 'Where the picture is in it; the first one if left out'),
              WoParamSpec('label', WoParamType.string, required: false, description: 'In the language of the document; every label is counted for itself. Figure or Table if left out'),
              WoParamSpec('text', WoParamType.string, required: false, description: 'Without label, number and colon'),
              WoParamSpec('above', WoParamType.boolean, required: false, description: 'Above it (true) or below; if left out above a table and below everything else'),
            ],
            _insertCaption),

        // ---- Notes, comments, tables ----
        _edit(
            'doc.insert_note',
            woTrMark('Footnote'),
            'Inserts a footnote or endnote. Returns the paragraph of its text',
            const <WoParamSpec>[
              _paragraphSpec,
              WoParamSpec('offset', WoParamType.integer, required: false, minimum: 0, description: 'Where the reference goes; the end of the paragraph if left out'),
              WoParamSpec('kind', WoParamType.string, required: false, values: <String>['footnote', 'endnote'], description: 'footnote if left out'),
              WoParamSpec('text', WoParamType.string),
            ], (WoParamReader p) {
          final WoTextPoint at = _point(p);
          final WoNoteKind kind = p.optionalString('kind') == 'endnote' ? WoNoteKind.endnote : WoNoteKind.footnote;
          final WoChange change = history.apply(WoInsertNote(at.paragraph, at.offset, kind, text: p.string('text')));
          return <String, Object?>{'note': _id(change.caret.paragraph)};
        }),
        _edit(
            'doc.add_comment',
            woTrMark('Comment'),
            'Adds a comment on text of the body. Returns its id',
            const <WoParamSpec>[_paragraphSpec, _startSpec, _endParagraphSpec, _endSpec, WoParamSpec('text', WoParamType.string), _authorSpec],
            (WoParamReader p) {
          final (WoTextPoint start, WoTextPoint end) = _range(p);
          return _newComment(() => history.apply(WoAddComment(start, end, _commentText(p), author: _author(p), date: DateTime.now())));
        }),
        _edit('doc.answer_comment', woTrMark('Answer'), 'Answers a comment. Returns the id of the answer',
            const <WoParamSpec>[_commentSpec, WoParamSpec('text', WoParamType.string), _authorSpec], (WoParamReader p) {
          final String id = _comment(p);
          return _newComment(() => history.apply(WoReplyToComment(id, _commentText(p), author: _author(p), date: DateTime.now())));
        }),
        _edit(
            'doc.resolve_comment',
            woTrMark('Resolve'),
            'Marks a comment as resolved, or opens it again',
            const <WoParamSpec>[
              _commentSpec,
              WoParamSpec('resolved', WoParamType.boolean, required: false, description: 'true if left out'),
            ], (WoParamReader p) {
          history.apply(WoResolveComment(_comment(p), resolved: p.optionalBoolean('resolved') ?? true));
          return const <String, Object?>{};
        }),
        _edit('doc.delete_comment', woTrMark('Delete comment'), 'Deletes a comment with its answers, or an answer',
            const <WoParamSpec>[_commentSpec], (WoParamReader p) {
          history.apply(WoDeleteComment(_comment(p)));
          return const <String, Object?>{};
        }),
        _edit(
            'doc.insert_table',
            woTrMark('Table'),
            'Inserts a table after a paragraph. Returns the ids of the paragraphs in its cells, row by '
                'row, and of the paragraph behind it',
            const <WoParamSpec>[
              WoParamSpec('after', WoParamType.string, description: 'Id of the paragraph before the table'),
              WoParamSpec('cells', WoParamType.rows, description: 'The text of the cells: a list of rows, all with the same number of cells'),
              WoParamSpec('headerRow', WoParamType.boolean, required: false, description: 'The first row is bold and repeated on every page'),
            ],
            _insertTable),
        _edit(
            'doc.edit_table',
            woTrMark('Table'),
            'Changes the rows, columns and cells of a table around a cell, or the block between two cells',
            <WoParamSpec>[
              const WoParamSpec('paragraph', WoParamType.string, description: 'Id of a paragraph in the (first) cell, from doc.tables'),
              const WoParamSpec('endParagraph', WoParamType.string, required: false, description: 'Id of a paragraph in the last cell'),
              WoParamSpec('action', WoParamType.string, values: <String>[for (final WoTableAction a in WoTableAction.values) a.name]),
            ], (WoParamReader p) {
          final (WoTextPoint start, WoTextPoint end) = _wholeParagraphs(p);
          return _placeJson(history.apply(WoEditTable(start, end, WoTableAction.values.byName(p.string('action')))).caret);
        }),
      ];

  // ---- Text ----

  // Inserts [text] at [at], a new paragraph for every line feed; returns the
  // place behind it.
  WoTextPoint _insert(WoTextPoint at, String text) {
    final List<String> lines = _lines(text);
    WoTextPoint point = at;
    for (int i = 0; i < lines.length; i++) {
      if (i > 0) point = history.apply(WoSplitParagraph(point.paragraph, point.offset)).caret;
      if (lines[i].isNotEmpty) point = history.apply(WoInsertText(point.paragraph, point.offset, lines[i])).caret;
    }
    return point;
  }

  List<String> _lines(String text) => text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');

  Map<String, Object?> _insertParagraphs(WoParamReader p) {
    final String? after = p.optionalString('after');
    final String? before = p.optionalString('before');
    if ((after == null) == (before == null)) {
      throw const WoCommandException('doc.insert_paragraphs: give either "after" or "before"');
    }
    final List<String> lines = _lines(p.string('text'));
    String? style = p.optionalString('style');
    final List<String> ids = <String>[];

    // the paragraph the first line goes into, empty
    WoParagraph paragraph;
    Map<String, Object?> moved = const <String, Object?>{};
    final WoParagraph anchor = _find((after ?? before)!);
    final WoParagraph? previous = after != null ? anchor : anchor.previous;
    if (previous != null) {
      style ??= document.formats.nextParagraphStyleName(previous);
      paragraph = history.apply(WoSplitParagraph(previous, previous.text.length)).caret.paragraph;
    } else {
      // Nothing before it: the text moves into a new paragraph, which gets a
      // new id.
      final WoChange split = history.apply(WoSplitParagraph(anchor, 0));
      paragraph = split.paragraphs.first;
      moved = <String, Object?>{
        'moved': <String, Object?>{'from': _id(split.paragraphs.first), 'to': _id(split.paragraphs.last)},
      };
    }
    if (style != null) {
      final WoTextPoint at = (paragraph: paragraph, offset: 0);
      paragraph = history.apply(WoSetParagraphStyle(at, at, style)).paragraphs.single;
    }
    for (int i = 0; i < lines.length; i++) {
      if (i > 0) paragraph = history.apply(WoSplitParagraph(paragraph, paragraph.text.length)).caret.paragraph;
      if (lines[i].isNotEmpty) paragraph = history.apply(WoInsertText(paragraph, 0, lines[i])).caret.paragraph;
      ids.add(_id(paragraph));
    }
    return <String, Object?>{'paragraphs': ids, ...moved};
  }

  WoPictureHost? get _pictures => switch (host) {
        final WoPictureHost pictures => pictures,
        _ => null,
      };

  Future<Map<String, Object?>> _insertPicture(WoParamReader p) async {
    final String? into = p.optionalString('paragraph');
    final String? after = p.optionalString('after');
    if ((into == null) == (after == null)) {
      throw const WoCommandException('doc.insert_picture: give either "paragraph" or "after"');
    }
    if (after != null && p.optionalInteger('offset') != null) {
      throw const WoCommandException('doc.insert_picture: "offset" belongs to "paragraph", not to "after"');
    }
    final List<String> sources = <String>[
      for (final String name in const <String>['svg', 'imageWindow', 'path', 'data'])
        if (p.json[name] != null) name,
    ];
    if (sources.length != 1 || _pictures == null && sources.single != 'data') {
      throw WoCommandException(_pictures == null
          ? 'doc.insert_picture: "data" is missing'
          : 'doc.insert_picture: give one of "svg", "imageWindow", "path" and "data"');
    }
    final Uint8List bytes = switch (sources.single) {
      // (its declaration may name another encoding)
      'svg' => utf8.encode(p.string('svg').replaceFirst(RegExp(r'^\s*<\?xml[^>]*\?>'), '').trim()),
      'imageWindow' => _pictures!.pictureOfWindow(p.integer('imageWindow')),
      'path' => await _pictures!.readPictureFile(p),
      _ => woDecodeBase64(p, 'data'),
    };
    final WoImageData? image = _pictures == null ? WoImageData.read(bytes) : await _pictures!.decodePicture(bytes);
    if (image == null) {
      throw WoCommandException(
          sources.single == 'svg'
              ? 'doc.insert_picture: this SVG cannot be drawn: it must be well-formed XML and have a viewBox, or width and height'
              : 'doc.insert_picture: this is no PNG, JPEG, GIF or BMP image${_pictures == null ? '' : ' and no SVG drawing'}',
          WoCommandError.failed);
    }
    int? length(String name) {
      final double? points = p.optionalNumber(name);
      return points == null ? null : _twips(points);
    }

    final Uint8List? svg = image.svg;
    final bool isShownAsImage = svg != null && WoSvgImage.read(svg)?.isPortable != true;
    final WoFragment picture = WoFragment.picture(image,
        description: p.optionalString('description'), width: length('width'), height: length('height'));
    // (the document may have changed while the file was read)
    return _change(woTrMark('Picture'), p, () {
      final WoTextPoint at = after == null ? _point(p) : (paragraph: _newParagraph(_find(after)), offset: 0);
      final WoParagraph paragraph =
          history.apply(WoInsertFragment(at.paragraph, at.offset, picture)).caret.paragraph;
      final WoObject? object = document.objectAt(paragraph, at.offset);
      return <String, Object?>{
        ..._placeJson((paragraph: paragraph, offset: at.offset)),
        if (object?.width case final int width) 'width': _points(width),
        if (object?.height case final int height) 'height': _points(height),
        if (isShownAsImage)
          'note': 'The drawing uses text, filters, masks, patterns, markers or style rules that are not drawn alike '
              'everywhere: WxOffice shows an image made of it',
      };
    });
  }

  Map<String, Object?> _insertCaption(WoParamReader p) {
    final WoParagraph paragraph = _find(p.string('paragraph'));
    final int? wanted = p.optionalInteger('offset');
    final int first = paragraph.text.indexOf(woObjectCharacter);
    final WoTextPoint at =
        (paragraph: paragraph, offset: _offset(paragraph, 'offset', wanted, first < 0 ? paragraph.text.length : first));
    final bool isObject = document.objectAt(paragraph, at.offset) != null;
    final bool isTable = !isObject && document.cellOf(paragraph) != null;
    if (!isObject && (wanted != null || !isTable)) {
      throw const WoCommandException('doc.insert_caption: there is no picture and no table', WoCommandError.notFound);
    }
    final WoTextPoint end = history.insertCaption(at,
        label: p.optionalString('label') ?? (isTable ? 'Table' : 'Figure'),
        text: p.optionalString('text') ?? '',
        above: p.optionalBoolean('above'));
    return <String, Object?>{'caption': _id(end.paragraph), 'text': end.paragraph.text};
  }

  // A new empty paragraph after [previous], with the style that follows its
  // style.
  WoParagraph _newParagraph(WoParagraph previous) {
    final String? style = document.formats.nextParagraphStyleName(previous);
    final WoTextPoint at = (
      paragraph: history.apply(WoSplitParagraph(previous, previous.text.length)).caret.paragraph,
      offset: 0,
    );
    return style == null ? at.paragraph : history.apply(WoSetParagraphStyle(at, at, style)).paragraphs.single;
  }

  Map<String, Object?> _replaceText(WoParamReader p) {
    final (WoTextPoint start, WoTextPoint end) = _range(p);
    final String text = p.string('text');
    if (start == end) return <String, Object?>{'end': _placeJson(_insert(start, text))};
    if (text.isEmpty) return <String, Object?>{'end': _placeJson(history.apply(WoDeleteText(start, end)).caret)};
    // behind the first character, whose formatting it gets
    final int first = String.fromCharCode(start.paragraph.text.substring(start.offset).runes.first).length;
    final String startId = _id(start.paragraph);
    WoTextPoint point = _insert((paragraph: start.paragraph, offset: start.offset + first), text);
    final int rest = end.offset - start.offset - first;
    if (rest > 0) {
      point = history.apply(WoDeleteText(point, (paragraph: point.paragraph, offset: point.offset + rest))).caret;
    }
    final WoParagraph begin = _id(point.paragraph) == startId ? point.paragraph : _find(startId);
    final WoTextPoint deleted = history
        .apply(WoDeleteText((paragraph: begin, offset: start.offset), (paragraph: begin, offset: start.offset + first)))
        .caret;
    if (begin == point.paragraph) point = (paragraph: deleted.paragraph, offset: point.offset - first);
    return <String, Object?>{'end': _placeJson(point)};
  }

  Map<String, Object?> _replaceAll(WoParamReader p) {
    final String text = p.string('text');
    if (text.isEmpty) throw const WoCommandException('doc.replace_all: the text is empty');
    final WoSearch search = WoSearch(text,
        matchCase: p.optionalBoolean('matchCase') ?? false, wholeWords: p.optionalBoolean('wholeWords') ?? false);
    final List<WoTextMatch> found = document.find(search, paragraphs: document.withTextBoxes(document.paragraphs));
    final String replacement = p.string('replacement');
    WoParagraph? before;
    WoParagraph? now;
    for (final WoTextMatch m in found.reversed) {
      // (the paragraph is a new one after every replacement)
      final WoParagraph paragraph = m.paragraph == before ? now! : m.paragraph;
      before = m.paragraph;
      now = history.replaceMatch(search, (paragraph: paragraph, start: m.start, end: m.end), replacement).paragraph;
    }
    return <String, Object?>{'count': found.length};
  }

  // ---- Formatting ----

  Map<String, Object?> _changed(WoChange change) => <String, Object?>{
        'paragraphs': <String>[for (final WoParagraph q in change.paragraphs) _id(q)],
      };

  String? _colour(WoParamReader p, String name, String none) {
    final String? value = p.optionalString(name)?.trim();
    if (value == null || value == none) return value;
    final Match? m = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(value);
    if (m == null) throw WoCommandException('${p.commandId}: "$name" must be #RRGGBB or $none');
    return m.group(1)!.toUpperCase();
  }

  Map<String, Object?> _formatText(WoParamReader p) {
    final (WoTextPoint start, WoTextPoint end) = _range(p);
    final double? size = p.optionalNumber('size');
    final WoCharacterFormat format = WoCharacterFormat(
        bold: p.optionalBoolean('bold'),
        italic: p.optionalBoolean('italic'),
        strike: p.optionalBoolean('strike'),
        underline: p.optionalString('underline'),
        verticalAlign: p.optionalString('verticalAlign'),
        font: p.optionalString('font'),
        fontSize: size == null ? null : (size * 2).round(),
        color: _colour(p, 'color', 'auto'),
        highlight: p.optionalString('highlight'));
    if (format.isEmpty) throw const WoCommandException('doc.format_text: no formatting is given');
    return _changed(history.apply(WoFormatText(start, end, format)));
  }

  Map<String, Object?> _formatParagraphs(WoParamReader p) {
    final (WoTextPoint start, WoTextPoint end) = _wholeParagraphs(p);
    int? length(String name) {
      final double? points = p.optionalNumber(name);
      return points == null ? null : _twips(points);
    }

    final String? alignment = p.optionalString('alignment');
    final double? lines = p.optionalNumber('lineSpacing');
    final WoParagraphSettings settings = WoParagraphSettings(
        alignment: alignment == 'justify' ? 'both' : alignment,
        indentLeft: length('indentLeft'),
        indentRight: length('indentRight'),
        indentFirstLine: length('indentFirstLine'),
        spaceBefore: length('spaceBefore'),
        spaceAfter: length('spaceAfter'),
        lineSpacing: lines == null ? null : (lines * 240).round(),
        lineRule: lines == null ? null : 'auto',
        shading: _colour(p, 'shading', 'none'),
        keepWithNext: p.optionalBoolean('keepWithNext'),
        keepLines: p.optionalBoolean('keepLines'),
        pageBreakBefore: p.optionalBoolean('pageBreakBefore'),
        widowControl: p.optionalBoolean('widowControl'));
    if (settings.isEmpty) throw const WoCommandException('doc.format_paragraphs: no formatting is given');
    return _changed(history.apply(WoFormatParagraphs(start, end, settings)));
  }

  Map<String, Object?> _setList(WoParamReader p) {
    final (WoTextPoint start, WoTextPoint end) = _wholeParagraphs(p);
    final WoListKind? kind = switch (p.string('kind')) {
      'bullet' => WoListKind.bullet,
      'number' => WoListKind.number,
      _ => null,
    };
    final int? level = p.optionalInteger('level');
    final WoChange change = history.apply(WoSetList(start, end, kind));
    if (kind == null || level == null) return _changed(change);
    final List<String> ids = <String>[];
    for (final WoParagraph q in change.paragraphs) {
      final int steps = level - 1 - (document.formats.listOf(q)?.level ?? 0);
      final WoTextPoint at = (paragraph: q, offset: 0);
      if (steps != 0) history.apply(WoFormatParagraphs(at, at, WoParagraphSettings(indentSteps: steps)));
      ids.add(_id(q));
    }
    return <String, Object?>{'paragraphs': ids};
  }

  Map<String, Object?> _setLink(WoParamReader p) {
    final (WoTextPoint start, WoTextPoint end) = _range(p);
    final String? url = p.optionalString('url');
    if (url != null && !woIsSafeUrl(url)) {
      throw WoCommandException('doc.set_link: "$url" is no https, http, mailto, tel or ftp address');
    }
    final String? heading = p.optionalString('heading');
    return _placeJson(history
        .apply(WoSetLink(start.paragraph, start.offset, end.offset,
            url: url, heading: heading == null ? null : _find(heading), text: p.optionalString('text')))
        .caret);
  }

  // ---- Comments and tables ----

  String _comment(WoParamReader p) {
    final String id = p.string('comment');
    if (document.commentThread(id) == null) {
      throw WoCommandException('there is no comment "$id"', WoCommandError.notFound);
    }
    return id;
  }

  String _commentText(WoParamReader p) {
    final String text = _lines(p.string('text')).join('\n');
    if (text.trim().isEmpty) throw WoCommandException('${p.commandId}: the text is empty');
    return text;
  }

  WoCommentAuthor _author(WoParamReader p) {
    final String name = p.optionalString('author')?.trim() ?? '';
    if (name.isEmpty) return host.author;
    return (
      name: name,
      initials: <String>[
        for (final String word in name.split(RegExp(r'\s+'))) String.fromCharCode(word.runes.first).toUpperCase(),
      ].join(),
    );
  }

  Set<String> get _commentIds => <String>{
        for (final WoCommentThread t in document.commentThreads) ...<String>[t.comment.id, for (final WoComment r in t.replies) r.id],
      };

  Map<String, Object?> _newComment(void Function() add) {
    final Set<String> before = _commentIds;
    add();
    return <String, Object?>{'comment': _commentIds.difference(before).first};
  }

  // The paragraph behind a new table, whose last one is [last]. The empty one
  // made with the table goes if there is text behind it; if it stays, it is no
  // item of the list that the table was inserted after, and gets [style].
  WoParagraph? _behindTable(WoParagraph last, {String? style}) {
    WoParagraph? at(WoParagraph p) {
      final Iterable<WoParagraph> behind = document.paragraphs.skipWhile((WoParagraph q) => q != p).skip(1);
      return behind.isEmpty ? null : behind.first;
    }

    final WoParagraph? empty = at(last);
    if (empty == null || empty.text.isNotEmpty) return empty;
    if (at(empty)?.previous == empty) {
      try {
        history.apply(WoDeleteParagraphs(empty, empty));
        return at(last);
      } on WoDocxException {
        // (it ends a section)
      }
    }
    WoTextPoint point = (paragraph: empty, offset: 0);
    if (document.formats.listOf(empty) != null) point = history.apply(WoSetList(point, point, null)).caret;
    if (style != null) point = history.apply(WoSetParagraphStyle(point, point, style)).caret;
    return point.paragraph;
  }

  Map<String, Object?> _insertTable(WoParamReader p) {
    final List<List<String>> cells = p.optionalRows('cells')!;
    if (cells.isEmpty || cells.first.isEmpty || cells.any((List<String> r) => r.length != cells.first.length)) {
      throw const WoCommandException('doc.insert_table: "cells" needs rows, all with the same number of cells');
    }
    final WoParagraph after = _find(p.string('after'));
    final WoTextPoint first = history
        .apply(WoInsertTable(after, after.text.length, rows: cells.length, columns: cells.first.length))
        .caret;
    final bool header = p.optionalBoolean('headerRow') ?? false;
    if (header) history.apply(WoFormatTable(first, headerRows: 1));
    // (that made new cells; from now on only their paragraphs change)
    final WoTable table = document.cellRange(_find(_id(first.paragraph)))!.table;
    final List<List<String>> ids = <List<String>>[];
    final List<WoTableRow> rows = table.rows;
    for (int r = 0; r < rows.length; r++) {
      final List<WoTableCell> row = rows[r].cells;
      for (int c = 0; c < row.length; c++) {
        if (cells[r][c].isEmpty) continue;
        final WoTextPoint end = _insert((paragraph: row[c].paragraphs.first, offset: 0), cells[r][c]);
        if (header && r == 0) {
          history.apply(WoFormatText(
              (paragraph: row[c].paragraphs.first, offset: 0), end, const WoCharacterFormat(bold: true)));
        }
      }
      ids.add(<String>[for (final WoTableCell cell in row) _id(cell.paragraphs.first)]);
    }
    final WoParagraph? next = _behindTable(rows.last.cells.last.paragraphs.last, style: document.formats.nextParagraphStyleName(_find(p.string('after'))));
    return <String, Object?>{'cells': ids, 'next': ?(next == null ? null : _id(next))};
  }
}
