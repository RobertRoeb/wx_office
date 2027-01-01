// Headers and footers of the pages.

part of 'page_layout.dart';

// A header or footer part, or the text in a shape: its paragraphs and tables,
// and the names of the page number fields in it (none without [withFields]:
// they then show their last result).
class _StoryPart {
  _StoryPart(WoBlockContainer story, {bool withFields = true})
      : blocks = _flatBlocks(story.blocks),
        fields = <String>{
          if (withFields)
            for (final WoParagraph p in story.paragraphs) ..._pageFieldsOf(p),
        };

  final List<WoBlock> blocks;
  final Set<String> fields;

  // Whether there are floating objects in it.
  late final bool hasFloats = blocks.whereType<WoParagraph>().any((WoParagraph p) =>
      p.text.contains(woObjectCharacter) &&
      p.runs.any((WoRun r) => r.objects.any((WoObject o) => o.isFloating)));

  // Whether it shows numbers only known when all pages are laid out.
  bool get needsCounts => fields.contains('NUMPAGES') || fields.contains('SECTIONPAGES');

  // [numbers] with only the values the part shows, so that pages where they
  // are equal can share its layout.
  WoPageNumbers reduce(WoPageNumbers numbers) => (
        page: fields.contains('PAGE') ? numbers.page : 0,
        format: fields.contains('PAGE') ? numbers.format : null,
        pages: fields.contains('NUMPAGES') ? numbers.pages : 0,
        sectionPages: fields.contains('SECTIONPAGES') ? numbers.sectionPages : 0,
        section: fields.contains('SECTION') ? numbers.section : 0,
      );
}

// What the layout of a header or footer depends on.
typedef _StoryKey = ({String part, bool footer, int left, int width, int distance, int pageHeight, WoPageNumbers numbers, _PageBox? page});

// The layout of a paragraph with page number fields.
typedef _FieldKey = (WoParagraph paragraph, int width, WoPageNumbers numbers);

// A section as far as headers and footers need it: its parts by type (also
// those of the sections before) and its first and last page (indexes).
class _SectionPages {
  _SectionPages(this.properties, this.number, this.headers, this.footers, this.first) : last = first;

  final WoSectionProperties properties;
  final int number;
  final Map<String, String> headers;
  final Map<String, String> footers;
  int first;
  int last;
}

class _HeaderFooterLayouter {
  _HeaderFooterLayouter(this.document, this._plainLayoutOf, this._reuse, this.expectedPages, {required this.showRevisions});

  final WoDocument document;

  final bool showRevisions;

  // The layout of a paragraph without page number fields.
  final WoParagraphLayout Function(WoParagraph, int, {bool inTable}) _plainLayoutOf;

  // The layouts of the paragraphs with page number fields, and those of the
  // job before.
  final Map<_FieldKey, WoParagraphLayout> fieldLayouts = <_FieldKey, WoParagraphLayout>{};
  final Map<_FieldKey, WoParagraphLayout>? _reuse;

  // The number of pages to show until it is known.
  final int expectedPages;

  final Map<String, _StoryPart?> _parts = <String, _StoryPart?>{};
  final Map<_StoryKey, WoPlacedContent> _placed = <_StoryKey, WoPlacedContent>{};
  final List<_SectionPages> sections = <_SectionPages>[];

  _StoryPart? _part(String? name) {
    if (name == null) return null;
    return _parts.putIfAbsent(name, () {
      final WoHeaderFooter? story = document.headerFooter(name);
      return story == null ? null : _StoryPart(story);
    });
  }

  // Starts a section on the page with the index [page].
  void startSection(WoSectionProperties properties, int page) {
    final _SectionPages? before = sections.lastOrNull;
    sections.add(_SectionPages(
      properties,
      sections.length + 1,
      <String, String>{...?before?.headers, ...properties.headerParts},
      <String, String>{...?before?.footers, ...properties.footerParts},
      page,
    ));
  }

