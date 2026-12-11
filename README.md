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

Arke isn't on the AUR yet: an `arke` or `arke-bin` you find there now isn't from Arke. This
README will say when it is.

## Nix and NixOS

This repository is a flake: `arke` is the stable channel (the release candidates until it has
Arke for Linux), `arke-rc` the release candidates.

```sh
nix profile install github:Koimsurai/arke-packages
nix profile upgrade arke   # later, for a new version
```

On NixOS, add `github:Koimsurai/arke-packages` as an input of your flake and import its module:

```nix
imports = [ inputs.arke-packages.nixosModules.default ];
programs.arke.enable = true;
# Whole-computer search that stays current, also while Arke is closed. Arke's own
# "Install" button can't add this service on NixOS.
programs.arke.searchService.enable = true;
# Who may use it; every user with isNormalUser unless set.
# programs.arke.searchService.users = [ "alice" ];
# The release candidates:
# programs.arke.package = inputs.arke-packages.packages.${pkgs.system}.arke-rc;
```

Or, without the module, put `inputs.arke-packages.packages.${pkgs.system}.arke` in
`environment.systemPackages`.

## Already installed Arke from a release's package?

Add the repository as above; your package manager takes it from there.

## Official channels

Arke is published by its maintainer only through its GitHub releases (and their `install.sh`),
this repository (the package repositories and the flake), Scoop's Koimsurai
bucket and winget. Packages of Arke elsewhere are their packagers' own.

## How it works

[`publish.yml`](.github/workflows/publish.yml) runs every three hours:

- When a channel's release changed, [`fetch.sh`](fetch.sh) downloads its packages, checked
  against the release's checksums, and [`build.sh`](build.sh) signs them and builds the
  repositories, which go to GitHub Pages. Only the newest release of each channel is kept.
- [`update-nix.sh`](update-nix.sh) points the flake at each channel's release
  (`nix/sources.json`), which is committed once [`check-flake.sh`](check-flake.sh) has built and
  run it.
- [`update-aur.sh`](update-aur.sh) makes `arke-bin` for a new stable release from
  [`aur/PKGBUILD.in`](aur/PKGBUILD.in), builds it once in Arch to check it, and pushes it to the
  AUR.
