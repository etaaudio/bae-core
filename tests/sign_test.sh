#!/bin/sh
# packaging/mac-keychain.sh takes the key from the secrets, packaging/sums.sh signs and packaging/verify.sh checks: a release's
# signing, with a throwaway key on a GitHub-hosted Mac.
# It makes a keychain, so it never runs anywhere else (not on our own Mac). Like ETA's keychain there,
# the key lets codesign use it and no other program: `security cms` would wait on a prompt.
#   sh tests/sign_test.sh dist
# SPDX-License-Identifier: MPL-2.0
set -eu
[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] || { echo "sign_test.sh: only on a GitHub-hosted runner" >&2; exit 2; }
top=$(cd "$(dirname "$0")/.." && pwd)
k=$(mktemp -d) files=$(mktemp -d)
export ETA_SIGNING="$k"
trap 'sh "$top/packaging/mac-keychain.sh" remove; rm -rf "$k" "$files"' EXIT
cp "$1"/* "$files/"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=ETA Audio" \
    -addext keyUsage=critical,digitalSignature -addext extendedKeyUsage=codeSigning -keyout "$k/key" -out "$k/cert" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$k/key" -in "$k/cert" -passout pass:throwaway -out "$k/id.p12"
ETA_SIGNING_P12=$(base64 -i "$k/id.p12"); export ETA_SIGNING_P12
stops() {   # <what it must say> <command...>
    want=$1; shift
    if "$@" >"$k/out" 2>&1 || ! grep -qF "$want" "$k/out"; then echo "FAIL: didn't stop with: $want"; cat "$k/out"; exit 1; fi
    sh "$top/packaging/mac-keychain.sh" remove; echo "ok: $want"
}
make="sh $top/packaging/mac-keychain.sh make"
# shellcheck disable=SC2086
{
stops "secret ETA_SIGNING_P12_PASSWORD missing" $make
stops "ETA_SIGNING_P12_PASSWORD isn't its password" env ETA_SIGNING_P12_PASSWORD=wrong $make
stops "holds no key for ETA's certificate" env ETA_SIGNING_P12_PASSWORD=throwaway $make   # the same name, another certificate
security create-keychain -p x "$k/eta.keychain-db"; echo x > "$k/password"   # a keychain without ETA's certificate, as one with the old one
sh "$top/packaging/sums.sh" "$files" 2>/dev/null
[ ! -e "$files/SHA256SUMS.sig" ] || { echo "FAIL: signed without ETA's certificate"; exit 1; }
rm -f "$files/SHA256SUMS"; sh "$top/packaging/mac-keychain.sh" remove; echo "ok: a keychain without ETA's certificate signs nothing"
ETA_CERT=$(/usr/bin/openssl x509 -in "$k/cert" -noout -fingerprint -sha1 | sed 's/.*=//' | tr -d :); export ETA_CERT
ETA_SIGNING_P12_PASSWORD=throwaway $make
}
fp=$(/usr/bin/openssl x509 -in "$k/cert" -noout -fingerprint -sha256 | sed 's/.*=//')

got=$(sh "$top/packaging/sums.sh" "$files")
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