  // Gives [page] its header and footer. With [counts] the number of pages
  // is known; then only headers and footers that show it are made again.
  void apply(WoPage page, {int? pageCount}) {
    final _SectionPages section = sections[page.sectionNumber - 1];
    final String type = section.properties.titlePage && page.number - 1 == section.first
        ? 'first'
        : document.formats.evenAndOddHeaders && page.pageNumber.isEven
            ? 'even'
            : 'default';
    page._headerType = type;
    final WoPageNumbers numbers = (
      page: page.pageNumber,
      format: section.properties.pageNumberFormat,
      pages: pageCount ?? max(expectedPages, page.number),
      sectionPages: section.last - section.first + 1,
      section: section.number,
    );
    final _StoryPart? header = _part(section.headers[type]);
    final _StoryPart? footer = _part(section.footers[type]);
    if (pageCount != null && !(header?.needsCounts ?? false) && !(footer?.needsCounts ?? false)) return;
    page._header = header == null ? null : _place(section.headers[type]!, header, page, numbers, footer: false);
    page._footer = footer == null ? null : _place(section.footers[type]!, footer, page, numbers, footer: true);
    if (pageCount == null) page._fitMargins();
    // If they need more than four fifths of the page together, Word shows
    // two fifths of each.
    if ((page._header?._height ?? 0) + (page._footer?._height ?? 0) > page.height * 4 ~/ 5) {
      final WoSectionProperties s = page.section;
      page._header = page._header?._limited(page.height * 2 ~/ 5, s.headerDistance ?? _defaultDistance);
      page._footer = page._footer?._limited(
          page.height * 2 ~/ 5, page.height - (s.footerDistance ?? _defaultDistance), atBottom: true);
      // where that leaves no space for the text, Word puts it below the
      // page; here it gets the space that is seen to be free
      if (pageCount == null && page.marginTop + page.marginBottom >= page.height) page._fitMargins();
    }
  }

  WoPlacedContent _place(String name, _StoryPart part, WoPage page, WoPageNumbers numbers, {required bool footer}) {
    final WoSectionProperties s = page.section;
    final int left = page.marginLeft;
    final int width = page.width - left - page.marginRight;
    final _StoryKey key = (
      part: name,
      footer: footer,
      left: left,
      width: width,
      distance: (footer ? s.footerDistance : s.headerDistance) ?? _defaultDistance,
      pageHeight: page.height,
      numbers: part.reduce(numbers),
      page: !part.hasFloats
          ? null
          : (
              width: page.width,
              height: page.height,
              left: left,
              right: left + width,
              top: (s.marginTop ?? _defaultMargin).abs(),
              bottom: page.height - (s.marginBottom ?? _defaultMargin).abs(),
              isOdd: page.pageNumber.isOdd,
            ),
    );
    return _placed[key] ??= _layout(part, key);
  }

  WoPlacedContent _layout(_StoryPart part, _StoryKey key) {
    if (!key.footer) return _layoutAt(part, key, key.distance);
    // where it begins depends on its height, and that on the floating
    // objects, whose places may be those on the page
    int top = key.pageHeight - key.distance;
    WoPlacedContent result = _layoutAt(part, key, top);
    for (int i = 0; i < 4 && key.pageHeight - key.distance - result._height != top; i++) {
      top = key.pageHeight - key.distance - result._height;
      if (key.page == null) return result._moved(top - key.pageHeight + key.distance);
      result = _layoutAt(part, key, top);
    }
    return result;
  }

