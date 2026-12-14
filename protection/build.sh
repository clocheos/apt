#!/bin/bash
# Build clocheos-protection: the metapackage that is ClocheOS's protection,
# Warden Hub with Rescue Hub. Rescue Hub (the linuxre package) comes only
# through it, never on its own. Warden Hub's packages come from the Warden Hub
# repository, linuxre from this one, so a ClocheOS system subscribes to both
# (~/Projects/AppHub/RELEASES.md).
# One deb serves every suite: it holds no files that differ by release, and
# the same VERSION always gives the same bytes.
# Usage: build.sh
# Prints the path of the built deb.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
version=$(<"$here/VERSION")
pkg=clocheos-protection

root=$(mktemp -d)
chmod 0755 "$root"
trap 'rm -rf "$root"' EXIT
install -D -m 0644 "$here/../LICENSE" "$root/usr/share/doc/$pkg/copyright"
install -d "$root/DEBIAN"
cat >"$root/DEBIAN/control" <<CONTROL
Package: $pkg
Version: $version
Architecture: all
Section: metapackages
Priority: optional
Maintainer: phlthydelphya <291215135+phlthydelphya@users.noreply.github.com>
Depends: wardenhub, security-hub, security-hub-firewall-mechanism, linuxre
Description: ClocheOS protection: Warden Hub with Rescue Hub
 Installs Warden Hub (live antivirus and Security Hub, its window) and
 Rescue Hub, which keeps checkpoints of the system to go back to if an
 update goes wrong. Rescue Hub works on a Btrfs root in subvolume @, the
 layout the ClocheOS installer makes.
CONTROL

mkdir -p "$here/out"
deb=$here/out/${pkg}_${version}_all.deb
rm -f "$deb"
epoch=$(date -u -d "$(tr . - <"$here/VERSION")" +%s)
find "$root" -exec touch -h -d "@$epoch" {} +
SOURCE_DATE_EPOCH=$epoch dpkg-deb --root-owner-group -Zxz --build "$root" "$deb" >/dev/null
echo "$deb"
