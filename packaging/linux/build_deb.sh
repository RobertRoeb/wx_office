#!/bin/sh
# Makes the package for Debian, Ubuntu, Mint, …:
#   apps/office/build/packages/wxoffice_<version>-<build>_<arch>.deb
#
# Usage: packaging/linux/build_deb.sh [--no-build]
#
# Needs dpkg-dev. WXDART_LIB names the bridge library, default
# ../wx_bridge/libwxdart.so next to this repository.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/packaging/linux/tree.sh"
need dpkg-deb "package dpkg"
need dpkg-shlibdeps "package dpkg-dev"

WORK=$APP/build/deb
rm -rf "$WORK"
make_tree "$WORK/debian/wxoffice"
ARCH=$(dpkg --print-architecture)

# The packages that the program needs, from the libraries it is linked with.
# dpkg-shlibdeps wants a debian/control in the current folder.
printf 'Source: wxoffice\n\nPackage: wxoffice\nArchitecture: any\n' >"$WORK/debian/control"
PROGRAM=debian/wxoffice/usr/lib/wxoffice
DEPENDS=$(cd "$WORK" && dpkg-shlibdeps -O --ignore-missing-info -l"$PROGRAM" -l"$PROGRAM/lib" \
  "$PROGRAM/wxoffice" "$PROGRAM"/*.so "$PROGRAM"/lib/*.so | sed -n 's/^shlibs:Depends=//p')
[ -n "$DEPENDS" ] || die "dpkg-shlibdeps found no dependencies"

mkdir "$WORK/debian/wxoffice/DEBIAN"
cat >"$WORK/debian/wxoffice/DEBIAN/control" <<CONTROL
Package: wxoffice
Version: $VERSION-$BUILD
Architecture: $ARCH
Maintainer: ${MAINTAINER:-WxOffice <noreply@wxdesigner-software.com>}
Installed-Size: $(du -sk "$WORK/debian/wxoffice/usr" | cut -f1)
Depends: $DEPENDS
Section: editors
Priority: optional
Homepage: $HOMEPAGE
Description: $SUMMARY
 $DESCRIPTION
CONTROL
PACKAGE=$OUT/wxoffice_$VERSION-${BUILD}_$ARCH.deb
# xz: Debian before 12 cannot read the zstd that Ubuntu would take
dpkg-deb --root-owner-group -Zxz --build "$WORK/debian/wxoffice" "$PACKAGE"
rm -rf "$WORK"
echo "Done: $PACKAGE"
