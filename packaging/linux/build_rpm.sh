#!/bin/sh
# Makes the package for Fedora, openSUSE, …:
#   apps/office/build/packages/wxoffice-<version>-<build>.<arch>.rpm
#
# Usage: packaging/linux/build_rpm.sh [--no-build]
#
# Needs rpmbuild (package rpm-build, on Debian and Ubuntu rpm). WXDART_LIB
# names the bridge library, default ../wx_bridge/libwxdart.so next to this
# repository.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
. "$ROOT/packaging/linux/tree.sh"
need rpmbuild "package rpm-build"

WORK=$APP/build/rpm
rm -rf "$WORK"
make_tree "$WORK/tree"

# rpmbuild finds the libraries the program needs itself. Those in the package
# are not to be asked for, nor offered to others.
cat >"$WORK/wxoffice.spec" <<SPEC
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
%global __requires_exclude ^lib(wxdart|app|flutter_linux_gtk).*\$
%global __provides_exclude_from ^/usr/lib/wxoffice/.*\$

Name: wxoffice
Version: $VERSION
Release: $BUILD
Summary: $SUMMARY
License: EUPL-1.2 AND LGPL-2.0-or-later WITH WxWindows-exception-3.1
URL: $HOMEPAGE

%description
$DESCRIPTION

%install
mkdir -p "%{buildroot}"
cp -a "$WORK/tree/." "%{buildroot}/"

%files
%defattr(-,root,root,-)
/usr/bin/wxoffice
/usr/lib/wxoffice
/usr/share/applications/de.wxdart.wxoffice.desktop
/usr/share/icons/hicolor/scalable/apps/de.wxdart.wxoffice.svg
%dir /usr/share/doc/wxoffice
%license /usr/share/doc/wxoffice/copyright
SPEC
rpmbuild -bb --quiet --define "_topdir $WORK/build" --define "_rpmdir $WORK/out" "$WORK/wxoffice.spec"
PACKAGE=$(ls "$WORK"/out/*/*.rpm)
mv "$PACKAGE" "$OUT/"
rm -rf "$WORK"
echo "Done: $OUT/$(basename "$PACKAGE")"
