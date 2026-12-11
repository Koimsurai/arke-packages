#!/bin/sh
# Makes the AUR package arke-bin for a stable release and, with --push, publishes it:
#
#   update-aur.sh <tag> <out dir> [--push]
#
# Writes PKGBUILD (from aur/PKGBUILD.in, with the tarballs' SHA-256 from the release's .sha256
# files) and .SRCINFO, then builds the package once in an archlinux container to check it. With
# --push it commits both to ssh://aur@aur.archlinux.org/arke-bin.git, with the SSH key in
# $AUR_SSH_KEY_FILE; pkgrel goes up when the version is the AUR's already but the PKGBUILD
# changed. Needs gh (GH_TOKEN), docker and git.
set -eu
tag=$1
out=$2
push=${3:-}
version=${tag#v}
case "$version" in
    *-*) echo "update-aur.sh: $tag is a prerelease; the AUR has stable releases only" >&2; exit 1 ;;
esac
repo=${ARKE_REPO:-Koimsurai/Arke}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

gh release download "$tag" --repo "$repo" --dir "$tmp" --pattern "arke-$version-linux-*.tar.gz.sha256"
sum() { cut -d ' ' -f 1 <"$tmp/arke-$version-linux-$1.tar.gz.sha256"; }
x86=$(sum x86_64)
arm=$(sum aarch64)

render() { # <pkgrel>
    sed -e "s/@PKGVER@/$version/" -e "s/@PKGREL@/$1/" \
        -e "s/@SHA256_X86_64@/$x86/" -e "s/@SHA256_AARCH64@/$arm/" "$here/aur/PKGBUILD.in"
}

pkgrel=1
if [ "$push" = --push ]; then
    : "${AUR_SSH_KEY_FILE:?set AUR_SSH_KEY_FILE to the SSH key of the AUR account}"
    export GIT_SSH_COMMAND="ssh -i $AUR_SSH_KEY_FILE -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
    git clone -q ssh://aur@aur.archlinux.org/arke-bin.git "$tmp/aur"
    if [ -f "$tmp/aur/PKGBUILD" ]; then
        old_ver=$(sed -n 's/^pkgver=//p' "$tmp/aur/PKGBUILD")
        old_rel=$(sed -n 's/^pkgrel=//p' "$tmp/aur/PKGBUILD")
        if [ "$old_ver" = "$version" ]; then
            if render "$old_rel" | cmp -s - "$tmp/aur/PKGBUILD"; then
                echo "update-aur.sh: the AUR has arke-bin $version-$old_rel already"
                exit 0
            fi
            pkgrel=$((old_rel + 1))
        fi
    fi
fi
render "$pkgrel" >"$out/PKGBUILD"

# .SRCINFO, and a build of the package to check it: makepkg won't run as root.
docker run --rm -v "$out:/pkg" archlinux:latest sh -c '
    set -e
    pacman -Sy --noconfirm --needed base-devel >/dev/null 2>&1
    useradd -m builder
    cp -r /pkg /home/builder/pkg && chown -R builder /home/builder/pkg
    su builder -c "cd ~/pkg && makepkg --printsrcinfo >.SRCINFO && makepkg -f --nodeps --noconfirm >/dev/null"
    cp /home/builder/pkg/.SRCINFO /pkg/.SRCINFO
    ls /home/builder/pkg/*.pkg.tar.zst
    chown '"$(id -u):$(id -g)"' /pkg/.SRCINFO'
echo "update-aur.sh: arke-bin $version-$pkgrel built"

if [ "$push" = --push ]; then
    cp "$out/PKGBUILD" "$out/.SRCINFO" "$tmp/aur/"
    cd "$tmp/aur"
    git add PKGBUILD .SRCINFO
    git -c user.name=Koimsurai -c user.email=132542914+Koimsurai@users.noreply.github.com \
        commit -q -m "Update to $version-$pkgrel"
    git push -q origin HEAD:master
    echo "update-aur.sh: published arke-bin $version-$pkgrel"
fi