  // The header or footer with its top at [top].
  WoPlacedContent _layoutAt(_StoryPart part, _StoryKey key, int top) {
    WoParagraphLayout layoutOf(WoParagraph paragraph, int width,
        {bool inTable = false, List<WoObstacle> obstacles = const <WoObstacle>[], int space = 0}) {
      if (obstacles.isNotEmpty) {
        return woLayoutDocumentParagraph(document, paragraph, width,
            pageNumbers: part.fields.isNotEmpty && _pageFieldsOf(paragraph).isNotEmpty ? key.numbers : null,
            previous: _neighbours[paragraph]?.previous, next: _neighbours[paragraph]?.next,
            showRevisions: showRevisions, obstacles: obstacles, space: space);
      }
      if (part.fields.isEmpty || _pageFieldsOf(paragraph).isEmpty) {
        return _plainLayoutOf(paragraph, width, inTable: inTable);
      }
      final _FieldKey field = (paragraph, width, key.numbers);
      final WoParagraph? previous = _neighbours[paragraph]?.previous;
      final WoParagraph? next = _neighbours[paragraph]?.next;
      final WoParagraphLayout? old = _reuse?[field];
      return fieldLayouts[field] ??= old != null &&
              old.contentVersion == paragraph.contentVersion &&
              old.frame == WoParagraphFrame.of(document, paragraph, old.format, width, previous: previous, next: next)
          ? old
          : woLayoutDocumentParagraph(document, paragraph, width,
              inTable: inTable, pageNumbers: key.numbers, previous: previous, next: next, showRevisions: showRevisions);
    }

    final _TableLayouter tables = _TableLayouter(
        document, (WoParagraph paragraph, int width) => layoutOf(paragraph, width, inTable: true));
    final WoPlacedContent content = WoPlacedContent._();
    int y = 0;
    WoParagraphFormat? previous;
    for (final WoBlock block in part.blocks) {
      if (block is WoTable) {
        y += previous?.spaceAfter ?? 0;
        previous = null;
        final _Table table = tables.measure(block, key.width);
        if (table.rows.isEmpty) continue;
        const int unlimited = 1000000000;
        final _Part whole = tables.cut(table, _TableAt.start, unlimited,
            fresh: true, header: false, following: 0, pageHeight: unlimited).part;
        content._addPart(whole, key.left + table.left, top + y);
        y += whole.height;
      } else if (block is WoParagraph) {
        WoParagraphLayout layout = layoutOf(block, key.width);
        final ({int after, int before}) space = _spaceBetween(previous, layout.format);
        y += max(space.after, space.before);
        final _PageBox? page = key.page;
        final _Column column = (x: key.left, width: key.width);
        final Map<int, WoPlacedFloat> floats = <int, WoPlacedFloat>{};
        if (page != null) {
          final int own = max(space.after, space.before) - space.after;
          final WoParagraphLayout plain = layout;
          final List<_Obstacle> all = <_Obstacle>[for (final WoPlacedFloat f in content.floats) ?f._obstacle];
          void goAround() {
            final List<WoObstacle> around = _obstaclesAt(all, key.left, top + y, space: own);
            if (around.isNotEmpty) layout = layoutOf(block, key.width, obstacles: around, space: own);
          }

          goAround();
          for (final WoLayoutBox box in plain.floating) {
            final ({int character, int lineBottom, int lineTop, int top})? line = _lineOf(layout, box, top + y, space: own);
            if (line == null) continue;
            final WoPlacedFloat float = _placeFloat(block, box, page, column,
                top: line.top, lineTop: line.lineTop, character: key.left + line.character,
                // (measured: only before Word 2013)
                keep: document.formats.compatibilityMode >= 15 ? _Keep.free : _Keep.onPage);
            floats[box.start] = float;
            final _Obstacle? obstacle = float._obstacle;
            if (obstacle == null) continue;
            all.add(obstacle);
            goAround();
          }
        }
        for (final WoLayoutLine line in layout.lines) {
          y += line.skip;
          final WoPlacedLine placed = WoPlacedLine._(block, layout, line, key.left, top + y);
          content.lines.add(placed);
          for (final WoLayoutBox box in page == null ? const <WoLayoutBox>[] : line.boxes) {
            if (box.isDeleted || !(box.object?.isFloating ?? false)) continue;
            final WoPlacedFloat? float = floats[box.start];
            if (float != null) content.floats.add(float._withBox(box));
          }
          y += line.height;
        }
        previous = layout.format;
      }
    }
    y += previous?.spaceAfter ?? 0;
    return content
      .._height = y
      .._part = key.part;
  }
}

// The distance of headers and footers from the edge if not given.
const int _defaultDistance = 720;

// Space between the paragraph [previous] and one with [format], of which
// the larger counts.
({int after, int before}) _spaceBetween(WoParagraphFormat? previous, WoParagraphFormat format) {
  final bool sameStyle = previous != null && previous.styleId == format.styleId;
  final int after = previous == null || (previous.contextualSpacing && sameStyle) ? 0 : previous.spaceAfter;
  final int before = format.contextualSpacing && sameStyle ? 0 : format.spaceBefore;
  return (after: after, before: before);
}
