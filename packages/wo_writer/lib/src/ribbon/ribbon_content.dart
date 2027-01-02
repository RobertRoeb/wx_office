// Copyright (c) 2026-2027 Robert Roebling
// Licensed under the EUPL, version 1.2 (see LICENSE)
// SPDX-License-Identifier: EUPL-1.2

// The tabs File (backstage, see main_frame.dart), Home, Insert, Layout,
// References and View of the main window, after docs/RIBBON.md.

import 'package:wo_core/wo_core.dart';
import 'package:wo_docx/wo_docx.dart';
import 'package:wo_layout/wo_layout.dart';
import 'package:wo_shell/wo_shell.dart';

import '../commands/editor_state.dart';
import '../commands/main_commands.dart';
import 'table_preview.dart';

/// Fonts offered in the font combo box: the free fonts and the Microsoft
/// fonts they replace (see wo_fonts).
const List<String> woFontChoices = <String>[
  'Caladea', 'Calibri', 'Cambria', 'Carlito', 'Arial', 'Courier New',
  'Liberation Mono', 'Liberation Sans', 'Liberation Serif', 'Times New Roman',
];

/// Font sizes offered in the size combo box.
const List<String> woFontSizeChoices = <String>[
  '8', '9', '10', '10.5', '11', '12', '14', '16', '18', '20', '22', '24', '26', '28', '36', '48', '72',
];

/// Paragraph styles of the style gallery: name (as in Word) and label.
const List<(String, String)> woGalleryStyles = <(String, String)>[
  ('Normal', 'Normal'),
  ('No Spacing', 'No spacing'),
  ('Heading 1', 'Heading 1'),
  ('Heading 2', 'Heading 2'),
  ('Heading 3', 'Heading 3'),
  ('Title', 'Title'),
  ('Subtitle', 'Subtitle'),
  ('Quote', 'Quote'),
];

