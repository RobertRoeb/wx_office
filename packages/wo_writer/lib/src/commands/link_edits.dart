// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Links: from the selection of the view to the edits of the model.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

/// What the link dialog shows for a selection: the text that becomes the
/// link, null if it cannot be changed (several paragraphs), and the link that
/// is there.
typedef WoLinkPlace = ({String? text, WoLink? link});

// The selected text in each paragraph; without a selection the link at the
// caret, or the caret.
List<({WoParagraph paragraph, int start, int end})> _ranges(WoDocument document, WoViewSelection selection) {
  final WoTextSelection s = woSelectionOf(selection);
  if (s.anchor == s.caret) {
    final WoLink? link = document.linkAt(s.caret);
    return <({WoParagraph paragraph, int start, int end})>[
      (paragraph: s.caret.paragraph, start: link?.start ?? s.caret.offset, end: link?.end ?? s.caret.offset),
    ];
  }
  if (woSelectedCells(document, selection) != null) throw const WoDocxException('table cells are selected');
  final bool forward = selection.map.compare(selection.anchor, selection.caret) <= 0;
  final WoTextPosition a = forward ? selection.anchor : selection.caret;
  final WoTextPosition b = forward ? selection.caret : selection.anchor;
  final List<WoParagraph> all = selection.map.paragraphs;
  final List<({WoParagraph paragraph, int start, int end})> result = <({WoParagraph paragraph, int start, int end})>[];
  for (int i = all.indexOf(a.paragraph); i <= all.indexOf(b.paragraph); i++) {
    final int start = i == all.indexOf(a.paragraph) ? a.offset : 0;
    int end = all[i] == b.paragraph ? b.offset : all[i].text.length;
    // a double click selects the space behind a word, too
    while (end > start + 1 && all[i].text[end - 1] == ' ') {
      end--;
    }
    if (end > start) result.add((paragraph: all[i], start: start, end: end));
  }
  return result;
}

/// What the selection says about the link to make or to change.
WoLinkPlace woLinkPlaceOf(WoDocument document, WoViewSelection selection) {
  final List<({WoParagraph paragraph, int start, int end})> ranges;
  try {
    ranges = _ranges(document, selection);
  } on WoDocxException {
    return (text: null, link: null);
  }
  if (ranges.isEmpty) return (text: null, link: null);
  final ({WoParagraph paragraph, int start, int end}) r = ranges.first;
  WoLink? link;
  for (final WoLink l in document.linksOf(r.paragraph)) {
    if (l.start < r.end && r.start < l.end) link ??= l;
  }
  final String text = r.paragraph.text.substring(r.start, r.end);
  // pictures, fields and the like cannot be typed in a text field
  final bool plain = ranges.length == 1 &&
      !text.contains(RegExp('[\u0000-\u001F$woObjectCharacter]')) &&
      !r.paragraph.fields.any((WoField f) => f.name != 'HYPERLINK' && f.start < r.end && r.start < f.end);
  return (text: plain ? text : null, link: link);
}

/// Makes the selected text (or the link at the caret) a link to [url] or to
/// [heading]. [text] is its new text, null to keep it; with nothing selected
/// and no text, the address is the text. Returns the selection after it: the
/// caret behind the link.
WoTextSelection? woSetLink(WoHistory history, WoViewSelection selection, {String? url, WoParagraph? heading, String? text}) {
  final List<({WoParagraph paragraph, int start, int end})> ranges = _ranges(history.document, selection);
  if (ranges.isEmpty) return null;
  final ({WoParagraph paragraph, int start, int end}) first = ranges.first;
  String? newText = ranges.length > 1 ? null : text;
  if (newText != null && newText.isEmpty) newText = null;
  if (newText == null && first.start == first.end) newText = url ?? heading!.text.trim();
  if (newText == first.paragraph.text.substring(first.start, first.end)) newText = null;
  return _apply(history, selection, woTrMark('Link'), <WoSetLink>[
    for (final ({WoParagraph paragraph, int start, int end}) r in ranges)
      WoSetLink(r.paragraph, r.start, r.end, url: url, heading: heading, text: newText),
  ]);
}

/// Removes the links of the selected text, or that at the caret; their text
/// stays. Null if there is none.
WoTextSelection? woRemoveLink(WoHistory history, WoViewSelection selection) {
  final WoDocument document = history.document;
  final List<WoSetLink> edits = <WoSetLink>[
    for (final ({WoParagraph paragraph, int start, int end}) r in _ranges(document, selection))
      if (document.linksOf(r.paragraph).any((WoLink l) => l.start < r.end && r.start < l.end))
        WoSetLink(r.paragraph, r.start, r.end),
  ];
  return edits.isEmpty ? null : _apply(history, selection, woTrMark('Remove link'), edits, keep: true);
}

WoTextSelection _apply(WoHistory history, WoViewSelection selection, String label, List<WoSetLink> edits, {bool keep = false}) {
  final WoTextSelection before = woSelectionOf(selection);
  WoTextSelection result = before;
  history.transact(label, () {
    WoTextPoint moved(WoTextPoint p, WoSetLink edit, WoChange change) =>
        p.paragraph == edit.paragraph ? (paragraph: change.caret.paragraph, offset: p.offset) : p;
    for (final WoSetLink edit in edits) {
      final WoChange change = history.apply(edit);
      result = keep
          ? (anchor: moved(result.anchor, edit, change), caret: moved(result.caret, edit, change))
          : (anchor: change.caret, caret: change.caret);
    }
  }, selection: before);
  return result;
}

/// [text] typed as an address, with the scheme if it lacks one: `https://`, or
/// `mailto:` for an e-mail address. Null if it is no address that a link may
/// go to (see [woIsSafeUrl]).
String? woUrlOf(String text) {
  final String typed = text.trim();
  if (typed.isEmpty || typed.contains(RegExp(r'\s'))) return null;
  if (woIsSafeUrl(typed)) return typed;
  if (RegExp(r'^[^@/:]+@[^@/:]+$').hasMatch(typed)) return 'mailto:$typed';
  // (a port is no scheme: "localhost:8080")
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:(?!\d)').hasMatch(typed)) return null;
  return woIsSafeUrl('https://$typed') ? 'https://$typed' : null;
}
