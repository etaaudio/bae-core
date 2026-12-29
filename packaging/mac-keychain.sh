#!/bin/sh
# ETA's signing key on GitHub's Macs, from this repository's secrets, where packaging/mac-sign.sh looks for it (as in etaaudio/ETA).
#   sh packaging/mac-keychain.sh make     the keychain, from ETA_SIGNING_P12 (base64 of a .p12) and ETA_SIGNING_P12_PASSWORD
#   sh packaging/mac-keychain.sh remove
# Only on a GitHub-hosted runner: our own Mac has the old certificate's keychain in the same place.
# SPDX-License-Identifier: MPL-2.0
set -eu
# ETA's certificate, "ETA Audio 2026" (its SHA-1, as codesign's requirements name it), and no other: not the old one either
cert=${ETA_CERT:-48a4735c8131177a6f307f8d9c975eee827bbfd6}   # ETA_CERT: tests/sign_test.sh's throwaway key
k=${ETA_SIGNING:-"$HOME/Library/Application Support/eta-signing"}
kc=$k/eta.keychain-db
fail() { echo "::error::$*" >&2; exit 1; }
[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] || fail "mac-keychain.sh: only on a GitHub-hosted runner"

case ${1:-} in
make)
    bad=0
    [ -n "${ETA_SIGNING_P12:-}" ] || { echo "::error::secret ETA_SIGNING_P12 missing" >&2; bad=1; }
    [ -n "${ETA_SIGNING_P12_PASSWORD:-}" ] || { echo "::error::secret ETA_SIGNING_P12_PASSWORD missing" >&2; bad=1; }
    [ $bad = 0 ] || fail "nothing is signed without ETA's key"
    [ ! -e "$kc" ] || fail "$kc is there already"
    umask 077
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    printf %s "$ETA_SIGNING_P12" | base64 --decode > "$tmp/id.p12" || fail "secret ETA_SIGNING_P12 is not base64"
    mkdir -p "$k"
    openssl rand -hex 32 > "$k/password"; pw=$(cat "$k/password")   # of this keychain only, which lives as long as the job
    security create-keychain -p "$pw" "$kc"
    security set-keychain-settings "$kc"   # no locking after a while
    security import "$tmp/id.p12" -k "$kc" -f pkcs12 -P "$ETA_SIGNING_P12_PASSWORD" -T /usr/bin/codesign >/dev/null ||
        fail "secret ETA_SIGNING_P12 can't be opened: not a .p12, or ETA_SIGNING_P12_PASSWORD isn't its password"
    security set-key-partition-list -S apple-tool:,apple: -s -k "$pw" "$kc" >/dev/null   # else codesign waits for a click
    search=$(security list-keychains -d user | xargs)   # codesign finds an identity only in a keychain on this list
    # shellcheck disable=SC2086
    security list-keychains -d user -s "$kc" $search
    security find-identity -p codesigning "$kc" | grep -i "$cert \"ETA Audio" >/dev/null ||
        fail "secret ETA_SIGNING_P12 holds no key for ETA's certificate ($cert)"
    echo "ETA's key is ready." ;;
remove)
    [ ! -e "$kc" ] || security delete-keychain "$kc"   # off the search list too
    rm -f "$k/password" ;;
*) fail "see the top of packaging/mac-keychain.sh" ;;
esac
