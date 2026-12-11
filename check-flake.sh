#!/bin/sh
# In the nixos/nix image, from the flake's folder: builds each package the flake has and runs it.
set -eu
git config --global --add safe.directory "$PWD"
nix() { command nix --extra-experimental-features "nix-command flakes" "$@"; }
for package in arke arke-rc; do
    if ! nix eval --raw ".#$package.name" >/dev/null 2>&1; then
        echo "check-flake.sh: no $package"
        continue
    fi
    out=$(nix build --no-link --print-out-paths -L ".#$package")
    echo "check-flake.sh: $package: $("$out/bin/arke" --version)"
done
