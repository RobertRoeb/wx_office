// Paragraph formatting of a range of paragraphs as an edit
// (WoFormatParagraphs).

part of '../../wo_docx.dart';

/// Paragraph formatting that [WoFormatParagraphs] gives to paragraphs.
/// Every value that is not null is applied; null leaves the property as
/// it is. Distances are in twips.
///
/// As with [WoCharacterFormat], the values say what the paragraph looks
/// like afterwards (see [WoParagraphFormat]): direct formatting is written
/// only where the paragraph style does not already give the value, and
/// removed where it does.
///
/// | Value | Meaning |
/// | --- | --- |
/// | [alignment] | `left`, `center`, `right`, `both` (justified) or `distribute` |
/// | [indentLeft], [indentRight] | indents of the edges, -31680 to 31680 |
/// | [indentFirstLine] | of the first line relative to the left indent; negative: hanging |
/// | [indentSteps] | moves the left indent by this many steps of the default tab stop, to a multiple of it (Increase and Decrease indent); not below 0. In a list it changes the level instead, as Word does |
/// | [spaceBefore], [spaceAfter] | 0 to 31680 |
/// | [lineSpacing], [lineRule] | in 240ths of a line for `auto`, in twips for `exact` and `atLeast`; set together (the rule `auto` if not given) |
/// | [shading] | the background as `RRGGBB`, `none` for none |
///
/// ```dart
/// // centered, 6 pt after, one and a half lines
/// const WoParagraphSettings(alignment: 'center', spaceAfter: 120, lineSpacing: 360);
/// ```
class WoParagraphSettings {
  /// Creates the settings; see the class documentation for the values.
  const WoParagraphSettings({
    this.alignment,
    this.indentLeft,
    this.indentRight,
    this.indentFirstLine,
    this.indentSteps,
    this.spaceBefore,
    this.spaceAfter,
    this.lineSpacing,
    this.lineRule,
    this.shading,
  });

  /// `left`, `center`, `right`, `both` or `distribute`.
  final String? alignment;

  /// The left indent.
  final int? indentLeft;

  /// The right indent.
  final int? indentRight;

  /// The indent of the first line; negative for a hanging indent.
  final int? indentFirstLine;

  /// Steps of the default tab stop to move the left indent by.
  final int? indentSteps;

  /// The space before the paragraph.
  final int? spaceBefore;

  /// The space after the paragraph.
  final int? spaceAfter;

  /// The line spacing (see [lineRule]).
  final int? lineSpacing;

  /// `auto`, `exact` or `atLeast`.
  final String? lineRule;

  /// The background, `RRGGBB` or `none`.
  final String? shading;

  /// Whether no value is set.
  bool get isEmpty =>
      alignment == null &&
      indentLeft == null &&
      indentRight == null &&
      indentFirstLine == null &&
      indentSteps == null &&
      spaceBefore == null &&
      spaceAfter == null &&
      lineSpacing == null &&
      lineRule == null &&
      shading == null;

  @override
  bool operator ==(Object other) =>
      other is WoParagraphSettings &&
      other.alignment == alignment &&
      other.indentLeft == indentLeft &&
      other.indentRight == indentRight &&
      other.indentFirstLine == indentFirstLine &&
      other.indentSteps == indentSteps &&
      other.spaceBefore == spaceBefore &&
      other.spaceAfter == spaceAfter &&
      other.lineSpacing == lineSpacing &&
      other.lineRule == lineRule &&
      other.shading == shading;

  @override
  int get hashCode => Object.hash(alignment, indentLeft, indentRight, indentFirstLine, indentSteps, spaceBefore,
      spaceAfter, lineSpacing, lineRule, shading);

  @override
  String toString() => 'WoParagraphSettings(${<String>[
        if (alignment != null) 'alignment: $alignment',
        if (indentLeft != null) 'indentLeft: $indentLeft',
        if (indentRight != null) 'indentRight: $indentRight',
        if (indentFirstLine != null) 'indentFirstLine: $indentFirstLine',
        if (indentSteps != null) 'indentSteps: $indentSteps',
        if (spaceBefore != null) 'spaceBefore: $spaceBefore',
        if (spaceAfter != null) 'spaceAfter: $spaceAfter',
        if (lineSpacing != null) 'lineSpacing: $lineSpacing',
        if (lineRule != null) 'lineRule: $lineRule',
        if (shading != null) 'shading: $shading',
      ].join(', ')})';
}

