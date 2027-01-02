// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The commands for headers and footers, between the document view and the
// model: which one a page shows, creating it, its options and page numbers.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

/// A header or footer of a page: the section of the page (an index into
/// `WoDocument.sections`) and which one of it (see `WoPage.headerType`).
/// The section need not have one of its own, nor show one.
typedef WoHeaderPlace = ({int section, String type, bool footer});

/// The header (or [footer]) of the page with the index [page], as it is, or
/// as it will be with other settings for the first page of the section
/// ([titlePage]) and for even pages ([evenPages]).
WoHeaderPlace woHeaderPlaceOf(WoDocument document, List<WoPage> pages, int page,
    {required bool footer, bool? titlePage, bool? evenPages}) {
  final WoPage at = pages[page];
  final int section = at.sectionNumber - 1;
  final bool first = page == 0 || pages[page - 1].sectionNumber != at.sectionNumber;
  final String type = first && (titlePage ?? at.section.titlePage)
      ? 'first'
      : at.pageNumber.isEven && (evenPages ?? document.formats.evenAndOddHeaders)
          ? 'even'
          : 'default';
  return (section: section, type: type, footer: footer);
}

/// The part with the header or footer shown at [place]: that of the section
/// or of one before; null if there is none.
String? woHeaderPartOf(WoDocument document, WoHeaderPlace place) => _partOf(document, place, place.section);

String? _partOf(WoDocument document, WoHeaderPlace place, int section) {
  final List<WoSection> sections = document.sections;
  for (int i = section; i >= 0; i--) {
    final WoSectionProperties p = sections[i].properties;
    final String? part = (place.footer ? p.footerParts : p.headerParts)[place.type];
    if (part != null) return document.headerFooter(part) == null ? null : part;
  }
  return null;
}

/// Whether the section of [place] shows the header or footer of the section
/// before ("Link to Previous" in Word); false in the first section.
bool woIsLinkedToPrevious(WoDocument document, WoHeaderPlace place) {
  final WoSectionProperties p = document.sections[place.section].properties;
  return place.section > 0 && (place.footer ? p.footerParts : p.headerParts)[place.type] == null;
}

WoTextPoint _startOf(WoDocument document, String part) =>
    (paragraph: document.headerFooter(part)!.paragraphs.first, offset: 0);

WoTextSelection _at(WoTextPoint point) => (anchor: point, caret: point);

// The part at [place], created if there is none: in the first section, so
// that the sections before show it too, as in Word.
String _ensure(WoHistory history, WoHeaderPlace place, WoTextPoint caret) {
  final WoDocument document = history.document;
  final String? part = woHeaderPartOf(document, place);
  if (part != null) return part;
  final WoChange change =
      history.apply(WoInsertHeaderFooter(0, type: place.type, footer: place.footer, caret: caret));
  return document.partOf(change.caret.paragraph);
}

/// Edit header, Edit footer: returns the start of the header or footer at
/// [place], which is created (empty) if there is none; [caret] is where the
/// caret is.
WoTextSelection woEditHeaderFooter(WoHistory history, WoHeaderPlace place, WoTextPoint caret) {
  final String? part = woHeaderPartOf(history.document, place);
  if (part != null) return _at(_startOf(history.document, part));
  final String created = history.transact(place.footer ? woTrMark('Footer') : woTrMark('Header'),
      () => _ensure(history, place, caret),
      selection: _at(caret));
  return _at(_startOf(history.document, created));
}

/// Remove header, Remove footer: empties the one shown at [place]. Returns
/// the selection after it: where it was, or the empty header if the caret was
/// in it; null if there is none.
WoTextSelection? woRemoveHeaderFooter(WoHistory history, WoHeaderPlace place, WoTextSelection selection) {
  final String? part = woHeaderPartOf(history.document, place);
  if (part == null) return null;
  final WoChange change = history.transact(
      place.footer ? woTrMark('Remove footer') : woTrMark('Remove header'),
      () => history.apply(WoClearHeaderFooter(part, caret: selection.caret)),
      selection: selection);
  return change.caret == selection.caret ? selection : _at(change.caret);
}

