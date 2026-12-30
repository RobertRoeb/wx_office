# Shared by the packaging scripts for macOS and Linux; sourced, not run.
#
# Sets ROOT, APP (apps/office), VERSION, BUILD and OUT (the folder for the
# packages), and handles the options:
#   --no-build   package the last release build
set -eu

APP=$ROOT/apps/office
OUT=$APP/build/packages
# "version: 1.2.3+4" in pubspec.yaml
VERSION=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$APP/pubspec.yaml")
BUILD=$(sed -n 's/^version: *[^+]*+\([0-9]*\).*/\1/p' "$APP/pubspec.yaml")
BUILD=${BUILD:-1}

die() {
  echo "$*" >&2
  exit 1
}

need() {
  command -v "$1" >/dev/null || die "$1 is missing${2:+ ($2)}"
}

RUN_BUILD=yes
for option in "$@"; do
  case "$option" in
    --no-build) RUN_BUILD=no ;;
    *) die "Unknown option $option" ;;
  esac
done

# Builds the app with wxDart Native: flutter_build macos|linux. The port that
# was chosen before is chosen again afterwards.
flutter_build() {
  [ $RUN_BUILD = yes ] || return 0
  OVERRIDES=$(cat "$APP/pubspec_overrides.yaml" 2>/dev/null || true)
  case "$OVERRIDES" in
    *ports/native* | *wx_dart_port/build/native*) PORT_BEFORE="native" ;;
    *ports/flutter*) PORT_BEFORE="flutter" ;;
    *wx_dart_port/native*) PORT_BEFORE="native --pub" ;;
    *wx_dart_port/web*) PORT_BEFORE="web --pub" ;;
    *'wx_dart: '[0-9^]*) PORT_BEFORE="flutter --pub" ;;
    *) PORT_BEFORE="web" ;;
  esac
  trap restore_port EXIT
  (cd "$APP" && dart tool/port.dart native && flutter build "$1" --release)
}

# Copies the program for AI agents to $1: helper_mcp/, compiled now, or the one
# that WXOFFICE_MCP names.
add_mcp() {
  MCP=${WXOFFICE_MCP:-}
  if [ -z "$MCP" ]; then
    need dart
    MCP=$ROOT/helper_mcp/build/wxoffice-mcp
    mkdir -p "$ROOT/helper_mcp/build"
    (cd "$ROOT/helper_mcp" && dart pub get >/dev/null && dart compile exe bin/wxoffice_mcp.dart -o "$MCP" >/dev/null)
  fi
  [ -f "$MCP" ] || die "No program for AI agents $MCP"
  cp "$MCP" "$1"
  chmod 755 "$1"
}

restore_port() {
  # not quoted: the port and perhaps --pub
  [ "$PORT_BEFORE" = native ] || (cd "$APP" && dart tool/port.dart $PORT_BEFORE >/dev/null) || true
}
