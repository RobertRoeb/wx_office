# Shared by build_deb.sh and build_rpm.sh; sourced, not run.
#
# Builds the app and puts the files as they are installed into $TREE:
#   /usr/lib/wxoffice   the program
#   /usr/bin/wxoffice   starts it
#   /usr/share/…        menu entry, icon, licence
. "$ROOT/packaging/common.sh"
[ "$(uname -s)" = Linux ] || die "Run this on Linux"

LIB=${WXDART_LIB:-$ROOT/../wx_bridge/libwxdart.so}
[ -f "$LIB" ] || die "No bridge library $LIB (set WXDART_LIB, see wx_dart_port/README.md)"
# A package can only ask for libraries of the distribution.
FOREIGN=$(ldd "$LIB" | awk '/not found/ {print $1} $2 == "=>" && $3 ~ /^\// && $3 !~ /^\/(usr\/)?lib/ {print $3}')
[ -z "$FOREIGN" ] || die "$LIB needs libraries that are not from the distribution:
$FOREIGN
Build it with the static libraries of wxWidgets (configure --disable-shared)."

SUMMARY="Word processor for .docx documents"
DESCRIPTION="WxOffice writes and edits .docx documents and draws pictures. It is written in Dart with wxDart and uses the controls of the desktop."
HOMEPAGE=https://wxdesigner-software.com

make_tree() {
  flutter_build linux
  BUNDLE=$(ls -d "$APP"/build/linux/*/release/bundle 2>/dev/null | head -1)
  [ -n "$BUNDLE" ] || die "No release build in $APP/build/linux"
  TREE=$1
  rm -rf "$TREE"
  mkdir -p "$OUT" "$TREE/usr/bin" "$TREE/usr/lib/wxoffice" "$TREE/usr/share/applications" \
    "$TREE/usr/share/icons/hicolor/scalable/apps" "$TREE/usr/share/doc/wxoffice"
  cp -R "$BUNDLE/." "$TREE/usr/lib/wxoffice/"
  cp "$LIB" "$TREE/usr/lib/wxoffice/libwxdart.so"
  # the program for AI agents, see helper/README.md
  MCP=${WXOFFICE_MCP:-$ROOT/helper/build/wxoffice-mcp}
  if [ -f "$MCP" ]; then
    cp "$MCP" "$TREE/usr/lib/wxoffice/wxoffice-mcp"
    chmod 755 "$TREE/usr/lib/wxoffice/wxoffice-mcp"
  else
    echo "Without the program for AI agents: no $MCP (see helper/README.md)"
  fi
  # wxDart Native opens ./libwxdart.so
  cat >"$TREE/usr/bin/wxoffice" <<'SH'
#!/bin/sh
cd /usr/lib/wxoffice && exec ./wxoffice "$@"
SH
  # The name is the application id: the desktop finds the icon of a window by it.
  cat >"$TREE/usr/share/applications/de.wxdart.wxoffice.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=WxOffice
GenericName=Word Processor
GenericName[de]=Textverarbeitung
Comment=Write and edit .docx documents
Comment[de]=Dokumente im Format .docx schreiben und bearbeiten
Exec=wxoffice
Icon=de.wxdart.wxoffice
Terminal=false
Categories=Office;WordProcessor;
StartupWMClass=de.wxdart.wxoffice
DESKTOP
  cp "$ROOT/art/app_icon/quill_scroll.svg" \
    "$TREE/usr/share/icons/hicolor/scalable/apps/de.wxdart.wxoffice.svg"
  cp "$ROOT/LICENSE" "$TREE/usr/share/doc/wxoffice/copyright"
  find "$TREE" -type d -exec chmod 755 {} +
  find "$TREE" -type f -exec chmod 644 {} +
  chmod 755 "$TREE/usr/bin/wxoffice" "$TREE/usr/lib/wxoffice/wxoffice"
}
