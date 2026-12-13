#!/usr/bin/env bash
# Updates manifest.toml to a Loomio release: version, checksum, Ruby and Node.
#
#   tools/bump_version.sh          newest stable release
#   tools/bump_version.sh 3.19.1   a specific release
set -euo pipefail

readonly REPO="loomio/loomio"
cd "$(dirname "$0")/.."

api() {
    local auth=()
    if [[ -n "${GITHUB_TOKEN:-}" ]]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
    curl -fsSL "${auth[@]}" "https://api.github.com/repos/$REPO/$1"
}
upstream_file() { curl -fsSL "https://raw.githubusercontent.com/$REPO/v$version/$1" | tr -d '[:space:]'; }

version="${1:-}"
if [[ -z "$version" ]]; then
    # "latest" never points to a draft or a pre-release
    version="$(api releases/latest | jq -r .tag_name)"
fi
version="${version#v}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Not a stable version: '$version'" >&2; exit 1; }

current="$(sed -nE 's/^version = "(.*)~ynh.*/\1/p' manifest.toml)"
if [[ "$version" == "$current" ]]; then
    echo "Already at $version"
    exit 0
fi
if [[ -z "${1:-}" && "$(printf '%s\n' "$version" "$current" | sort -V | tail -1)" == "$current" ]]; then
    echo "Newest release $version is older than the packaged $current, nothing to do"
    exit 0
fi

ruby="$(upstream_file .ruby-version)"
node="$(upstream_file .node-version)"
[[ "$ruby" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { echo "Unexpected Ruby version: '$ruby'" >&2; exit 1; }
[[ "$node" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "Unexpected Node version: '$node'" >&2; exit 1; }

tarball="$(mktemp)"
trap 'rm -f "$tarball"' EXIT
url="https://github.com/$REPO/archive/refs/tags/v$version.tar.gz"
curl -fsSL -o "$tarball" "$url"
sha256="$(sha256sum "$tarball" | cut -d' ' -f1)"

sed -i -E \
    -e "s|^version = \".*\"|version = \"$version~ynh1\"|" \
    -e "/resources.sources.main\]/,/sha256/ { s|url = \".*\"|url = \"$url\"|; s|sha256 = \".*\"|sha256 = \"$sha256\"| }" \
    -e "/resources.ruby\]/,/version/ s|version = \".*\"|version = \"$ruby\"|" \
    -e "/resources.nodejs\]/,/version/ s|version = \".*\"|version = \"$node\"|" \
    manifest.toml

echo "Updated $current to $version (Ruby $ruby, Node $node)"
