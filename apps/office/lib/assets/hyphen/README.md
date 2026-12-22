# Hyphenation patterns

These files exist twice: here (the originals) and as a copy in
`apps/office/lib/assets/hyphen`, which the app loads. It is a copy and not a symbolic
link because links cause trouble on Windows. After every change here, update
the copy (in `packages/wo_hyphen`):

```sh
cp data/* ../../apps/office/lib/assets/hyphen/
```

`dart test` in `packages/wo_hyphen` fails if the two differ.

Made by `tool/build_patterns.dart` from the files of hyph-utf8
(https://github.com/hyphenation/tex-hyphen, branch master, folder
`hyph-utf8/tex/generic/hyph-utf8/patterns/`, taken on 2026-12-19):
`tex/hyph-<id>.tex` for the licence header and the hyphen minimums,
`txt/hyph-<id>.pat.txt` and `txt/hyph-<id>.hyp.txt`.

| File | Language | Licence (from the header of the file) |
| --- | --- | --- |
| `hyph-de-1996.woh` | German, reformed spelling | MIT |
| `hyph-en-gb.woh` | English, British spelling | MIT |
| `hyph-en-us.woh` | English, American spelling | free copying and distribution with the notice kept |
| `hyph-fr.woh` | French | MIT |

Each file starts with the original header (authors, version, licence),
which has to stay with the patterns.
