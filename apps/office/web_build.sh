#!/bin/sh
# Builds wxoffice for wxDart Web into build/html.
# Usage: ./web_build.sh [-O0|-O1|-O2|-O3|-O4] [-Dname=value ...]   (default -O2)
# e.g. ./web_build.sh -O2 -DWXOFFICE_WINDOWS=single
set -e
cd "$(dirname "$0")"
# the package that contains wxDart Web: wx_dart_web (wx_dart_port/web) or
# wx_dart itself (wx_dart/ports/web), as resolved by "flutter pub get"
package_root() {
  sed -n "/\"name\": \"$1\"/{n;s/.*\"rootUri\": \"\([^\"]*\)\".*/\1/p;}" .dart_tool/package_config.json
}
WXDART=$(package_root wx_dart_web)
[ -n "$WXDART" ] || WXDART=$(package_root wx_dart)
WXDART=$(echo "$WXDART" | sed 's/%20/ /g')
case "$WXDART" in
  file:///[A-Za-z]:/*) WXDART=${WXDART#file:///} ;;   # Windows (Git Bash)
  file://*) WXDART=${WXDART#file://} ;;
  *) WXDART=.dart_tool/$WXDART ;;   # relative to package_config.json
esac
if [ ! -f "$WXDART/lib/web/wx_bridge/wxc.js" ]; then
  echo "wxDart Web not found in $WXDART: choose the Web port and run flutter pub get" >&2
  exit 1
fi
OPT=${1:--O2}
[ $# -gt 0 ] && shift
mkdir -p build/html
# a version in the URLs of the files, so that the browser does not use an
# older copy from its cache after a new build
VERSION=$(date +%s)
sed -E "s/(wxc\.css|wxc\.js|main\.dart\.js)\"/\1?v=$VERSION\"/g" web_html/index.html > build/html/index.html
cp web_html/*.png build/html/
cp "$WXDART/lib/web/wx_bridge/wxc.css" build/html/
cp "$WXDART/lib/web/wx_bridge/wxc.js" build/html/
# fonts and hyphenation patterns (WxStandardPaths.getResourcesDir() is
# "assets" in wxDart Web)
rm -rf build/html/assets
cp -R lib/assets build/html/assets
dart compile js $OPT "$@" -o build/html/main.dart.js lib/main.dart
echo "Done: build/html/index.html"
