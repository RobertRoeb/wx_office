#!/bin/sh
# Makes the installer package of WxOffice for macOS:
#   apps/office/build/packages/wxoffice-<version>-macos-<arch>.pkg
#
# Usage: packaging/macos/build_pkg.sh [--no-build]
#
# Environment (all optional):
#   WXDART_LIB      the bridge library, default ../wx_bridge/libwxdart.dylib
#                   next to this repository
#   WXOFFICE_MCP    the program for AI agents, default helper/build/wxoffice-mcp
#                   (see helper/README.md); without it agents cannot connect
#   SIGN_APP        "Developer ID Application: …" to sign the app
#   SIGN_PKG        "Developer ID Installer: …" to sign the package
#   NOTARY_PROFILE  a profile of "xcrun notarytool store-credentials": the
#                   package is notarized (needs both signatures)
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/packaging/common.sh"

LIB=${WXDART_LIB:-$ROOT/../wx_bridge/libwxdart.dylib}
[ -f "$LIB" ] || die "No bridge library $LIB (set WXDART_LIB, see wx_dart_port/README.md)"
if [ -n "${NOTARY_PROFILE:-}" ] && { [ -z "${SIGN_APP:-}" ] || [ -z "${SIGN_PKG:-}" ]; }; then
  die "NOTARY_PROFILE needs SIGN_APP and SIGN_PKG"
fi

flutter_build macos
BUILT=$APP/build/macos/Build/Products/Release/wxoffice.app
[ -d "$BUILT" ] || die "No release build $BUILT"

WORK=$APP/build/pkg
rm -rf "$WORK"
mkdir -p "$WORK/root/Applications" "$WORK/resources" "$OUT"
BUNDLE=$WORK/root/Applications/WxOffice.app
ditto "$BUILT" "$BUNDLE"
FRAMEWORKS=$BUNDLE/Contents/Frameworks
cp "$LIB" "$FRAMEWORKS/libwxdart.dylib"
chmod 755 "$FRAMEWORKS/libwxdart.dylib"

MCP=${WXOFFICE_MCP:-$ROOT/helper/build/wxoffice-mcp}
if [ -f "$MCP" ]; then
  cp "$MCP" "$BUNDLE/Contents/MacOS/wxoffice-mcp"
  chmod 755 "$BUNDLE/Contents/MacOS/wxoffice-mcp"
else
  echo "Without the program for AI agents: no $MCP (see helper/README.md)"
fi

# Libraries that only this Mac has (MacPorts, Homebrew) go into the app; those
# of the system are in /usr/lib and /System.
bundle_libraries() {
  otool -L "$1" | sed 1d | awk '{print $1}' | while read -r library; do
    case "$library" in
      /usr/lib/* | /System/* | @*) continue ;;
      /*) ;;
      *) continue ;; # the name of the library itself
    esac
    name=$(basename "$library")
    if [ "$name" != "$(basename "$1")" ]; then
      install_name_tool -change "$library" "@loader_path/$name" "$1" 2>/dev/null
    fi
    if [ ! -f "$FRAMEWORKS/$name" ]; then
      echo "Library in the app: $library"
      cp -L "$library" "$FRAMEWORKS/$name"
      chmod 755 "$FRAMEWORKS/$name"
      install_name_tool -id "@loader_path/$name" "$FRAMEWORKS/$name" 2>/dev/null
      bundle_libraries "$FRAMEWORKS/$name"
    fi
  done
}
bundle_libraries "$FRAMEWORKS/libwxdart.dylib"
for library in "$FRAMEWORKS"/*.dylib; do
  if otool -L "$library" | sed 1d | grep -qE '^[[:space:]]/(opt|usr/local|Users)/'; then
    die "$library still needs a library of this Mac: $(otool -L "$library")"
  fi
done

# The app runs where all of its libraries run.
ARCHS=$(lipo -archs "$FRAMEWORKS/libwxdart.dylib")
MIN_OS=$(for file in "$FRAMEWORKS"/*.dylib "$BUNDLE/Contents/MacOS/wxoffice"; do
  vtool -show-build "$file" | awk '/minos/ {print $2}'
done | sort -t . -k1,1n -k2,2n | tail -1)
plutil -replace LSMinimumSystemVersion -string "$MIN_OS" "$BUNDLE/Contents/Info.plist"

# Signing, from the inside to the outside. Without a certificate an ad hoc
# signature: Apple silicon runs nothing unsigned.
sign() {
  if [ -n "${SIGN_APP:-}" ]; then
    codesign --force --timestamp --options runtime --sign "$SIGN_APP" "$@"
  else
    codesign --force --sign - "$@"
  fi
}
for library in "$FRAMEWORKS"/*.dylib "$FRAMEWORKS"/*.framework; do
  sign "$library"
done
if [ -f "$BUNDLE/Contents/MacOS/wxoffice-mcp" ]; then sign "$BUNDLE/Contents/MacOS/wxoffice-mcp"; fi
sign --entitlements "$APP/macos/Runner/Release.entitlements" "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"

# Always into /Applications: otherwise the installer updates any copy of the
# app that it finds, e.g. that in the build folder.
pkgbuild --analyze --root "$WORK/root" "$WORK/components.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$WORK/components.plist"
pkgbuild --root "$WORK/root" --component-plist "$WORK/components.plist" \
  --identifier de.wxdart.wxoffice.pkg --version "$VERSION.$BUILD" --install-location / \
  "$WORK/wxoffice.pkg" >/dev/null

cp "$ROOT/LICENSE" "$WORK/resources/LICENSE.txt"
cat >"$WORK/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>WxOffice $VERSION</title>
  <license file="LICENSE.txt"/>
  <options customize="never" require-scripts="false" hostArchitectures="$(echo "$ARCHS" | tr ' ' ',')"/>
  <volume-check><allowed-os-versions><os-version min="$MIN_OS"/></allowed-os-versions></volume-check>
  <domains enable_localSystem="true"/>
  <choices-outline><line choice="default"/></choices-outline>
  <choice id="default" title="WxOffice"><pkg-ref id="de.wxdart.wxoffice.pkg"/></choice>
  <pkg-ref id="de.wxdart.wxoffice.pkg" version="$VERSION.$BUILD">wxoffice.pkg</pkg-ref>
</installer-gui-script>
XML
PACKAGE=$OUT/wxoffice-$VERSION-macos-$(echo "$ARCHS" | tr ' ' '-').pkg
rm -f "$PACKAGE"
productbuild --distribution "$WORK/distribution.xml" --package-path "$WORK" --resources "$WORK/resources" \
  ${SIGN_PKG:+--sign "$SIGN_PKG"} "$PACKAGE" >/dev/null

if [ -n "${NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$PACKAGE" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$PACKAGE"
fi
rm -rf "$WORK"
echo "Done: $PACKAGE (macOS $MIN_OS or later, $ARCHS)"
[ -n "${SIGN_PKG:-}" ] || echo "Not signed: see packaging/README.md for how to open it on another Mac"
