#!/bin/bash
# Build clocheos-archive-keyring: the repo's public key in /usr/share/keyrings
# and a deb822 source that trusts it only for the ClocheOS repo (Signed-By),
# never system-wide. An apt rule keeps ClocheOS packages out of "apt
# autoremove". Also build dusk-archive-keyring, the package's old name,
# as an empty transitional package: it pulls in clocheos-archive-keyring and
# removes its own apt source, so apt never sees two sources for one repo.
# One pair of debs per suite, since the source names the suite; the version
# ends in the Ubuntu release, so upgrading to a newer release sorts higher.
# Usage: build.sh [CODENAME]   (default stonking)
# Prints the paths of the built debs.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
key=$here/clocheos-archive-keyring.gpg
[[ -s $key ]] || { echo "no $key: run scripts/set-key.sh first" >&2; exit 1; }
codename=${1:-stonking}
case $codename in
	resolute) release=26.04 ;;
	stonking) release=26.10 ;;
	*) echo "unknown suite: $codename" >&2; exit 2 ;;
esac
base=$(<"$here/VERSION")
version=$base+$release
pkg=clocheos-archive-keyring
old=dusk-archive-keyring
# The first keyring version under the new name. Older dusk-archive-keyring
# debs ship /etc/apt/sources.list.d/dusk.sources; leave this at 2026.12.17
# when VERSION moves on.
renamed=2026.12.17
maintainer='phlthydelphya <291215135+phlthydelphya@users.noreply.github.com>'

mkdir -p "$here/out"
# Reproducible: the same VERSION always gives the same bytes
epoch=$(date -u -d "$(tr . - <"$here/VERSION")" +%s)
build() { # ROOT NAME
	local deb=$here/out/${2}_${version}_all.deb
	rm -f "$deb"
	find "$1" -exec touch -h -d "@$epoch" {} +
	SOURCE_DATE_EPOCH=$epoch dpkg-deb --root-owner-group -Zxz --build "$1" "$deb" >/dev/null
	echo "$deb"
}

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT

# clocheos-archive-keyring
install -D -m 0644 "$key" "$root/$pkg/usr/share/keyrings/$pkg.gpg"
install -d "$root/$pkg/etc/apt/sources.list.d"
sed "s/^Suites: .*/Suites: $codename/" "$here/clocheos.sources" >"$root/$pkg/etc/apt/sources.list.d/clocheos.sources"
chmod 0644 "$root/$pkg/etc/apt/sources.list.d/clocheos.sources"
install -D -m 0644 "$here/01clocheos" "$root/$pkg/etc/apt/apt.conf.d/01clocheos"
install -D -m 0644 "$here/../LICENSE" "$root/$pkg/usr/share/doc/$pkg/copyright"
install -d "$root/$pkg/DEBIAN"
printf '%s\n' /etc/apt/apt.conf.d/01clocheos /etc/apt/sources.list.d/clocheos.sources >"$root/$pkg/DEBIAN/conffiles"
# Breaks makes apt upgrade the old package in the same run, so its source is
# gone before apt reads the sources again.
cat >"$root/$pkg/DEBIAN/control" <<CONTROL
Package: $pkg
Version: $version
Architecture: all
Multi-Arch: foreign
Section: misc
Priority: optional
Maintainer: $maintainer
Breaks: $old (<< $renamed)
Description: GnuPG key and apt source for the ClocheOS package repository
 Installs the public key that signs the ClocheOS apt repository and an apt
 source that trusts that key for the ClocheOS repository only. An apt rule
 keeps "apt autoremove" from removing ClocheOS packages.
CONTROL
build "$root/$pkg" "$pkg"

# dusk-archive-keyring, transitional
install -D -m 0644 "$here/../LICENSE" "$root/$old/usr/share/doc/$old/copyright"
install -d "$root/$old/DEBIAN"
for script in preinst postinst postrm; do
	cat >"$root/$old/DEBIAN/$script" <<SCRIPT
#!/bin/sh
set -e
dpkg-maintscript-helper rm_conffile /etc/apt/sources.list.d/dusk.sources $renamed~ -- "\$@"
SCRIPT
	chmod 0755 "$root/$old/DEBIAN/$script"
done
cat >"$root/$old/DEBIAN/control" <<CONTROL
Package: $old
Version: $version
Architecture: all
Multi-Arch: foreign
Section: oldlibs
Priority: optional
Maintainer: $maintainer
Depends: $pkg (>= $version)
Description: transitional package for clocheos-archive-keyring
 This package now installs clocheos-archive-keyring and removes its own apt
 source. It can be removed once that is installed.
CONTROL
build "$root/$old" "$old"
