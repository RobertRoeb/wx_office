// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// Tracked changes: which are at the selection, which come next, and accepting
// and rejecting them.

import 'dart:math';

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';

import 'text_edits.dart';

WoTextPosition _position(WoTextPoint point) => WoTextPosition(point.paragraph, point.offset);

bool _isIn(WoTextMap map, WoTrackedChange change) =>
    map.contains(change.start.paragraph) && map.contains(change.end.paragraph);

// The ends of the selection in the order of the text.
(WoTextPosition, WoTextPosition) _ends(WoViewSelection selection) =>
    selection.map.compare(selection.anchor, selection.caret) <= 0
        ? (selection.anchor, selection.caret)
        : (selection.caret, selection.anchor);

/// The changes of [all] in the selected text; without a selection the one at
/// the caret: if there are several, the one around it before those that only
/// begin or end there.
List<WoTrackedChange> woChangesAt(List<WoTrackedChange> all, WoViewSelection selection) {
  final WoTextMap map = selection.map;
  final (WoTextPosition from, WoTextPosition to) = _ends(selection);
  final bool collapsed = from == to;
  WoTrackedChange? beside;
  final List<WoTrackedChange> result = <WoTrackedChange>[];
  for (final WoTrackedChange change in all) {
    if (!_isIn(map, change)) continue;
    final WoTextPosition start = _position(change.start);
    final WoTextPosition end = _position(change.end);
    if (map.compare(start, to) > 0 || map.compare(end, from) < 0) continue;
    final bool touches = map.compare(start, to) == 0 || map.compare(end, from) == 0;
    if (collapsed) {
      if (!touches) return <WoTrackedChange>[change];
      beside ??= change;
    } else if (!touches || map.compare(start, end) == 0) {
      result.add(change);
    }
  }
  return beside == null ? result : <WoTrackedChange>[beside];
}

/// The change of [all] after the selection, or with [back] before it; after
/// the last one the first. [current]: the one that is selected, of several
/// at the same place. With [here] also one that begins at the caret. Null if
/// there is none.
WoTrackedChange? woNextChange(List<WoTrackedChange> all, WoViewSelection selection,
    {WoTrackedChange? current, bool back = false, bool here = false}) {
  if (all.isEmpty) return null;
  final int now = current == null ? -1 : all.indexOf(current);
  if (now >= 0) return all[(now + (back ? -1 : 1)) % all.length];
  final WoTextMap map = selection.map;
  final (WoTextPosition from, WoTextPosition to) = _ends(selection);
  int first = -1;
  int last = -1;
  int before = -1;
  for (int i = 0; i < all.length; i++) {
    if (!_isIn(map, all[i])) continue;
    if (first < 0) first = i;
    last = i;
    final WoTextPosition start = _position(all[i].start);
    if (map.compare(start, from) < 0) before = i;
    if (!back && map.compare(start, to) >= (here ? 0 : 1)) return all[i];
  }
  if (back) return all[before >= 0 ? before : (max(0, first) - 1) % all.length];
  return all[(last + 1) % all.length];
}

/// Accepts or rejects [changes], or [all] of the document, as one step of
/// [history]. Returns the caret.
WoTextSelection woResolveChanges(WoHistory history, WoViewSelection selection, List<WoTrackedChange> changes,
    {required bool accept, bool all = false}) {
  final WoTextSelection before = woSelectionOf(selection);
  // (a change that is selected: back to where it began)
  final WoTextPoint place = !all && changes.length == 1 ? changes.single.start : before.caret;
  final WoDocument document = history.document;
  final bool inNote = document.noteOf(place.paragraph) != null;
  final String label = accept
      ? (all ? woTrMark('Accept all changes') : woTrMark('Accept change'))
      : (all ? woTrMark('Reject all changes') : woTrMark('Reject change'));
  final WoChange change = history.transact(
      label,
      () => history.apply(all
          ? WoResolveChanges.all(place, accept: accept)
          : WoResolveChanges(changes, place, accept: accept)),
      selection: before);
  WoTextPoint caret = change.caret;
  // the note of the caret went with its reference
  if (inNote && document.noteOf(caret.paragraph) == null) {
    caret = (paragraph: document.paragraphs.first, offset: 0);
  }
  return (anchor: caret, caret: caret);
}

/// Switches the recording of changes on or off, as one step of [history].
/// Returns the same selection.
WoTextSelection woSetTracking(WoHistory history, WoViewSelection selection, {required bool value}) {
  final WoTextSelection now = woSelectionOf(selection);
  history.transact(woTrMark('Track changes'), () => history.apply(WoSetTracking(value, caret: now.caret)), selection: now);
  return now;
}

/// Who did [change] and when, for the user: "Deleted by Ada, 2026-03-04 05:06".
String woDescribeChange(WoTrackedChange change) {
  final String what = switch (change.kind) {
    WoTrackedChangeKind.insertion => woTr('Inserted'),
    WoTrackedChangeKind.deletion => woTr('Deleted'),
    WoTrackedChangeKind.moveFrom => woTr('Moved away'),
    WoTrackedChangeKind.moveTo => woTr('Moved here'),
    WoTrackedChangeKind.formatting => woTr('Formatting changed'),
  };
  final String date = woDateText(change.date);
  final String who = change.author.isEmpty
      ? what
      : woTr('{what} by {name}', args: <String, String>{'what': what, 'name': change.author});
  return date.isEmpty ? who : '$who, $date';
}

/// [date] with the time in minutes, empty for null.
String woDateText(DateTime? date) {
  if (date == null) return '';
  String two(int n) => '$n'.padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
}