String _number(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

List<WoMenuEntry> _colourMenu(String command, List<(String, String)> colours, {String? none}) => <WoMenuEntry>[
      if (none != null) WoMenuEntry(command, label: none, params: const <String, Object?>{'colour': 'none'}),
      if (none != null) const WoMenuEntry.separator(),
      for (final (String label, String colour) in colours)
        WoMenuEntry(command, label: label, params: <String, Object?>{'colour': colour}, colour: colour),
    ];

WoRibbonButton _headerFooterButton() => WoRibbonButton('insert.header_footer',
    menu: _stringMenu('insert.header_footer', 'part', <(String, String)>[
      ('header', woTrMark('Edit header')),
      ('footer', woTrMark('Edit footer')),
      ('remove_header', woTrMark('Remove header')),
      ('remove_footer', woTrMark('Remove footer')),
    ]));

// [inside] a header or footer also at the cursor.
WoRibbonButton _pageNumberButton({bool inside = false}) => WoRibbonButton('insert.page_number',
    menu: _stringMenu('insert.page_number', 'position', <(String, String)>[
      if (inside) ('current', woTrMark('At the cursor')),
      ('top_left', woTrMark('Top left')),
      ('top_center', woTrMark('Top center')),
      ('top_right', woTrMark('Top right')),
      ('bottom_left', woTrMark('Bottom left')),
      ('bottom_center', woTrMark('Bottom center')),
      ('bottom_right', woTrMark('Bottom right')),
    ]));

final List<(String, String)> _textColours = <(String, String)>[
  (woTrMark('Black'), '#000000'),
  (woTrMark('Dark red'), '#c00000'),
  (woTrMark('Red'), '#ff0000'),
  (woTrMark('Orange'), '#ffc000'),
  (woTrMark('Yellow'), '#ffff00'),
  (woTrMark('Light green'), '#92d050'),
  (woTrMark('Green'), '#00b050'),
  (woTrMark('Light blue'), '#00b0f0'),
  (woTrMark('Blue'), '#0070c0'),
  (woTrMark('Dark blue'), '#002060'),
  (woTrMark('Purple'), '#7030a0'),
];

final List<(String, String)> _highlightColours = <(String, String)>[
  (woTrMark('Yellow'), '#ffff00'),
  (woTrMark('Bright green'), '#00ff00'),
  (woTrMark('Turquoise'), '#00ffff'),
  (woTrMark('Pink'), '#ff00ff'),
  (woTrMark('Blue'), '#0000ff'),
  (woTrMark('Red'), '#ff0000'),
  (woTrMark('Grey'), '#c0c0c0'),
];

final List<(String, String)> _lightColours = <(String, String)>[
  (woTrMark('Light grey'), '#d9d9d9'),
  (woTrMark('Light yellow'), '#fff2cc'),
  (woTrMark('Light green'), '#e2efd9'),
  (woTrMark('Light blue'), '#deeaf6'),
  (woTrMark('Light orange'), '#fbe4d5'),
  (woTrMark('Light purple'), '#e7e0f0'),
];

// Strong ones, for the header of a table.
final List<(String, String)> _strongColours = <(String, String)>[
  (woTrMark('Dark blue'), '#1f3864'),
  (woTrMark('Blue'), '#4472c4'),
  (woTrMark('Dark green'), '#385623'),
  (woTrMark('Green'), '#70ad47'),
  (woTrMark('Orange'), '#ed7d31'),
  (woTrMark('Dark red'), '#c00000'),
  (woTrMark('Dark grey'), '#404040'),
  (woTrMark('Black'), '#000000'),
];

/// How a picture stands in the text, and what it is attached to: the menu of
/// Wrap text in the ribbon and the context menu.
List<WoMenuEntry> woPictureMenu(WoEditorState state) => <WoMenuEntry>[
      for (final (String mode, String label) in woPictureWraps)
        WoMenuEntry('layout.wrap_text',
            label: label, params: <String, Object?>{'mode': mode}, isChecked: () => state.pictureWrap == mode),
      const WoMenuEntry.separator(),
      for (final (String to, String label) in <(String, String)>[
        ('text', woTrMark('Move with text')),
        ('page', woTrMark('Fix position on page')),
      ])
        WoMenuEntry('layout.attach_picture',
            label: label, params: <String, Object?>{'to': to}, isChecked: () => state.pictureAttached == to),
      const WoMenuEntry.separator(),
      WoMenuEntry('layout.picture_distance', label: woTrMark('Distance to text …')),
    ];

List<WoMenuEntry> _stringMenu(String command, String param, List<(String, String)> entries) => <WoMenuEntry>[
      for (final (String value, String label) in entries)
        WoMenuEntry(command, label: label, params: <String, Object?>{param: value}),
    ];

/// The Clipboard group, the first group of every tab: Undo and Redo in the
/// first column (there is no quick access bar), then Copy/Paste and
/// Cut/Format painter.
WoRibbonGroup _clipboard() => WoRibbonGroup(
    woTrMark('Clipboard'),
    const WoRibbonTools(<List<WoRibbonButton>>[
      <WoRibbonButton>[WoRibbonButton('edit.undo'), WoRibbonButton('edit.copy'), WoRibbonButton('edit.cut')],
      <WoRibbonButton>[
        WoRibbonButton('edit.redo'),
        WoRibbonButton('edit.paste'),
        WoRibbonButton('edit.format_painter'),
      ],
    ]),
    icon: 'edit.paste');

/// Returns the tabs of the ribbon, reading the current values from [state].
List<WoRibbonTab> woMainRibbonTabs(WoEditorState state) => <WoRibbonTab>[
      // ---------------------------------------------------------------- Home
      WoRibbonTab(woTrMark('Home'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Font'),
            WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[
                WoRibbonCombo('format.font_name',
                    choices: woFontChoices,
                    sizeText: 'Times New Roman',
                    value: () => state.fontName,
                    toParams: (String text) =>
                        text.trim().isEmpty ? null : <String, Object?>{'name': text.trim()}),
                WoRibbonCombo('format.font_size',
                    choices: woFontSizeChoices,
                    sizeText: '10.5',
                    // empty where the selection has several sizes
                    value: () => state.fontSize <= 0 ? '' : _number(state.fontSize),
                    toParams: (String text) {
                      final double? points = double.tryParse(text.trim().replaceAll(',', '.'));
                      return points == null ? null : <String, Object?>{'points': points};
                    }),
                const WoRibbonButton('format.grow_font'),
                const WoRibbonButton('format.shrink_font'),
                WoRibbonButton('format.change_case',
                    menu: _stringMenu('format.change_case', 'mode', <(String, String)>[
                      ('sentence', woTrMark('Sentence case.')),
                      ('lower', woTrMark('lowercase')),
                      ('upper', woTrMark('UPPERCASE')),
                      ('capitalize', woTrMark('Capitalize Each Word')),
                      ('toggle', woTrMark('tOGGLE cASE')),
                    ])),
              ],
              <WoRibbonItem>[
                const WoRibbonButton('format.bold'),
                const WoRibbonButton('format.italic'),
                const WoRibbonButton('format.underline'),
                const WoRibbonButton('format.strikethrough'),
                const WoRibbonButton('format.superscript'),
                const WoRibbonButton('format.subscript'),
                WoRibbonButton('format.highlight',
                    menu: _colourMenu('format.highlight', _highlightColours, none: woTrMark('No colour')),
                    mainParams: () => <String, Object?>{'colour': state.highlightColour},
                    colour: () => state.highlightColour),
                WoRibbonButton('format.font_color',
                    menu: _colourMenu('format.font_color', _textColours, none: woTrMark('Automatic')),
                    mainParams: () => <String, Object?>{'colour': state.fontColour},
                    colour: () => state.fontColour),
                const WoRibbonButton('format.clear'),
              ],
            ]),
            icon: 'font.bold'),
        WoRibbonGroup(
            woTrMark('Paragraph'),
            WoRibbonTools(<List<WoRibbonButton>>[
              <WoRibbonButton>[
                const WoRibbonButton('para.bullets'),
                const WoRibbonButton('para.numbering'),
                WoRibbonButton('para.multilevel',
                    menu: _stringMenu('para.multilevel', 'style', <(String, String)>[
                      ('none', woTrMark('None')),
                      ('outline', woTrMark('1. a. i.')),
                      ('legal', woTrMark('1. 1.1. 1.1.1.')),
                      ('headings', woTrMark('Headings 1, 1.1, 1.1.1')),
                    ])),
              ],
              <WoRibbonButton>[
                const WoRibbonButton('para.decrease_indent'),
                const WoRibbonButton('para.increase_indent'),
                WoRibbonButton('para.line_spacing', menu: <WoMenuEntry>[
                  for (final double lines in <double>[1.0, 1.15, 1.5, 2.0, 2.5, 3.0])
                    WoMenuEntry('para.line_spacing', label: _number(lines), params: <String, Object?>{'lines': lines}),
                ]),
                WoRibbonButton('para.flow', menu: <WoMenuEntry>[
                  for (final (String setting, String label) in woParagraphFlows)
                    WoMenuEntry('para.flow',
                        label: label,
                        params: <String, Object?>{'setting': setting},
                        isChecked: () => state.paragraphFlow.contains(setting)),
                ]),
              ],
              const <WoRibbonButton>[
                WoRibbonButton('para.align_left'),
                WoRibbonButton('para.align_center'),
                WoRibbonButton('para.align_right'),
                WoRibbonButton('para.justify'),
              ],
              <WoRibbonButton>[
                const WoRibbonButton('view.formatting_marks'),
                WoRibbonButton('para.shading',
                    menu: _colourMenu('para.shading', _lightColours, none: woTrMark('No colour')),
                    mainParams: () => <String, Object?>{'colour': state.shadingColour},
                    colour: () => state.shadingColour),
                WoRibbonButton('para.borders',
                    menu: _stringMenu('para.borders', 'kind', <(String, String)>[
                      ('bottom', woTrMark('Bottom border')),
                      ('top', woTrMark('Top border')),
                      ('left', woTrMark('Left border')),
                      ('right', woTrMark('Right border')),
                      ('none', woTrMark('No border')),
                      ('all', woTrMark('All borders')),
                      ('outside', woTrMark('Outside borders')),
                    ])),
              ],
            ]),
            icon: 'paragraph.align_left'),
        WoRibbonGroup(
            woTrMark('Styles'),
            WoRibbonGalleryBlock(<WoMenuEntry>[
              for (final (String name, String label) in woGalleryStyles)
                WoMenuEntry('format.style', label: label, params: <String, Object?>{'name': name}),
            ], selected: () => state.style),
            icon: 'font.change_case'),
        WoRibbonGroup(
            woTrMark('Editing'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('edit.find'),
              WoRibbonButton('edit.replace'),
              WoRibbonButton('edit.select_all'),
            ], small: true),
            icon: 'edit.find'),
      ]),

      // -------------------------------------------------------------- Insert
      WoRibbonTab(woTrMark('Insert'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Pages'),
            WoRibbonButtons(<WoRibbonButton>[
              const WoRibbonButton('insert.blank_page'),
              WoRibbonButton('insert.break',
                  menu: _stringMenu('insert.break', 'kind', <(String, String)>[
                    ('page', woTrMark('Page break')),
                    ('column', woTrMark('Column break')),
                    ('section_next_page', woTrMark('Section break (next page)')),
                    ('section_continuous', woTrMark('Section break (continuous)')),
                  ])),
            ])),
        WoRibbonGroup(
            woTrMark('Tables'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('insert.table', menu: <WoMenuEntry>[
                for (final (int rows, int columns) in <(int, int)>[(2, 2), (3, 3), (4, 4), (5, 3), (6, 4)])
                  WoMenuEntry('insert.table',
                      label: '$columns × $rows', params: <String, Object?>{'rows': rows, 'columns': columns}),
                const WoMenuEntry.separator(),
                const WoMenuEntry('insert.table_size'),
              ]),
            ])),
        WoRibbonGroup(
            woTrMark('Illustrations'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('insert.picture',
                  menu: _stringMenu('insert.picture', 'source', <(String, String)>[
                    ('file', woTrMark('From file')),
                    ('url', woTrMark('From URL')),
                  ])),
              const WoRibbonButton('insert.drawing'),
              const WoRibbonButton('picture.edit'),
              WoRibbonButton('insert.shape',
                  menu: _stringMenu('insert.shape', 'kind', <(String, String)>[
                    ('rectangle', woTrMark('Rectangle')),
                    ('ellipse', woTrMark('Ellipse')),
                    ('line', woTrMark('Line')),
                    ('arrow', woTrMark('Arrow')),
                  ])),
              WoRibbonButton('insert.chart',
                  menu: _stringMenu('insert.chart', 'kind', <(String, String)>[
                    ('column', woTrMark('Column')),
                    ('bar', woTrMark('Bar')),
                    ('line', woTrMark('Line')),
                    ('pie', woTrMark('Pie')),
                  ])),
            ])),
        WoRibbonGroup(
            woTrMark('Comments'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('insert.comment'),
              WoRibbonButton('insert.link'),
            ])),
        WoRibbonGroup(
            woTrMark('Header & footer'),
            WoRibbonButtons(<WoRibbonButton>[
              _headerFooterButton(),
              _pageNumberButton(),
            ])),
        WoRibbonGroup(
            woTrMark('Text'),
            WoRibbonButtons(<WoRibbonButton>[
              const WoRibbonButton('insert.text_box'),
              const WoRibbonButton('insert.text_art'),
              WoRibbonButton('insert.drop_cap',
                  menu: _stringMenu('insert.drop_cap', 'kind', <(String, String)>[
                    ('none', woTrMark('None')),
                    ('dropped', woTrMark('Dropped')),
                    ('margin', woTrMark('In margin')),
                  ])),
              const WoRibbonButton('insert.date_time'),
              const WoRibbonButton('insert.text_from_file'),
              const WoRibbonButton('insert.field'),
            ])),
        WoRibbonGroup(
            woTrMark('Symbols'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('insert.symbol', menu: <WoMenuEntry>[
                for (final String char in <String>['©', '®', '™', '€', '£', '§', '¶', '°', '±', '×', '÷', '–', '—', '…'])
                  WoMenuEntry('insert.symbol', label: char, params: <String, Object?>{'char': char}),
              ]),
            ])),
      ]),

      // -------------------------------------------------------------- Layout
      WoRibbonTab(woTrMark('Layout'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Page setup'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('layout.margins',
                  menu: _stringMenu('layout.margins', 'name', <(String, String)>[
                    ('normal', woTrMark('Normal')),
                    ('narrow', woTrMark('Narrow')),
                    ('moderate', woTrMark('Moderate')),
                    ('wide', woTrMark('Wide')),
                    ('custom', woTrMark('Custom margins…')),
                  ])),
              WoRibbonButton('layout.orientation',
                  menu: _stringMenu('layout.orientation', 'name', <(String, String)>[
                    ('portrait', woTrMark('Portrait')),
                    ('landscape', woTrMark('Landscape')),
                  ])),
              WoRibbonButton('layout.size',
                  menu: _stringMenu('layout.size', 'name', <(String, String)>[
                    ('A4', 'A4 (21 × 29.7 cm)'),
                    ('A5', 'A5 (14.8 × 21 cm)'),
                    ('A3', 'A3 (29.7 × 42 cm)'),
                    ('Letter', 'US Letter (8.5 × 11 in)'),
                    ('Legal', 'US Legal (8.5 × 14 in)'),
                    ('Executive', 'Executive (7.25 × 10.5 in)'),
                  ])),
              WoRibbonButton('layout.columns', menu: <WoMenuEntry>[
                for (final int count in <int>[1, 2, 3])
                  WoMenuEntry('layout.columns', label: '$count', params: <String, Object?>{'count': count}),
              ]),
              WoRibbonButton('insert.break',
                  menu: _stringMenu('insert.break', 'kind', <(String, String)>[
                    ('page', woTrMark('Page break')),
                    ('column', woTrMark('Column break')),
                    ('section_next_page', woTrMark('Section break (next page)')),
                    ('section_continuous', woTrMark('Section break (continuous)')),
                  ])),
              WoRibbonButton('layout.line_numbers',
                  menu: _stringMenu('layout.line_numbers', 'mode', <(String, String)>[
                    ('none', woTrMark('None')),
                    ('continuous', woTrMark('Continuous')),
                    ('restart_page', woTrMark('Restart each page')),
                    ('restart_section', woTrMark('Restart each section')),
                  ])),
              WoRibbonButton('layout.hyphenation',
                  menu: _stringMenu('layout.hyphenation', 'mode', <(String, String)>[
                    ('none', woTrMark('None')),
                    ('automatic', woTrMark('Automatic')),
                  ])),
            ])),
        WoRibbonGroup(
            woTrMark('Paragraph'),
            WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[
                WoRibbonSpin('para.indent_left',
                    valueCm: () => woTwipsToCm(state.indentLeft),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
                WoRibbonSpin('para.space_before',
                    valueCm: () => woTwipsToCm(state.spaceBefore),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
              ],
              <WoRibbonItem>[
                WoRibbonSpin('para.indent_right',
                    valueCm: () => woTwipsToCm(state.indentRight),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
                WoRibbonSpin('para.space_after',
                    valueCm: () => woTwipsToCm(state.spaceAfter),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
              ],
            ], columns: true),
            icon: 'layout.indent_left'),
        WoRibbonGroup(
            woTrMark('Arrange'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('layout.wrap_text', menu: woPictureMenu(state)),
              WoRibbonButton('layout.bring_forward',
                  mainParams: () => const <String, Object?>{'to': 'step'},
                  menu: _stringMenu('layout.bring_forward', 'to', <(String, String)>[
                    ('step', woTrMark('Bring forward')),
                    ('front', woTrMark('Bring to front')),
                  ])),
              WoRibbonButton('layout.send_backward',
                  mainParams: () => const <String, Object?>{'to': 'step'},
                  menu: _stringMenu('layout.send_backward', 'to', <(String, String)>[
                    ('step', woTrMark('Send backward')),
                    ('back', woTrMark('Send to back')),
                  ])),
              WoRibbonButton('layout.align', menu: <WoMenuEntry>[
                for (final (int i, (String to, String label)) in woPictureAligns.indexed) ...<WoMenuEntry>[
                  if (i == 3) const WoMenuEntry.separator(),
                  WoMenuEntry('layout.align',
                      label: label,
                      params: <String, Object?>{'to': to},
                      isChecked: () => state.pictureAlign.$1 == to || state.pictureAlign.$2 == to),
                ],
              ]),
              const WoRibbonButton('layout.group'),
            ])),
        WoRibbonGroup(
            woTrMark('Background'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('layout.watermark',
                  menu: _stringMenu('layout.watermark', 'kind', <(String, String)>[
                    ('none', woTrMark('None')),
                    ('confidential', woTrMark('Confidential')),
                    ('draft', woTrMark('Draft')),
                    ('custom', woTrMark('Custom watermark')),
                  ])),
              WoRibbonButton('layout.page_color',
                  menu: _colourMenu('layout.page_color', _lightColours, none: woTrMark('No colour')),
                  mainParams: () => <String, Object?>{'colour': state.pageColour},
                  colour: () => state.pageColour),
            ])),
      ]),

      // ---------------------------------------------------------- References
      WoRibbonTab(woTrMark('References'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Table of contents'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('references.toc', menu: <WoMenuEntry>[
                ..._stringMenu('references.toc', 'kind', <(String, String)>[
                  ('title', woTrMark('With title')),
                  ('plain', woTrMark('Without title')),
                  ('custom', woTrMark('Custom …')),
                ]),
                const WoMenuEntry.separator(),
                WoMenuEntry('references.toc',
                    label: woTrMark('Remove table of contents'), params: const <String, Object?>{'kind': 'remove'}),
              ]),
              WoRibbonButton('references.toc_level', menu: <WoMenuEntry>[
                for (final (int level, String label) in <(int, String)>[
                  (0, woTrMark('Not in the table of contents')),
                  (1, woTrMark('Level 1')),
                  (2, woTrMark('Level 2')),
                  (3, woTrMark('Level 3')),
                ])
                  WoMenuEntry('references.toc_level', label: label, params: <String, Object?>{'level': level}),
              ]),
              WoRibbonButton('references.toc_update',
                  menu: _stringMenu('references.toc_update', 'what', <(String, String)>[
                    ('all', woTrMark('Entire table')),
                    ('numbers', woTrMark('Page numbers only')),
                  ])),
            ])),
        WoRibbonGroup(
            woTrMark('Footnotes'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('references.footnote'),
              WoRibbonButton('references.endnote'),
              WoRibbonButton('references.show_notes'),
            ])),
        WoRibbonGroup(
            woTrMark('Captions'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('references.caption'),
              WoRibbonButton('references.captions_update'),
            ])),
        WoRibbonGroup(woTrMark('Links'), const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('insert.link'), WoRibbonButton('link.remove')])),
      ]),

      // -------------------------------------------------------------- Review
      WoRibbonTab(woTrMark('Review'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Comments'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('insert.comment'),
              WoRibbonButton('review.previous'),
              WoRibbonButton('review.next'),
              WoRibbonButton('review.resolve'),
              WoRibbonButton('review.delete'),
              WoRibbonButton('review.pane'),
            ])),
        WoRibbonGroup(
            woTrMark('Changes'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('review.track_changes'),
              WoRibbonButton('review.show_changes'),
              WoRibbonButton('review.previous_change'),
              WoRibbonButton('review.next_change'),
              WoRibbonButton('review.accept_change'),
              WoRibbonButton('review.reject_change'),
              WoRibbonButton('review.accept_all_changes'),
              WoRibbonButton('review.reject_all_changes'),
            ])),
      ]),

      // ---------------------------------------------------------------- View
      WoRibbonTab(woTrMark('View'), <WoRibbonGroup>[
        WoRibbonGroup(
            woTrMark('Navigation'),
            const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('view.navigation')], small: true)),
        WoRibbonGroup(
            woTrMark('Zoom'),
            WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[
                WoRibbonCombo('view.zoom',
                    choices: <String>[for (final int z in woZoomSteps) '$z %'],
                    sizeText: '500 %',
                    value: () => '${state.zoom} %',
                    toParams: (String text) {
                      final int? percent = int.tryParse(text.replaceAll('%', '').trim());
                      return percent == null ? null : <String, Object?>{'percent': percent};
                    }),
                const WoRibbonButton('view.zoom_out'),
                const WoRibbonButton('view.zoom_in'),
              ],
              const <WoRibbonItem>[
                WoRibbonButton('view.fit_page'),
                WoRibbonButton('view.fit_width'),
                WoRibbonButton('view.zoom_100'),
                WoRibbonButton('view.multiple_pages'),
              ],
            ]),
            icon: 'view.zoom_in'),
        WoRibbonGroup(
            woTrMark('Appearance'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('view.theme',
                  menu: _stringMenu('view.theme', 'mode', <(String, String)>[
                    ('light', woTrMark('Light')),
                    ('dark', woTrMark('Dark')),
                    ('system', woTrMark('Same as system')),
                  ])),
              const WoRibbonButton('view.dark_document'),
            ])),
        WoRibbonGroup(
            woTrMark('Show'),
            const WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[WoRibbonCheck('view.always_show_toolbar'), WoRibbonCheck('view.left_panel')],
              <WoRibbonItem>[WoRibbonCheck('view.status_bar'), WoRibbonCheck('view.right_panel')],
              <WoRibbonItem>[WoRibbonCheck('view.rulers'), WoRibbonCheck('view.margin_marks')],
            ], columns: true),
            icon: 'view.navigation'),
        WoRibbonGroup(woTrMark('AI agents'), const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('view.agent_panel')])),
      ]),

      // ----------------------------------------------------- Header & footer
      // shown while the caret is in a header or footer
      WoRibbonTab(woTrMark('Header & footer'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Header & footer'),
            WoRibbonButtons(<WoRibbonButton>[
              _headerFooterButton(),
              _pageNumberButton(inside: true),
              const WoRibbonButton('header.page_count'),
            ])),
        WoRibbonGroup(
            woTrMark('Options'),
            const WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[WoRibbonCheck('header.first_page')],
              <WoRibbonItem>[WoRibbonCheck('header.even_pages')],
              <WoRibbonItem>[WoRibbonCheck('header.link_to_previous')],
            ]),
            icon: 'insert.header_footer'),
        WoRibbonGroup(
            woTrMark('Position'),
            WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[
                WoRibbonSpin('header.header_distance',
                    valueCm: () => woTwipsToCm(state.headerDistance),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
              ],
              <WoRibbonItem>[
                WoRibbonSpin('header.footer_distance',
                    valueCm: () => woTwipsToCm(state.footerDistance),
                    toParams: (double cm) => <String, Object?>{'twips': woCmToTwips(cm)}),
              ],
            ]),
            icon: 'layout.space_before'),
        WoRibbonGroup(woTrMark('Close'), const WoRibbonButtons(<WoRibbonButton>[WoRibbonButton('header.close')])),
      ], isShown: () => state.inHeaderFooter),

      // --------------------------------------------------------------- Table
      // shown while the caret is in a table
      WoRibbonTab(woTrMark('Table'), <WoRibbonGroup>[
        _clipboard(),
        WoRibbonGroup(
            woTrMark('Table styles'),
            WoRibbonGalleryBlock(<WoMenuEntry>[
              for (final String name in woBuiltInTableStyles)
                WoMenuEntry('table.style', label: name, params: <String, Object?>{'name': name}),
            ],
                selected: () => state.tableStyle,
                preview: (WoMenuEntry entry) => wxTablePreview(state.tableStyleSamples[entry.params['name']]),
                version: () => state.tableStyleSamples.isEmpty ? null : state.tableStyleSamples,
                columns: 7),
            icon: 'insert.table'),
        WoRibbonGroup(
            woTrMark('Table style options'),
            const WoRibbonControls(<List<WoRibbonItem>>[
              <WoRibbonItem>[
                WoRibbonCheck('table.header_row'),
                WoRibbonCheck('table.first_column'),
                WoRibbonCheck('table.repeat_header'),
              ],
              <WoRibbonItem>[WoRibbonCheck('table.total_row'), WoRibbonCheck('table.last_column')],
              <WoRibbonItem>[WoRibbonCheck('table.banded_rows'), WoRibbonCheck('table.banded_columns')],
            ], columns: true),
            icon: 'insert.table'),
        WoRibbonGroup(
            woTrMark('Rows & columns'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('table.insert_row_above'),
              WoRibbonButton('table.insert_row_below'),
              WoRibbonButton('table.insert_column_left'),
              WoRibbonButton('table.insert_column_right'),
              WoRibbonButton('table.delete', menu: <WoMenuEntry>[
                WoMenuEntry('table.delete_rows'),
                WoMenuEntry('table.delete_columns'),
                WoMenuEntry('table.delete'),
              ]),
            ])),
        WoRibbonGroup(
            woTrMark('Cells'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('table.select',
                  menu: _stringMenu('table.select', 'part', <(String, String)>[
                    ('cell', woTrMark('Cell')),
                    ('row', woTrMark('Row')),
                    ('column', woTrMark('Column')),
                    ('table', woTrMark('Table')),
                  ])),
              const WoRibbonButton('table.merge_cells'),
              const WoRibbonButton('table.split_cell_into'),
              const WoRibbonButton('table.distribute_columns'),
            ])),
        WoRibbonGroup(
            woTrMark('Alignment'),
            const WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('table.align_top'),
              WoRibbonButton('table.align_middle'),
              WoRibbonButton('table.align_bottom'),
            ], small: true),
            icon: 'table.align_middle'),
        WoRibbonGroup(
            woTrMark('Design'),
            WoRibbonButtons(<WoRibbonButton>[
              WoRibbonButton('table.shading',
                  menu: <WoMenuEntry>[
                    ..._colourMenu('table.shading', _lightColours, none: woTrMark('No colour')),
                    const WoMenuEntry.separator(),
                    ..._colourMenu('table.shading', _strongColours),
                  ],
                  mainParams: () => <String, Object?>{'colour': state.cellColour},
                  colour: () => state.cellColour),
              WoRibbonButton('table.borders',
                  menu: _stringMenu('table.borders', 'kind', <(String, String)>[
                    ('all', woTrMark('All borders')),
                    ('outside', woTrMark('Outside borders')),
                    ('inside', woTrMark('Inside borders')),
                    ('none', woTrMark('No border')),
                    ('top', woTrMark('Top border')),
                    ('bottom', woTrMark('Bottom border')),
                    ('left', woTrMark('Left border')),
                    ('right', woTrMark('Right border')),
                  ])),
            ], small: true),
            icon: 'paragraph.borders'),
      ], isShown: () => state.inTable),
    ];
