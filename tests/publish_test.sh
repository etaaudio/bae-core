#!/bin/sh
# packaging/version.sh and packaging/publish.sh, as release.yml and publish-addon.yml run them: a beta is published under its own
# version, and a release that exists is never replaced. With a gh of its own, whose releases are folders: nothing leaves this computer.
#   sh tests/publish_test.sh
# SPDX-License-Identifier: MPL-2.0
# shellcheck disable=SC2015,SC2016   # `a && b || no`: no is right when b fails too. The $ in quotes are looked for as they are
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export FAKE="$tmp/releases"
mkdir -p "$tmp/bin" "$FAKE"
cat > "$tmp/bin/gh" <<'GH'
#!/bin/sh
# gh release view|download|create <tag> -R <repository> ...
set -eu
[ -z "${DOWN:-}" ] || { echo "HTTP 503" >&2; exit 1; }
[ "$1" = release ] && [ "$4" = -R ] || { echo "not expected: gh $*" >&2; exit 2; }
what=$2 at=$FAKE/$5/$3
shift 5
case $what in
view) [ -d "$at" ] || { echo "release not found" >&2; exit 1; } ;;
download) cp "$at"/* "$2" ;;
create)
    [ ! -d "$at" ] || { echo "it exists" >&2; exit 1; }
    mkdir -p "$at"
    for a; do if [ -f "$a" ]; then cp "$a" "$at/"; else echo "$a" >> "$at.flags"; fi; done ;;
*) echo "not expected: gh release $what" >&2; exit 2 ;;
esac
GH
chmod +x "$tmp/bin/gh"
PATH=$tmp/bin:$PATH

n=0
ok() { n=$((n + 1)); echo "ok   $1"; }
no() { echo "FAIL $1" >&2; exit 1; }
v=$(cat VERSION)
says() { [ "$(GITHUB_REF_TYPE=$1 GITHUB_REF_NAME=$2 sh packaging/version.sh)" = "version=$3
prerelease=$4" ] || no "$1 $2 is $3, prerelease $4"; ok "$1 $2: $3"; }
refuses() { ! GITHUB_REF_TYPE=tag GITHUB_REF_NAME=$1 sh packaging/version.sh >/dev/null 2>&1 || no "tag $1 is refused"; ok "tag $1 is refused"; }
pre=false; case $v in 0.*|*-*) pre=true ;; esac
says tag "v$v" "$v" "$pre"
says tag "v$v-beta.1" "$v-beta.1" true
says branch main "$v" "$pre"
for t in "v$v-" "v${v}1" "v9$v" "$v" "v$v-\$(id)" "v$v-a b"; do refuses "$t"; done

files() { rm -rf "${tmp:?}/$1"; mkdir "$tmp/$1"; echo "$2" > "$tmp/$1/lib"; (cd "$tmp/$1" && if command -v sha256sum >/dev/null; then sha256sum lib; else shasum -a 256 lib; fi > SHA256SUMS); echo "signature of $2" > "$tmp/$1/SHA256SUMS.sig"; }
put() { sh packaging/publish.sh etaaudio/eta-addons "$1" "$tmp/$2" --prerelease >"$tmp/out" 2>&1; }
there=$FAKE/etaaudio/eta-addons
files beta "the beta"; files final "the final one"
tag=bae-core-v$(GITHUB_REF_TYPE=tag GITHUB_REF_NAME=v$v-beta.1 sh packaging/version.sh | sed -n 's/^version=//p')
put "$tag" beta || { cat "$tmp/out"; no "a beta is published"; }
[ "$(ls "$there")" = "$tag
$tag.flags" ] && [ "$tag" = "bae-core-v$v-beta.1" ] && [ "$(cat "$there/$tag.flags")" = --prerelease ] || no "only under its own version"
ok "a beta is published under its own version only"
put "bae-core-v$v" final && cmp -s "$tmp/final/lib" "$there/bae-core-v$v/lib" && cmp -s "$tmp/beta/lib" "$there/$tag/lib" || no "the final one beside it"
ok "the final one is a release beside it"
put "bae-core-v$v" final && grep -q 'nothing to do' "$tmp/out" || no "a rerun with the same SHA256SUMS passes"
ok "a rerun with the same SHA256SUMS passes"
! put "bae-core-v$v" beta && grep -q 'never replaced' "$tmp/out" && cmp -s "$tmp/final/lib" "$there/bae-core-v$v/lib" || no "other files are refused"
ok "other files are refused, and the release stays as it was"
rm "$there/$tag/lib"
! put "$tag" beta && grep -q 'damaged or missing' "$tmp/out" || no "the same SHA256SUMS without its files is no success"
ok "a release that lacks a file is no success"
! DOWN=1 put bae-core-v9 final && grep -q "can't tell" "$tmp/out" && [ ! -d "$there/bae-core-v9" ] || no "GitHub is down"
ok "GitHub doesn't answer: nothing is published"
echo changed > "$tmp/beta/lib"
! put bae-core-v8 beta && [ ! -d "$there/bae-core-v8" ] || no "files that don't fit SHA256SUMS are refused"
ok "files that don't fit SHA256SUMS are refused"

# The workflows go through these scripts, and nothing else there changes a release.
! grep -nE 'gh release|--clobber' .github/workflows/*.yml || no "a workflow makes a release without packaging/publish.sh"
grep -q 'sh packaging/version.sh >> "$GITHUB_OUTPUT"' .github/workflows/release.yml &&
    grep -q 'version: ${{ needs.release.outputs.version }}' .github/workflows/release.yml || no "release.yml takes the version from packaging/version.sh"
ok "the workflows use them"
echo "publish_test: $n passed"
