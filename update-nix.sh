#!/bin/sh
# Writes nix/sources.json for the releases fetch.sh picked:
#
#   update-nix.sh <packages dir>
#
# Per channel (stable, rc): the version, the tag and the SRI hash of each architecture's tarball,
# from the release's .sha256 files; null for a channel with no release. Needs gh (GH_TOKEN) and
# python3.
set -eu
in=$1
repo=${ARKE_REPO:-Koimsurai/Arke}
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for channel in stable rc; do
    tag=$(cat "$in/$channel/TAG" 2>/dev/null || true)
    if [ -z "$tag" ]; then
        echo null >"$tmp/$channel"
        continue
    fi
    version=${tag#v}
    mkdir -p "$tmp/$channel.d"
    gh release download "$tag" --repo "$repo" --dir "$tmp/$channel.d" \
        --pattern "arke-$version-linux-*.tar.gz.sha256"
    python3 - "$tmp/$channel.d" "$tag" "$version" >"$tmp/$channel" <<'EOF'
import base64, json, pathlib, sys
folder, tag, version = sys.argv[1:]
hashes = {}
for f in sorted(pathlib.Path(folder).glob("*.tar.gz.sha256")):
    arch = f.name.removesuffix(".tar.gz.sha256").rsplit("-", 1)[1]
    hex_hash = f.read_text().split()[0]
    hashes[arch] = "sha256-" + base64.b64encode(bytes.fromhex(hex_hash)).decode()
print(json.dumps({"version": version, "tag": tag, "hashes": hashes}))
EOF
done

python3 - "$tmp/stable" "$tmp/rc" >"$here/nix/sources.json" <<'EOF'
import json, sys
stable, rc = (json.load(open(p)) for p in sys.argv[1:])
print(json.dumps({"stable": stable, "rc": rc}, indent=2, sort_keys=True))
EOF
echo "update-nix.sh: $(tr -d '\n ' <"$here/nix/sources.json")"
