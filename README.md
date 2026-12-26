# apt

The ClocheOS apt repository: signed packages for ClocheOS, served from
GitHub Pages at https://clocheos.github.io/apt/ (source:
https://github.com/clocheos/apt).

- `conf/` holds the reprepro configuration (suites `stonking` for Ubuntu 26.10 and `resolute` for 26.04, component `main`, amd64; arch-all debs go into amd64).
- `publish.sh` adds the newest debs from `~/clocheos-desktop/packaging/dist` and
  the keyring debs. It then exports a signed tree into `public/`.
- `public/` is a worktree of the `gh-pages` branch. Each publish replaces it with
  one parentless commit, so old debs never pile up in history.
- `site/index.html` is the landing page template; `publish.sh` fills in the suite,
  the key fingerprint and the package list.
- `db/` is reprepro's state. It is not in git, so back it up.
- `keyring/` builds `clocheos-archive-keyring`. The package installs the public
  key in `/usr/share/keyrings/` and `/etc/apt/sources.list.d/clocheos.sources`
  with `Signed-By:`, so the key is trusted for this repo only. It also builds the
  package's old name as an empty transitional package (see Renamed packages).
  Its apt rule, `01clocheos`, keeps `apt autoremove` from removing ClocheOS
  packages.

## Setup

1. `sudo scripts/install-deps.sh` installs reprepro.
2. Create the signing key. It asks for a passphrase:
   `gpg --quick-gen-key "ClocheOS Archive Signing Key" ed25519 sign 2y`
   Back up the secret key offline. Never commit it.
3. `scripts/set-key.sh FINGERPRINT`

## Publish

    ./publish.sh
    git -C public push -f origin gh-pages
    git -C public push -f dusk-apt gh-pages

The second push keeps the old address (remote `dusk-apt`) serving the same
signed tree. Systems installed before the move still read it; keyring
2026.12.14 and later moves their apt source to the new address on their next
upgrade. Keep pushing there until those systems have upgraded.

The suites share one pool, so a package built for a second suite needs its own
version. Build the 26.04 debs in an Ubuntu 26.04 container with
`CLOCHEOS_VERSION_SUFFIX=~26.04` (`~/clocheos-desktop/packaging/build-debs.sh`), then:

    ./publish.sh --suite resolute --dist DIR --deb FILE...

Bump `keyring/VERSION` when the key, `clocheos.sources` or `01clocheos` changes.

`protection/` builds `clocheos-protection`, which `publish.sh` adds to every
suite: Warden Hub with Rescue Hub (`linuxre`). Rescue Hub ships only through it.
Bump `protection/VERSION` when its dependencies or description change.

## Adding the repo by hand

    sudo curl -fsSLo /usr/share/keyrings/clocheos-archive-keyring.gpg \
        https://clocheos.github.io/apt/clocheos-archive-keyring.gpg
    sudo curl -fsSLo /etc/apt/sources.list.d/clocheos.sources \
        https://raw.githubusercontent.com/clocheos/apt/main/keyring/clocheos.sources
    sudo sed -i "s/^Suites: .*/Suites: $(. /etc/os-release; echo "$VERSION_CODENAME")/" \
        /etc/apt/sources.list.d/clocheos.sources

Then install `clocheos-archive-keyring`. From then on apt keeps the key and the
source up to date.

## Renamed packages

Every package that started with `dusk-` now starts with `clocheos-`, the
keyring included. For one release the old names stay in the repository as
empty transitional packages: each depends on its new name, and each new
package `Breaks` and `Replaces` the old one, so `apt upgrade` or AppHub moves
an installed system over in one run. `apt-get upgrade` holds the old names
back, because it never installs new packages; `apt-get dist-upgrade` takes
them.

`dusk-archive-keyring` also removes its `dusk.sources`, so apt never reads two
sources for this repository with different `Signed-By` keys.

`conf/override` publishes the old names in section `gnome`, whatever the deb
says. In `oldlibs`, apt moves the "installed by hand" mark from the old name to
the new one as soon as it plans the upgrade. When AppHub updates a single
package, PackageKit saves those marks without installing the new names, and the
next `apt autoremove` removes the old packages: the session, the boot splash
and the archive key among them.

Still to do once installed systems have moved over:

- Stop building the transitional packages and remove them with
  `reprepro remove SUITE PACKAGE`, along with the older leftovers
  (`dusk-loupe`, `dusk-showtime`, `dusk-staq`).
- Change `Origin` and `Label` in `conf/distributions`. apt refuses a repository
  whose Origin or Label changed until each machine accepts the change once
  (`sudo apt update` and answering yes, or
  `sudo apt-get update --allow-releaseinfo-change`), and AppHub's update check
  fails until then.
- Stop pushing to the `dusk-apt` remote.
