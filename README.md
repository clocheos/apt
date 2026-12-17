# apt

The ClocheOS apt repository: signed packages for ClocheOS, served from
GitHub Pages at https://clocheos.github.io/apt/ (source:
https://github.com/clocheos/apt). Its package, key and apt source names still
use the old prefix, which installed systems depend on.

- `conf/` holds the reprepro configuration (suites `stonking` for Ubuntu 26.10 and `resolute` for 26.04, component `main`, amd64; arch-all debs go into amd64).
- `publish.sh` adds the newest debs from `~/dusk-theme/packaging/dist` and the
  `dusk-archive-keyring` deb. It then exports a signed tree into `public/`.
- `public/` is a worktree of the `gh-pages` branch. Each publish replaces it with
  one parentless commit, so old debs never pile up in history.
- `site/index.html` is the landing page template; `publish.sh` fills in the suite,
  the key fingerprint and the package list.
- `db/` is reprepro's state. It is not in git, so back it up.
- `keyring/` builds `dusk-archive-keyring`. The package installs the public key in
  `/usr/share/keyrings/` and `/etc/apt/sources.list.d/dusk.sources` with
  `Signed-By:`, so the key is trusted for this repo only.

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

The second push keeps the old address, https://phlthydelphya.github.io/dusk-apt/
(remote `dusk-apt`), serving the same signed tree. Systems installed before
the move still read it; dusk-archive-keyring 2026.12.14 moves their apt
source to the new address on their next upgrade. Keep pushing there until
those systems have upgraded.

The suites share one pool, so a package built for a second suite needs its own
version. Build the 26.04 debs in an Ubuntu 26.04 container with
`DUSK_VERSION_SUFFIX=~26.04` (`~/dusk-theme/packaging/build-debs.sh`), then:

    ./publish.sh --suite resolute --dist DIR --deb FILE...

Bump `keyring/VERSION` when the key or `dusk.sources` changes.

`protection/` builds `clocheos-protection`, which `publish.sh` adds to every
suite: Warden Hub with Rescue Hub (`linuxre`). Rescue Hub ships only through it.
Bump `protection/VERSION` when its dependencies or description change.

## Adding the repo by hand

    sudo curl -fsSLo /usr/share/keyrings/dusk-archive-keyring.gpg \
        https://clocheos.github.io/apt/dusk-archive-keyring.gpg
    sudo curl -fsSLo /etc/apt/sources.list.d/dusk.sources \
        https://raw.githubusercontent.com/clocheos/apt/main/keyring/dusk.sources
    sudo sed -i "s/^Suites: .*/Suites: $(. /etc/os-release; echo "$VERSION_CODENAME")/" \
        /etc/apt/sources.list.d/dusk.sources

Then install `dusk-archive-keyring`. From then on apt keeps the key and the
source up to date.
