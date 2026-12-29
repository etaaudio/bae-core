#!/bin/sh
# SHA256SUMS of the files in a folder, and SHA256SUMS.p7s, ETA's signature of it, where this Mac has ETA's key
# (the keychain packaging/mac-sign.sh uses). Checked by packaging/verify.sh.   sh packaging/sums.sh dist
# SPDX-License-Identifier: MPL-2.0
set -eu
cd "$1"
rm -f SHA256SUMS SHA256SUMS.p7s
files=$(ls)
# shellcheck disable=SC2086
shasum -a 256 $files > SHA256SUMS
k=${ETA_SIGNING:-"$HOME/Library/Application Support/eta-signing"}   # ETA_SIGNING: tests/sign_test.sh's throwaway key
if [ -e "$k/eta.keychain-db" ]; then
    security unlock-keychain -p "$(cat "$k/password")" "$k/eta.keychain-db"
    # Detached (-T), SHA-256, the key codesign uses (certUsageObjectSigner)
    security cms -S -T -H SHA256 -u 6 -N "ETA Audio" -k "$k/eta.keychain-db" -i SHA256SUMS -o SHA256SUMS.p7s
else
    echo "sums.sh: no ETA key on this Mac: SHA256SUMS is not signed" >&2
fi