/// Gives the paragraphs from the one of [start] to the one of [end] (in
/// either order) the paragraph formatting [settings].
///
/// The paragraphs of both ends are formatted, also for an empty range (the
/// paragraph of the caret), with one exception as in Word: a range that
/// ends at the start of a later paragraph that is not empty leaves that
/// paragraph out (it ends after the mark of the paragraph before; an empty
/// paragraph at the end is taken, as Select all ends there). Both ends
/// must be in the
/// same container; tables between them are formatted as a whole.
final class WoFormatParagraphs extends WoEdit {
  /// Creates the edit.
  const WoFormatParagraphs(this.start, this.end, this.settings);

  /// One end of the range.
  final WoTextPoint start;

  /// The other end.
  final WoTextPoint end;

  /// The formatting.
  final WoParagraphSettings settings;
}

extension on WoDocument {
  WoChange _formatParagraphs(WoFormatParagraphs edit) {
    final _WoParagraphFormatter formatter = _WoParagraphFormatter(this, edit.settings);
    formatter.check();
    final (WoTextPoint a, WoTextPoint b) = _orderedEnds(edit.start, edit.end);
    // (an empty paragraph at the end is in the range: Select all ends there)
    final bool skipLast =
        b.offset == 0 && !identical(a.paragraph._element, b.paragraph._element) && _lengthOf(b.paragraph._element) > 0;
    return _record(edit, a.paragraph._element, b.paragraph._element, (List<XmlElement> working) {
      final List<XmlElement> paragraphs = _paragraphsFromTo(working.first, working.last);
      if (skipLast) paragraphs.removeLast();
      for (final XmlElement p in paragraphs) {
        formatter.apply(p);
      }
      return (working, (0, a.offset), (working.length - 1, b.offset));
    });
  }
}

// Applies [WoParagraphSettings] to the properties of paragraphs.
class _WoParagraphFormatter {
  _WoParagraphFormatter(this.document, this.settings);

  final WoDocument document;
  final WoParagraphSettings settings;

  static const Set<String> _alignments = <String>{'left', 'center', 'right', 'both', 'distribute'};
  static const int _maxIndent = 31680;

  void check() {
    final String? alignment = settings.alignment;
    if (alignment != null && !_alignments.contains(alignment)) {
      throw WoDocxException('alignment $alignment is not left, center, right, both or distribute');
    }
    for (final (String name, int? value, int min) in <(String, int?, int)>[
      ('left indent', settings.indentLeft, -_maxIndent),
      ('right indent', settings.indentRight, -_maxIndent),
      ('first line indent', settings.indentFirstLine, -_maxIndent),
      ('space before', settings.spaceBefore, 0),
      ('space after', settings.spaceAfter, 0),
    ]) {
      if (value != null && (value < min || value > _maxIndent)) {
        throw WoDocxException('$name $value is outside $min..$_maxIndent');
      }
    }
    final int? steps = settings.indentSteps;
    if (steps != null && steps.abs() > 100) {
      throw WoDocxException('indent steps $steps are outside -100..100');
    }
    final String? rule = settings.lineRule;
    if (rule != null && rule != 'auto' && rule != 'exact' && rule != 'atLeast') {
      throw WoDocxException('line rule $rule is not auto, exact or atLeast');
    }
    if (rule != null && settings.lineSpacing == null) {
      throw const WoDocxException('a line rule needs the line spacing');
    }
    final int? line = settings.lineSpacing;
    if (line != null && (line < 1 || line > _maxIndent)) {
      throw WoDocxException('line spacing $line is outside 1..$_maxIndent');
    }
    final String? shading = settings.shading;
    if (shading != null && shading != 'none' && !RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(shading)) {
      throw WoDocxException('shading $shading is not RRGGBB or none');
    }
  }

