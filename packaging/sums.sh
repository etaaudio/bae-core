#!/bin/sh
# SHA256SUMS of the files in a folder, and SHA256SUMS.sig, ETA's signature of it, where this Mac has ETA's key.
# codesign makes the signature (detached) through packaging/mac-sign.sh, so it reaches the key the one way that keychain
# allows without asking: `security cms` waited on a prompt for ever. Prints the signer's SHA-256 fingerprint.
# Checked by packaging/verify.sh, and on a Mac by `codesign -v --detached SHA256SUMS.sig SHA256SUMS`.
#   sh packaging/sums.sh dist
# SPDX-License-Identifier: MPL-2.0
set -eu
top=$(cd "$(dirname "$0")/.." && pwd)
cd "$1"
rm -f SHA256SUMS SHA256SUMS.sig
files=$(ls)
# shellcheck disable=SC2086
shasum -a 256 $files > SHA256SUMS
k=${ETA_SIGNING:-"$HOME/Library/Application Support/eta-signing"}   # ETA_SIGNING: tests/sign_test.sh's throwaway key
cert=${ETA_CERT:-48a4735c8131177a6f307f8d9c975eee827bbfd6}   # as mac-sign.sh: only the new certificate
if [ -e "$k/eta.keychain-db" ] && security find-identity -p codesigning "$k/eta.keychain-db" | grep -qi "$cert"; then
    ETA_SIGNING=$k sh "$top/packaging/mac-sign.sh" --detached SHA256SUMS.sig --digest-algorithm=sha256 --timestamp=none SHA256SUMS
    codesign -v --detached SHA256SUMS.sig SHA256SUMS
    tmp=$(mktemp -d)
    codesign -d --extract-certificates="$tmp/cert" --detached SHA256SUMS.sig SHA256SUMS 2>/dev/null
    openssl x509 -inform DER -in "$tmp/cert0" -noout -fingerprint -sha256 | sed 's/.*=//'
    rm -rf "$tmp"
else
    echo "sums.sh: no ETA key on this Mac: SHA256SUMS is not signed" >&2
fi
