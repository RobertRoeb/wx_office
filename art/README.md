# Icons of wxoffice

One SVG file per group; each icon is a `<symbol>` with an `id` and a
`viewBox` of `0 0 16 16` (small icons: toolbars, quick access, status bar)
or `0 0 32 32` (large icons: button bars, backstage). The icon is called
`<file>.<id>`, e.g. `font.bold`.

Conventions, so that icons are sharp at 100 % and 200 %:

- Lines are 1 unit wide and lie on half units (`x.5`); the generator wraps every
  symbol in `<g fill="none" stroke="currentColor" stroke-width="1">`, so
  only deviations need attributes.
- `currentColor` is replaced by the foreground colour of the theme (light/dark).
- `#3d7dca` is the accent colour.
- `#ff00ff` marks the colour bar of colour buttons (font colour, highlight,
  shading, page colour) and is replaced by the current colour.
- No `<text>`: wxDart Native renders SVG with NanoSVG, which has no text.

After changing an icon run `dart run tool/gen_icons.dart` in `packages/wo_shell/`; it
writes `packages/wo_shell/lib/src/art/icons.g.dart`.
