#!/bin/sh
# The version of a release, and whether it is a prerelease, as lines for GITHUB_OUTPUT. A tag's version is its own: v0.1.0-beta.1
# is 0.1.0-beta.1, never the 0.1.0 it leads to. The tag must be v<VERSION>, or v<VERSION>- and more. Without a tag (a dry run): VERSION.
#   GITHUB_REF_TYPE=tag GITHUB_REF_NAME=v0.1.0-beta.1 sh packaging/version.sh
# SPDX-License-Identifier: MPL-2.0
set -eu
cd "$(dirname "$0")/.."
v=$(cat VERSION)
grep -qx "version = \"$v\"" Cargo.toml || { echo "::error::Cargo.toml's version isn't $v" >&2; exit 1; }
if [ "${GITHUB_REF_TYPE:-}" = tag ]; then
    bad() { echo "::error::tag $GITHUB_REF_NAME, VERSION $v" >&2; exit 1; }
    case $GITHUB_REF_NAME in *[!0-9A-Za-z.-]*) bad ;; "v$v" | "v$v"-?*) ;; *) bad ;; esac
    v=${GITHUB_REF_NAME#v}
fi
echo "version=$v"
case $v in 0.*|*-*) echo prerelease=true ;; *) echo prerelease=false ;; esac
