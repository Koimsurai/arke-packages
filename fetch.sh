#!/bin/sh
# Picks the releases each channel publishes and downloads their Linux packages:
#
#   fetch.sh <packages dir>
#
# stable: the newest stable release that has Linux packages (none while Linux is in preview).
# rc:     the newest release with Linux packages, stable or not, as Arke's RC update channel
#         takes a stable release once one is newer.
# Each channel's folder gets the .deb, .rpm and .pkg.tar.zst files, checked against the release's
# .sha256 files, and TAG with the release's tag. Needs gh (GH_TOKEN) and sha256sum.
set -eu

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <packages dir>" >&2
    exit 2
fi
out=$1
repo=${ARKE_REPO:-Koimsurai/Arke}

# Newest first, as the API lists them: tag, prerelease, whether it has a .deb.
releases=$(gh api "repos/$repo/releases?per_page=100" \
    --jq '.[] | select(.draft | not) | "\(.tag_name) \(.prerelease) \([.assets[].name | select(endswith(".deb"))] | length > 0)"')

pick() { # <prerelease allowed: true|false>
    printf '%s\n' "$releases" | awk -v any="$1" '$3 == "true" && (any == "true" || $2 == "false") { print $1; exit }'
}

for channel in stable rc; do
    case "$channel" in
        stable) tag=$(pick false) ;;
        rc) tag=$(pick true) ;;
    esac
    dir="$out/$channel"
    mkdir -p "$dir"
    if [ -z "$tag" ]; then
        echo "fetch.sh: $channel: no release with Linux packages"
        continue
    fi
    echo "fetch.sh: $channel: $tag"
    gh release download "$tag" --repo "$repo" --dir "$dir" --clobber \
        --pattern '*.deb' --pattern '*.rpm' --pattern '*.pkg.tar.zst' \
        --pattern '*.deb.sha256' --pattern '*.rpm.sha256' --pattern '*.pkg.tar.zst.sha256'
    (
        cd "$dir"
        for sum in *.sha256; do
            [ -e "$sum" ] || continue
            sha256sum --check --quiet "$sum"
            rm "$sum"
        done
    )
    printf '%s\n' "$tag" >"$dir/TAG"
done