  void apply(XmlElement p) {
    final WoParagraph paragraph = WoParagraph._(document, p);
    WoParagraphFormat now() => document.formats.paragraphFormat(paragraph);
    XmlElement? pPr = _childW(p, 'pPr');
    // an empty w:pPr goes if this edit made it empty (or added it)
    final bool removable = pPr == null || pPr.children.isNotEmpty;
    if (pPr == null) {
      pPr = _newW(p, 'pPr');
      p.children.insert(0, pPr);
    }
    final XmlElement properties = pPr;

    // One property: nothing if it has the value already; else the direct
    // setting goes, and is written only if the styles give another value.
    void property<T>(T? wanted, T Function(WoParagraphFormat) current, void Function() remove, void Function(T) write) {
      if (wanted == null || current(now()) == wanted) return;
      remove();
      if (current(now()) != wanted) write(wanted);
    }

    // attributes [names] of the child [local] go; an element without
    // attributes goes too
    void removeAttributes(String local, List<String> names) {
      final XmlElement? element = _childW(properties, local);
      if (element == null) return;
      for (final String name in names) {
        _setAttrW(element, name, null);
      }
      if (element.attributes.isEmpty && element.children.isEmpty) properties.children.remove(element);
    }

    void setAttribute(String local, String name, String value) =>
        _setAttrW(_ensureChildW(properties, local, _pPrOrder), name, value);

    property<String>(settings.alignment, (WoParagraphFormat f) => f.alignment, () => _removeChildrenW(properties, 'jc'),
        (String value) => _setAttrW(_ensureChildW(properties, 'jc', _pPrOrder), 'val', value));

    // the character based indents (…Chars) win over the twips in Word
    int? left = settings.indentLeft;
    final int? steps = settings.indentSteps;
    if (steps != null && steps != 0 && !_changeListLevel(paragraph, properties, steps)) {
      final int tab = max(1, document.formats.defaultTabStop);
      final int current = left ?? now().indentLeft;
      final int grid = steps > 0 ? (current ~/ tab + steps) * tab : ((current + tab - 1) ~/ tab + steps) * tab;
      left = grid.clamp(0, _maxIndent);
    }
    property<int>(left, (WoParagraphFormat f) => f.indentLeft,
        () => removeAttributes('ind', <String>['left', 'start', 'leftChars', 'startChars']),
        (int value) => setAttribute('ind', 'left', '$value'));
    property<int>(settings.indentRight, (WoParagraphFormat f) => f.indentRight,
        () => removeAttributes('ind', <String>['right', 'end', 'rightChars', 'endChars']),
        (int value) => setAttribute('ind', 'right', '$value'));
    property<int>(settings.indentFirstLine, (WoParagraphFormat f) => f.indentFirstLine,
        () => removeAttributes('ind', <String>['firstLine', 'hanging', 'firstLineChars', 'hangingChars']),
        (int value) => setAttribute('ind', value < 0 ? 'hanging' : 'firstLine', '${value.abs()}'));

    property<int>(settings.spaceBefore, (WoParagraphFormat f) => f.spaceBefore,
        () => removeAttributes('spacing', <String>['before', 'beforeLines', 'beforeAutospacing']),
        (int value) => setAttribute('spacing', 'before', '$value'));
    property<int>(settings.spaceAfter, (WoParagraphFormat f) => f.spaceAfter,
        () => removeAttributes('spacing', <String>['after', 'afterLines', 'afterAutospacing']),
        (int value) => setAttribute('spacing', 'after', '$value'));
    final int? line = settings.lineSpacing;
    property<(int, String)>(line == null ? null : (line, settings.lineRule ?? 'auto'),
        (WoParagraphFormat f) => (f.lineSpacing, f.lineRule),
        () => removeAttributes('spacing', <String>['line', 'lineRule']), ((int, String) value) {
      setAttribute('spacing', 'line', '${value.$1}');
      setAttribute('spacing', 'lineRule', value.$2);
    });

    final String? shading = settings.shading;
    property<String>(shading?.toUpperCase(), (WoParagraphFormat f) => f.shading ?? 'NONE',
        () => _removeChildrenW(properties, 'shd'), (String value) {
      final XmlElement shd = _ensureChildW(properties, 'shd', _pPrOrder);
      // colours of the theme would go before the new one
      for (final String theme in <String>[
        'themeColor', 'themeTint', 'themeShade', 'themeFill', 'themeFillTint', 'themeFillShade', //
      ]) {
        _setAttrW(shd, theme, null);
      }
      _setAttrW(shd, 'val', 'clear');
      _setAttrW(shd, 'color', 'auto');
      _setAttrW(shd, 'fill', value == 'NONE' ? 'auto' : value);
    });

    if (removable && properties.children.isEmpty && properties.attributes.isEmpty) p.children.remove(properties);
  }

  // Moves a paragraph in a list by [steps] levels, as far as the list has
  // them. Direct left and first line indents go, so that those of the level
  // apply. False if the paragraph is in no list or the list has only one
  // level: then the indent is changed.
  bool _changeListLevel(WoParagraph paragraph, XmlElement properties, int steps) {
    final WoListItem? item = document.formats.listOf(paragraph);
    if (item == null) return false;
    bool has(int level) => level >= 0 && level < 9 && document._numbering.level(item.numId, level) != null;
    if (!has(item.level - 1) && !has(item.level + 1)) return false;
    int level = item.level;
    for (int i = 0; i < steps.abs() && has(level + steps.sign); i++) {
      level += steps.sign;
    }
    if (level != item.level) {
      _removeChildrenW(properties, 'numPr');
      final XmlElement numPr = _ensureChildW(properties, 'numPr', _pPrOrder);
      numPr.children.add(_newW(numPr, 'ilvl', val: '$level'));
      numPr.children.add(_newW(numPr, 'numId', val: '${item.numId}'));
    }
    _removeListIndents(properties);
    return true;
  }
}