/// Page number: puts the number of the page into the header or footer at
/// [place], [alignment] `left`, `center` or `right`, in a paragraph of its
/// own at the start; one that is there already is aligned anew. Returns the
/// place behind the number.
WoTextSelection woInsertPageNumber(WoHistory history, WoHeaderPlace place, String alignment, WoTextSelection selection) {
  final WoDocument document = history.document;
  final WoTextPoint after = history.transact(woTrMark('Page number'), () {
    final String part = _ensure(history, place, selection.caret);
    // (Word puts page numbers into content controls)
    WoParagraph first() {
      final WoHeaderFooter story = document.headerFooter(part)!;
      return story.blocks.whereType<WoParagraph>().firstOrNull ?? story.paragraphs.first;
    }

    bool isNumber(WoParagraph p) {
      final List<WoField> fields = p.fields;
      return fields.length == 1 && fields.single.name == 'PAGE' && p.text.length == fields.single.end - fields.single.begin;
    }

    WoParagraph? paragraph = document.headerFooter(part)!.paragraphs.where(isNumber).firstOrNull;
    if (paragraph == null) {
      paragraph = first();
      if (paragraph.text.isNotEmpty) {
        history.apply(WoSplitParagraph(paragraph, 0));
        paragraph = first();
      }
      paragraph = history.apply(WoInsertField(paragraph, 0, 'PAGE')).caret.paragraph;
    }
    final WoTextPoint start = (paragraph: paragraph, offset: 0);
    final WoChange change = history.apply(WoFormatParagraphs(start, start, WoParagraphSettings(alignment: alignment)));
    final WoParagraph now = change.paragraphs.first;
    return (paragraph: now, offset: now.text.length);
  }, selection: selection);
  return _at(after);
}

/// Replaces [selection] by a field with [instruction] (`PAGE`, `NUMPAGES`).
/// Returns the place behind it.
WoTextSelection woInsertField(WoHistory history, WoViewSelection selection, String instruction) {
  final WoTextSelection points = woSelectionOf(selection);
  final WoTextPoint after = history.transact(woTrMark('Field'), () {
    final WoTextPoint at = woDeleteSelected(history, selection);
    return history.apply(WoInsertField(at.paragraph, at.offset, instruction)).caret;
  }, selection: points);
  return _at(after);
}

/// Different first page: gives the section of [place] a first page with a
/// header and footer of its own, or not. Returns the start of the header (or
/// footer) at [shown], what the page of the caret shows then, created if
/// there is none.
WoTextSelection woSetTitlePage(WoHistory history, WoHeaderPlace shown, WoTextSelection selection, {required bool value}) =>
    _withOption(history, woTrMark('Different first page'), shown, selection,
        WoSetPageSetup(shown.section, WoPageSetup(titlePage: value), caret: selection.caret));

/// Different odd and even pages, for the whole document, as
/// [woSetTitlePage].
WoTextSelection woSetEvenPages(WoHistory history, WoHeaderPlace shown, WoTextSelection selection, {required bool value}) =>
    _withOption(history, woTrMark('Different odd and even pages'), shown, selection,
        WoSetEvenAndOddHeaders(value, caret: selection.caret));

WoTextSelection _withOption(
    WoHistory history, String label, WoHeaderPlace shown, WoTextSelection selection, WoEdit option) {
  final String part = history.transact(label, () {
    history.apply(option);
    return _ensure(history, shown, selection.caret);
  }, selection: selection);
  return history.document.partOf(selection.caret.paragraph) == part ? selection : _at(_startOf(history.document, part));
}

/// Link to previous: with [value] the section of [place] shows the header or
/// footer of the section before, else it gets a copy of its own. Returns its
/// start, null if nothing is to be changed.
WoTextSelection? woLinkToPrevious(WoHistory history, WoHeaderPlace place, WoTextSelection selection,
    {required bool value}) {
  final WoDocument document = history.document;
  if (place.section == 0 || woIsLinkedToPrevious(document, place) == value) return null;
  final WoTextPoint after = history.transact(woTrMark('Link to previous'), () {
    if (!value) {
      return history
          .apply(WoInsertHeaderFooter(place.section, type: place.type, footer: place.footer, caret: selection.caret))
          .caret;
    }
    final WoHeaderPlace previous = (section: place.section - 1, type: place.type, footer: place.footer);
    final WoTextPoint start = _startOf(document, _ensure(history, previous, selection.caret));
    history.apply(WoLinkHeaderFooter(place.section,
        type: place.type, footer: place.footer, caret: selection.caret, caretAfter: start));
    return start;
  }, selection: selection);
  return _at(after);
}
