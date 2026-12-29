#!/bin/sh
# Build the FFT pilot as Rust and, when BLOOD=1, as Blood. Link each behind include/bae_fft.h and compare.
#   BLOOD=1 sh tests/fft_ab.sh
# BLOOD=skip prints the reason in BLOOD_SKIP and runs the Rust side only.
# SPDX-License-Identifier: MPL-2.0
set -eu
cd "$(dirname "$0")/.."
root=$PWD
work=${FFT_AB_DIR:-"$root/target/fft-ab"}
mkdir -p "$work"

cargo build --release --manifest-path units/fft/Cargo.toml
rust_lib=
for cand in \
    units/fft/target/release/libbae_fft.so \
    units/fft/target/release/libbae_fft.dylib \
    units/fft/target/release/bae_fft.dll
do
    if [ -f "$cand" ]; then rust_lib=$cand; break; fi
done
if [ -z "$rust_lib" ]; then echo "Rust FFT library missing" >&2; exit 1; fi
rust_dir=$(dirname "$rust_lib")

cc=${CC:-cc}
math=
case $(uname -s) in
    Linux) math=-lm ;;
esac
# Link the library file itself so Windows does not need a separate import name.
# shellcheck disable=SC2086
"$cc" -std=c11 -O2 -Iinclude tests/fft_host.c "$root/$rust_lib" $math -o "$work/fft_host_rust"
case $(uname -s) in
    Linux) LD_LIBRARY_PATH="$root/$rust_dir" "$work/fft_host_rust" "$work/rust.bin" ;;
    Darwin) DYLD_LIBRARY_PATH="$root/$rust_dir" "$work/fft_host_rust" "$work/rust.bin" ;;
    *)
        cp "$rust_lib" "$work/"
        (cd "$work" && ./fft_host_rust.exe rust.bin)
        ;;
esac
echo "rust library bytes $(wc -c < "$rust_lib")"

if [ "${BLOOD:-0}" = skip ]; then
    echo "Blood skipped: ${BLOOD_SKIP:-no reason given}"
    exit 0
fi
if [ "${BLOOD:-0}" != 1 ]; then
    echo "Rust FFT host finished. Set BLOOD=1 to build and compare the Blood library."
    exit 0
fi

blood_out=$work/blood-lib
mkdir -p "$blood_out"
case $(uname -s) in
    Linux) blood_name=libbae_fft_blood.so ;;
    Darwin) blood_name=libbae_fft_blood.dylib ;;
    *) blood_name=bae_fft_blood.dll ;;
esac
(
    cd units/fft/blood
    blood load .
    blood build bae_fft --release --emit cdylib --emit-header "$work/bae_fft_blood.h" -o "$blood_out/$blood_name"
)
if ! grep -q 'bae_fft_f64' "$work/bae_fft_blood.h"; then
    echo "Blood header does not declare bae_fft_f64" >&2
    exit 1
fi
# shellcheck disable=SC2086
"$cc" -std=c11 -O2 -Iinclude tests/fft_host.c "$blood_out/$blood_name" $math -o "$work/fft_host_blood"
case $(uname -s) in
    Linux) LD_LIBRARY_PATH="$blood_out" "$work/fft_host_blood" "$work/blood.bin" ;;
    Darwin) DYLD_LIBRARY_PATH="$blood_out" "$work/fft_host_blood" "$work/blood.bin" ;;
    *)
        cp "$blood_out/$blood_name" "$work/"
        (cd "$work" && ./fft_host_blood.exe blood.bin)
        ;;
esac
echo "blood library bytes $(wc -c < "$blood_out/$blood_name")"
# shellcheck disable=SC2086
"$cc" -std=c11 -O2 tests/fft_cmp.c $math -o "$work/fft_cmp"
"$work/fft_cmp" "$work/rust.bin" "$work/blood.bin" 1e-9
