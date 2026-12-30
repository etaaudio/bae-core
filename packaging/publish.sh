#!/bin/sh
# Makes a release with the files of a folder, its SHA256SUMS among them. One that exists is never changed: a rerun with the same
# SHA256SUMS has nothing to do, and anything else is an error. gh shows a new release only once all its files are there.
#   GH_TOKEN=... sh packaging/publish.sh <owner/repository> <tag> <folder> <more for gh release create...>
# SPDX-License-Identifier: MPL-2.0
set -eu
repo=$1 tag=$2 dist=$3
shift 3
fail() { echo "::error::$repo $tag: $1" >&2; exit 1; }
sums() { (cd "$1" && if command -v sha256sum >/dev/null; then sha256sum -c SHA256SUMS; else shasum -a 256 -c SHA256SUMS; fi) >&2; }
for f in SHA256SUMS SHA256SUMS.sig; do [ -s "$dist/$f" ] || fail "no $f"; done
sums "$dist" || fail "the files aren't those of SHA256SUMS"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if gh release view "$tag" -R "$repo" >/dev/null 2>"$tmp/err"; then
    mkdir "$tmp/there"
    gh release download "$tag" -R "$repo" -D "$tmp/there" || fail "it exists, and its files can't be read"
    cmp -s "$dist/SHA256SUMS" "$tmp/there/SHA256SUMS" || fail "it exists with other files, and a release is never replaced. Use a new version"
    { [ -s "$tmp/there/SHA256SUMS.sig" ] && sums "$tmp/there"; } || fail "it exists, but its files are damaged or missing"
    echo "$repo $tag is there already, with the same SHA256SUMS: nothing to do"
elif grep -q 'release not found' "$tmp/err"; then
    gh release create "$tag" -R "$repo" "$@" "$dist"/*
else
    cat "$tmp/err" >&2
    fail "can't tell whether it exists"
fi
