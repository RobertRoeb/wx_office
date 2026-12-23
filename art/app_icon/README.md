# Icon of wxoffice

Two proposals in the style of the welcome picture (`welcome_picture.dart` in
wo_shell); `quill_scroll` is in use:

- `quill_scroll.svg` — a quill writes on parchment
- `quill_w.svg` — a W whose last stroke is a quill

After a change, or to take the other one, run in `apps/office/` (needs Google
Chrome):

```sh
dart tool/app_icons.dart quill_scroll                 # writes the icons of all platforms
dart tool/app_icons.dart quill_scroll --out /tmp/x    # only some sizes, to look at them
```

The drawings are 100 x 100 with the groups `back` (background) and `art`
(what must not be cut off). Up to 32 pixels, elements of the class `small`
are shown in place of those of the class `large`.

The tool also writes `packages/wo_shell/lib/src/art/app_icon.g.dart`, the icon
of the windows in wxDart Native (`woSetAppIcon()`). Its SVG reader knows no
styles and clip paths: whatever a drawing needs must work without them.
