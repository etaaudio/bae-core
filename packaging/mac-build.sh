#!/bin/sh
# The macOS add-on in dist/: one libbae_ffi.dylib for arm64 and x86_64, signed by packaging/mac-sign.sh.
# SPDX-License-Identifier: MPL-2.0
set -eu
cd "$(dirname "$0")/.."
PATH="$(dirname "$(rustup which cargo)"):$PATH"   # rustup's cargo, which has the targets below, before any other (Homebrew's)
for t in aarch64-apple-darwin x86_64-apple-darwin; do
    rustup target list --installed | grep -qx "$t" || rustup target add "$t"
    cargo build --release --locked --target "$t"
done
mkdir -p dist
lipo -create -output dist/libbae_ffi.dylib target/aarch64-apple-darwin/release/libbae_ffi.dylib target/x86_64-apple-darwin/release/libbae_ffi.dylib
install_name_tool -id @rpath/libbae_ffi.dylib dist/libbae_ffi.dylib   # not the build folder's path
[ "$(lipo -archs dist/libbae_ffi.dylib)" = "x86_64 arm64" ]
sh packaging/mac-sign.sh dist/libbae_ffi.dylib
codesign -v dist/libbae_ffi.dylib
