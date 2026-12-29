#!/bin/sh
# Checks a folder of add-on files as ETA Player does before it loads one: SHA256SUMS.p7s is a signature of
# SHA256SUMS by the certificate with this SHA-256 fingerprint, and every file matches SHA256SUMS.
#   sh packaging/verify.sh dist AB:CD:...   (macOS, Linux, Git Bash on Windows; needs openssl)
# SPDX-License-Identifier: MPL-2.0
set -eu
dir=$1 want=$(echo "$2" | tr -d ': ' | tr a-f A-F)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$dir"
# -noverify: ETA's certificate is self-signed, so it's trusted by its fingerprint, not by a chain.
openssl cms -verify -binary -inform DER -in SHA256SUMS.p7s -content SHA256SUMS -noverify -signer "$tmp/signer" -out /dev/null 2>"$tmp/err" ||
    { cat "$tmp/err" >&2; echo "verify.sh: SHA256SUMS.p7s is not a signature of SHA256SUMS" >&2; exit 1; }
got=$(openssl x509 -in "$tmp/signer" -noout -fingerprint -sha256 | sed 's/.*=//' | tr -d ':')
[ "$got" = "$want" ] || { echo "verify.sh: signed by $got, not $want" >&2; exit 1; }
if command -v sha256sum >/dev/null; then sha256sum -c SHA256SUMS; else shasum -a 256 -c SHA256SUMS; fi
