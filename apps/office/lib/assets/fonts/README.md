# Bundled fonts

Free fonts with the same metrics (advance widths) as the Microsoft fonts
that most .docx files use, so that lines and pages break as in Word:

| Files | Replaces | Licence |
| ----- | -------- | ------- |
| `LiberationSans-*.ttf` | Arial (and Aptos, not metric compatible) | SIL Open Font License 1.1, `OFL.txt` |
| `LiberationSerif-*.ttf` | Times New Roman | SIL Open Font License 1.1, `OFL.txt` |
| `LiberationMono-*.ttf` | Courier New | SIL Open Font License 1.1, `OFL.txt` |
| `Carlito-*.ttf` | Calibri | SIL Open Font License 1.1, `OFL.txt` |
| `Caladea-*.ttf` | Cambria | Apache License 2.0, `Apache-2.0.txt` |

Each in Regular, Bold, Italic and BoldItalic. In addition:

| Files | Used for | Licence |
| ----- | -------- | ------- |
| `DejaVuSans.ttf`, `DejaVuSans-Bold.ttf` | symbols and letters that none of the fonts above has (⇒ ∈ ₽ ☐ ✓, Georgian, Armenian, …) | Bitstream Vera and Arev licences, `DejaVu-LICENSE.txt` |

All taken unchanged from
LibreOffice 24.8.4.2 (`LibreOffice.app/Contents/Resources/fonts/truetype`),
the same files from which `packages/wo_fonts` measured its metrics
(`tool/extract_metrics.dart`); when the fonts are updated, the metrics must
be extracted again from the same files.

The app loads a file when a document needs it (`WxFont.loadPrivateFont`,
see `lib/view/fonts.dart`).
