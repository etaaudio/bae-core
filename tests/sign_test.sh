#!/bin/sh
# packaging/sums.sh signs and packaging/verify.sh checks, with a throwaway key on a GitHub-hosted Mac.
# It makes a keychain, so it never runs anywhere else (not on our own Mac, which has ETA's key). Like ETA's keychain there,
# the key lets codesign use it and no other program: `security cms` would wait on a prompt.
#   sh tests/sign_test.sh dist
# SPDX-License-Identifier: MPL-2.0
set -eu
[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] || { echo "sign_test.sh: only on a GitHub-hosted runner" >&2; exit 2; }
top=$(cd "$(dirname "$0")/.." && pwd)
k=$(mktemp -d) files=$(mktemp -d)
search=$(security list-keychains -d user | xargs)   # codesign finds an identity only in a keychain on this list
# shellcheck disable=SC2086
trap 'security list-keychains -d user -s $search; security delete-keychain "$k/eta.keychain-db" 2>/dev/null; rm -rf "$k" "$files"' EXIT
cp "$1"/* "$files/"
echo throwaway > "$k/password"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=ETA Audio" \
    -addext keyUsage=critical,digitalSignature -addext extendedKeyUsage=codeSigning -keyout "$k/key" -out "$k/cert" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$k/key" -in "$k/cert" -passout pass:throwaway -out "$k/id.p12"
security create-keychain -p throwaway "$k/eta.keychain-db"
security import "$k/id.p12" -k "$k/eta.keychain-db" -P throwaway -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k throwaway "$k/eta.keychain-db" >/dev/null
# shellcheck disable=SC2086
security list-keychains -d user -s "$k/eta.keychain-db" $search
security find-identity -p codesigning "$k/eta.keychain-db"
fp=$(/usr/bin/openssl x509 -in "$k/cert" -noout -fingerprint -sha256 | sed 's/.*=//')

got=$(ETA_SIGNING=$k sh "$top/packaging/sums.sh" "$files")
[ "$got" = "$fp" ] || { echo "FAIL: sums.sh says the signer is $got, not $fp"; exit 1; }
sh "$top/packaging/verify.sh" "$files" "$fp"
echo "ok: signed and verified"
if sh "$top/packaging/verify.sh" "$files" 00:11 2>/dev/null; then echo "FAIL: another signer passed"; exit 1; fi
echo "ok: another signer fails"
cp "$files/SHA256SUMS" "$k/sums"
echo x >> "$files/SHA256SUMS"
if sh "$top/packaging/verify.sh" "$files" "$fp" >/dev/null 2>&1; then echo "FAIL: a changed SHA256SUMS passed"; exit 1; fi
echo "ok: a changed SHA256SUMS fails"
cp "$k/sums" "$files/SHA256SUMS"
printf x >> "$files/libbae_ffi.dylib"
if sh "$top/packaging/verify.sh" "$files" "$fp" >/dev/null 2>&1; then echo "FAIL: a changed library passed"; exit 1; fi
echo "ok: a changed library fails"
