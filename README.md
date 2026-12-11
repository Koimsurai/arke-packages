# Arke package repositories

Signed APT, RPM and pacman repositories for [Arke](https://github.com/Koimsurai/Arke) on Linux,
so your package manager keeps Arke up to date. They carry the same packages as Arke's
[releases](https://github.com/Koimsurai/Arke/releases), rebuilt here within a few hours of each
one.

There are two channels:

- **stable**: Arke's stable releases.
- **rc**: release candidates, and stable releases once they're newer. While Arke for Linux is in
  preview, only this channel has packages.

The quickest way: Arke's installer finds your package manager, adds the repository (checking its
key) and installs Arke:

```sh
curl -fsSL https://github.com/Koimsurai/Arke/releases/latest/download/install.sh | sh -s -- --package
```

Or add it by hand, as below. Replace `rc` with `stable` for the stable channel.

All repositories are signed with this key:

```
2FFE A06A BAA8 9FB7 BBD3  D4A1 2790 8639 4A16 7098
Arke packages <132542914+Koimsurai@users.noreply.github.com>
```

## Debian, Ubuntu and their derivatives

```sh
sudo install -d /etc/apt/keyrings
curl -fsSL https://koimsurai.github.io/arke-packages/arke-packages.asc | sudo tee /etc/apt/keyrings/arke.asc >/dev/null
sudo tee /etc/apt/sources.list.d/arke.sources >/dev/null <<'EOF'
Types: deb
URIs: https://koimsurai.github.io/arke-packages/deb
Suites: rc
Components: main
Signed-By: /etc/apt/keyrings/arke.asc
EOF
sudo apt update && sudo apt install arke
```

## Fedora, RHEL and their derivatives

```sh
sudo curl -fsSL -o /etc/yum.repos.d/arke-rc.repo https://koimsurai.github.io/arke-packages/rpm/arke-rc.repo
sudo dnf install arke
```

## openSUSE

```sh
sudo zypper addrepo https://koimsurai.github.io/arke-packages/rpm/arke-rc.repo
sudo zypper install arke
```

## Arch Linux and its derivatives

```sh
curl -fsSL https://koimsurai.github.io/arke-packages/arke-packages.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key 2FFEA06ABAA89FB7BBD3D4A1279086394A167098
printf '\n[arke]\nServer = https://koimsurai.github.io/arke-packages/arch/rc/$arch\n' | sudo tee -a /etc/pacman.conf
sudo pacman -Sy arke
```

## Already installed Arke from a release's package?

Add the repository as above; your package manager takes it from there.

## How it works

[`publish.yml`](.github/workflows/publish.yml) runs every three hours. When a channel's release
changed, [`fetch.sh`](fetch.sh) downloads its packages, checked against the release's checksums,
and [`build.sh`](build.sh) signs them and builds the repositories, which go to GitHub Pages. Only
the newest release of each channel is kept.
