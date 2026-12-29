#!/bin/sh
# Every Rust test, the safety tests (src/safety.rs) among them, then the C API through the built library.
#   sh tests/run.sh dist/libbae_ffi.dylib      (CC and LDLIBS as in make; LDLIBS='' with clang on Windows)
# SPDX-License-Identifier: MPL-2.0
set -eu
cd "$(dirname "$0")/.."
cargo test --release --locked
mkdir -p target
# shellcheck disable=SC2086
"${CC:-cc}" -std=gnu11 -Wall -Wextra -Werror -Iinclude tests/c_api.c -o target/c_api ${LDLIBS--lm}
target/c_api "$1"
