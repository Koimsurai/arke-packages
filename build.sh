#!/bin/sh
# Builds the signed package repositories of Arke's Linux releases into a site folder:
#
#   build.sh <packages dir> <site dir>
#
# <packages dir> has a folder per channel, stable/ and rc/, each holding one release's .deb,
# .rpm and .pkg.tar.zst files (both architectures). The site gets, per channel:
#
#   deb/                 an APT repository, suites `stable` and `rc` (dists/, pool/)
#   rpm/<channel>/       an RPM repository (repodata/), for dnf and zypper, with arke-<channel>.repo
#   arch/<channel>/<arch>/  a pacman repository named `arke`
#
# and arke-packages.asc, the public key. Everything is signed with the key in $GNUPGHOME named
# by $SIGNING_KEY (a fingerprint): APT's InRelease and Release.gpg, each .rpm and repomd.xml, each
# pacman package and database. Needs apt-ftparchive, createrepo_c, rpmsign, repo-add and gpg
# (on Ubuntu: apt-utils, createrepo-c, rpm, pacman-package-manager, libarchive-tools, gnupg).
set -eu

if [ "$#" -ne 2 ]; then
    echo "usage: $0 <packages dir> <site dir>" >&2
    exit 2
fi
in=$(cd "$1" && pwd)
mkdir -p "$2"
site=$(cd "$2" && pwd)
: "${SIGNING_KEY:?set SIGNING_KEY to the fingerprint of the signing key}"
url=${SITE_URL:-https://koimsurai.github.io/arke-packages}
channels="stable rc"

sign_detached() { # <file> <signature> [--armor]
    # shellcheck disable=SC2086 # no word at all without --armor
    gpg --batch --yes --pinentry-mode loopback --passphrase '' --local-user "$SIGNING_KEY" \
        ${3:-} --detach-sign --output "$2" "$1"
}

# An empty site would take every package away from users: something went wrong instead.
if [ -z "$(find "$in" -name '*.deb' -print -quit)" ]; then
    echo "build.sh: no packages in $in" >&2
    exit 1
fi

# The public key is the committed file, byte for byte: Arke's install.sh checks its SHA-256, which
# works where gpg isn't installed. It must be the key that signs.
key_file="$(cd "$(dirname "$0")" && pwd)/arke-packages.asc"
key_fpr=$(gpg --batch --show-keys --with-colons "$key_file" | awk -F: '/^fpr:/ {print $10; exit}')
if [ "$key_fpr" != "$SIGNING_KEY" ]; then
    echo "build.sh: arke-packages.asc is $key_fpr, not the signing key $SIGNING_KEY" >&2
    exit 1
fi
cp "$key_file" "$site/arke-packages.asc"

# APT: a suite per channel, a pool folder per channel and architecture (apt-ftparchive's --arch
# doesn't pick packages by architecture: it leaves every one out).
for channel in $channels; do
    for arch in amd64 arm64; do
        case "$arch" in
            amd64) machine=x86_64 ;;
            arm64) machine=aarch64 ;;
        esac
        pool="pool/$channel/$arch"
        mkdir -p "$site/deb/$pool"
        find "$in/$channel" -maxdepth 1 -name "*-$machine.deb" -exec cp {} "$site/deb/$pool/" \; 2>/dev/null || true
        dir="$site/deb/dists/$channel/main/binary-$arch"
        mkdir -p "$dir"
        (cd "$site/deb" && apt-ftparchive packages "$pool") >"$dir/Packages"
        gzip -9nk "$dir/Packages"
    done
    release="$site/deb/dists/$channel/Release"
    (cd "$site/deb/dists/$channel" && apt-ftparchive \
        -o APT::FTPArchive::Release::Origin=Arke \
        -o APT::FTPArchive::Release::Label=Arke \
        -o "APT::FTPArchive::Release::Suite=$channel" \
        -o "APT::FTPArchive::Release::Codename=$channel" \
        -o "APT::FTPArchive::Release::Architectures=amd64 arm64" \
        -o APT::FTPArchive::Release::Components=main \
        release .) >"$release.new"
    mv "$release.new" "$release"
    gpg --batch --yes --pinentry-mode loopback --passphrase '' --local-user "$SIGNING_KEY" \
        --clearsign --output "$site/deb/dists/$channel/InRelease" "$release"
    sign_detached "$release" "$site/deb/dists/$channel/Release.gpg" --armor
done

# RPM: the packages signed, then the metadata, whose repomd.xml is signed too.
for channel in $channels; do
    dir="$site/rpm/$channel"
    mkdir -p "$dir"
    find "$in/$channel" -maxdepth 1 -name '*.rpm' -exec cp {} "$dir/" \; 2>/dev/null || true
    for rpm in "$dir"/*.rpm; do
        [ -e "$rpm" ] || continue
        # Ubuntu's rpm looks for gpg2, which isn't there.
        rpmsign --define "__gpg $(command -v gpg)" --define "_gpg_name $SIGNING_KEY" \
            --define "_gpg_sign_cmd_extra_args --batch --pinentry-mode loopback" \
            --addsign "$rpm" >/dev/null
    done
    createrepo_c --quiet "$dir"
    sign_detached "$dir/repodata/repomd.xml" "$dir/repodata/repomd.xml.asc" --armor
    name="Arke"
    [ "$channel" = rc ] && name="Arke (release candidates)"
    cat >"$site/rpm/arke-$channel.repo" <<EOF
[arke-$channel]
name=$name
baseurl=$url/rpm/$channel
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$url/arke-packages.asc
EOF
done

# pacman: a repository named `arke` per channel and architecture, its packages and database
# signed. repo-add makes arke.db as a link, which GitHub Pages doesn't serve: copies instead.
for channel in $channels; do
    for arch in x86_64 aarch64; do
        dir="$site/arch/$channel/$arch"
        mkdir -p "$dir"
        find "$in/$channel" -maxdepth 1 -name "*-$arch.pkg.tar.zst" -exec cp {} "$dir/" \; 2>/dev/null || true
        set -- "$dir"/*.pkg.tar.zst
        if [ -e "$1" ]; then
            for pkg in "$dir"/*.pkg.tar.zst; do
                sign_detached "$pkg" "$pkg.sig"
            done
            (cd "$dir" && repo-add --quiet arke.db.tar.gz ./*.pkg.tar.zst)
        else
            # A channel with no release yet (stable, while Linux is in preview) still gets a
            # database, empty: without one, `pacman -Syu` fails for everyone who added it.
            for db in arke.db arke.files; do
                bsdtar -czf "$dir/$db.tar.gz" --format=ustar -T /dev/null
            done
        fi
        for db in arke.db arke.files; do
            rm -f "$dir/$db"
            cp "$dir/$db.tar.gz" "$dir/$db"
            sign_detached "$dir/$db.tar.gz" "$dir/$db.tar.gz.sig"
            cp "$dir/$db.tar.gz.sig" "$dir/$db.sig"
        done
        rm -f "$dir"/*.old "$dir"/*.old.sig
    done
done

# What is published, for the workflow to tell whether there's anything new.
for channel in $channels; do
    printf '%s %s\n' "$channel" "$(cat "$in/$channel/TAG" 2>/dev/null || echo none)"
done >"$site/state.txt"
touch "$site/.nojekyll"
echo "build.sh: $site"
