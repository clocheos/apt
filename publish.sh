#!/bin/bash
# Add the newest desktop debs, the keyring deb and clocheos-protection to the repo, export a
# signed tree into public/ and commit it as the single gh-pages commit.
# Pushing is a separate, manual step: git -C public push -f origin gh-pages
# Usage: publish.sh [--dist DIR] [--deb FILE]... [--suite CODENAME]
#   --dist DIR         directory of desktop debs (default ~/clocheos-desktop/packaging/dist)
#   --deb FILE         one more deb built outside clocheos-desktop (e.g. shdefender,
#                      libyara-x-capi1, security-hub); repeatable
#   --suite CODENAME   distribution to publish into (default stonking)
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
dist=$HOME/clocheos-desktop/packaging/dist
codename=stonking
extra=()
while (($#)); do
	case $1 in
		--dist) dist=$2; shift 2 ;;
		--deb) [[ -f $2 ]] || { echo "no such deb: $2" >&2; exit 1; }; extra+=("$(realpath "$2")"); shift 2 ;;
		--suite) codename=$2; shift 2 ;;
		-h|--help) sed -n '2,10p' "$0"; exit 0 ;;
		*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
done

command -v reprepro >/dev/null || { echo "missing reprepro: sudo $here/scripts/install-deps.sh" >&2; exit 1; }
grep -Eq '^SignWith: [0-9A-F]{40}$' "$here/conf/distributions" \
	|| { echo "no signing key: run scripts/set-key.sh FINGERPRINT" >&2; exit 1; }

# public/ is a worktree of the orphan gh-pages branch
if [[ ! -e $here/public/.git ]]; then
	git -C "$here" worktree add --orphan -b gh-pages "$here/public"
fi

mapfile -t debs < <("$here/scripts/latest-debs.sh" "$dist")
((${#debs[@]})) || { echo "no debs in $dist" >&2; exit 1; }
mapfile -t keyring < <(bash "$here/keyring/build.sh" "$codename")
debs+=("${extra[@]}" "${keyring[@]}" "$(bash "$here/protection/build.sh")")

for deb in "${debs[@]}"; do
	# An already published version is skipped, a newer one replaces it.
	# Skip it before reprepro sees it: a rebuild of the same version with
	# other bytes (an older non-reproducible keyring deb) is an error there.
	pkg=$(dpkg-deb -f "$deb" Package)
	ver=$(dpkg-deb -f "$deb" Version)
	# shellcheck disable=SC2016  # reprepro's own ${version} format
	if [[ $(reprepro -b "$here" --list-format '${version}' list "$codename" "$pkg") == "$ver" ]]; then
		echo "already published: $pkg $ver"
		continue
	fi
	reprepro -b "$here" includedeb "$codename" "$deb"
done
# conf/override applies when a deb is added; this covers the ones added before it
reprepro -b "$here" reoverride "$codename"
reprepro -b "$here" deleteunreferenced
reprepro -b "$here" export "$codename"

# Bootstrap key for people adding the repo by hand
install -m 0644 "$here/keyring/clocheos-archive-keyring.gpg" "$here/public/clocheos-archive-keyring.gpg"
install -m 0644 "$here/keyring/clocheos-archive-keyring.asc" "$here/public/clocheos-archive-keyring.asc"
: >"$here/public/.nojekyll"

# Landing page: the template with this suite's package list
fpr=$(gpg --show-keys --with-colons "$here/keyring/clocheos-archive-keyring.gpg" | awk -F: '$1 == "fpr" { print $10; exit }')
# Every suite, whichever one this run published
mapfile -t suites < <(awk '$1 == "Codename:" { print $2 }' "$here/conf/distributions")
suite_list=$(printf '%s, ' "${suites[@]}")
rows=
for suite in "${suites[@]}"; do
	# shellcheck disable=SC2016  # reprepro's own ${package}/${version} format
	rows+=$(reprepro -b "$here" --list-format '<tr><td>${package}</td><td>${version}</td><td>'"$suite"'</td></tr>\n' list "$suite" | sort -u)$'\n'
done
SUITE=${suite_list%, } FPR=$fpr ROWS=$rows DATE=$(date -u +%Y-%m-%d) python3 -I -c '
import os, sys
page = open(sys.argv[1]).read()
for key in ("SUITE", "FPR", "ROWS", "DATE"):
    page = page.replace("@" + key + "@", os.environ[key])
open(sys.argv[2], "w").write(page)
' "$here/site/index.html" "$here/public/index.html"

# One parentless commit per publish, so old debs never pile up in history
git -C "$here/public" add -A
tree=$(git -C "$here/public" write-tree)
commit=$(git -C "$here/public" commit-tree "$tree" -m "Publish $(date -u +%Y-%m-%dT%H:%MZ)")
git -C "$here/public" reset -q --soft "$commit"
echo "published $(git -C "$here/public" rev-parse --short HEAD) on gh-pages (not pushed)"
reprepro -b "$here" list "$codename"
