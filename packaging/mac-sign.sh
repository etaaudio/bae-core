#!/bin/sh
# codesign with ETA's own key where this Mac has it, else ad hoc:  sh packaging/mac-sign.sh [codesign's options] <app>
# macOS keeps its answers ("may read your Music folder") by the signature. An ad hoc one is new with every build, so it asked
# again after each update. ETA's key is self-signed: macOS still says it doesn't know the developer.
# A release gets it from GitHub's secrets, in a keychain of its own (mac-keychain.sh). SPDX-License-Identifier: MIT
set -eu
k=${ETA_SIGNING:-"$HOME/Library/Application Support/eta-signing"}   # ETA_SIGNING: tests/sign_test.sh's throwaway key
# "ETA Audio 2026", by its SHA-1 and not its name: a keychain that holds the old "ETA Audio" signs nothing
cert=${ETA_CERT:-48a4735c8131177a6f307f8d9c975eee827bbfd6}   # ETA_CERT: tests/sign_test.sh's throwaway key
if [ -e "$k/eta.keychain-db" ] && security find-identity -p codesigning "$k/eta.keychain-db" | grep -qi "$cert"; then
    security unlock-keychain -p "$(cat "$k/password")" "$k/eta.keychain-db"
    exec codesign -s "$cert" --keychain "$k/eta.keychain-db" -f "$@"
fi
exec codesign -s - -f "$@"
