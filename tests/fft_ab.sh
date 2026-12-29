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

windows=0
case $(uname -s) in
    MINGW*|MSYS*|CYGWIN*) windows=1 ;;
esac

cc=${CC:-cc}
math=
case $(uname -s) in
    Linux) math=-lm ;;
esac

# MSVC lld-link cannot take a DLL. Use the import library beside it, or write one.
import_lib() {
    dll=$1
    shift
    dir=$(dirname "$dll")
    base=$(basename "$dll" .dll)
    if [ -f "$dir/$base.dll.lib" ]; then
        echo "$dir/$base.dll.lib"
        return
    fi
    if [ -f "$dir/$base.lib" ]; then
        echo "$dir/$base.lib"
        return
    fi
    def=$work/$base.def
    lib=$work/$base.lib
    {
        echo "LIBRARY $(basename "$dll")"
        echo "EXPORTS"
        for sym in "$@"; do echo "    $sym"; done
    } > "$def"
    llvm-dlltool -m i386:x86-64 -d "$def" -l "$lib"
    echo "$lib"
}

win_path() {
    cygpath -w "$1"
}

link_host() {
    lib=$1
    out=$2
    defs=$3
    shift 3
    if [ "$windows" = 1 ]; then
        implib=$(import_lib "$lib" "$@")
        # Clang on Windows writes the .exe beside the -o path. Name that file explicitly.
        # shellcheck disable=SC2086
        "$cc" -std=c11 -O2 $defs -Iinclude tests/fft_host.c "$(win_path "$implib")" $math -o "$(win_path "$out.exe")"
        cp "$lib" "$work/"
        if [ ! -f "$out.exe" ]; then
            echo "Windows host missing: $out.exe" >&2
            ls -la "$work" >&2
            exit 1
        fi
    else
        # shellcheck disable=SC2086
        "$cc" -std=c11 -O2 $defs -Iinclude tests/fft_host.c "$lib" $math -o "$out"
    fi
}

run_host() {
    host=$1
    libdir=$2
    out=$3
    case $(uname -s) in
        Linux) LD_LIBRARY_PATH="$libdir" "$host" "$out" ;;
        Darwin) DYLD_LIBRARY_PATH="$libdir" "$host" "$out" ;;
        *) (cd "$work" && "./$(basename "$host").exe" "$(basename "$out")") ;;
    esac
}

sample_ns() {
    printf '%s\n' "$1" | awk '/^fft16384 / { print $2 }'
}

denormal_of() {
    printf '%s\n' "$1" | awk '/^denormal / { print $2 }'
}

median_range() {
    printf '%s\n' "$@" | sort -n | awk '
        { v[NR] = $1 }
        END {
            if (NR % 2) med = v[(NR + 1) / 2]
            else med = (v[NR / 2] + v[NR / 2 + 1]) / 2
            printf "median %.0f ns range %.0f to %.0f samples %d\n", med, v[1], v[NR], NR
        }'
}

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

link_host "$root/$rust_lib" "$work/fft_host_rust" "" bae_fft_f64
echo "rust library bytes $(wc -c < "$rust_lib")"

if [ "${BLOOD:-0}" = skip ]; then
    rust_out=$(run_host "$work/fft_host_rust" "$root/$rust_dir" "$work/rust.bin")
    printf '%s\n' "$rust_out"
    echo "Blood skipped: ${BLOOD_SKIP:-no reason given}"
    exit 0
fi
if [ "${BLOOD:-0}" != 1 ]; then
    rust_out=$(run_host "$work/fft_host_rust" "$root/$rust_dir" "$work/rust.bin")
    printf '%s\n' "$rust_out"
    echo "Rust FFT host finished. Set BLOOD=1 to build and compare the Blood library."
    exit 0
fi

blood_ver=$(blood --version)
case $blood_ver in
    "blood 0.0.26 "*) ;;
    *) echo "need Blood 0.0.26, got: $blood_ver" >&2; exit 1 ;;
esac
echo "$blood_ver"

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
link_host "$blood_out/$blood_name" "$work/fft_host_blood" "-DBAE_FFT_BLOOD" \
    bae_fft_f64 blood_thread_enter blood_thread_leave blood_last_trap_code
echo "blood library bytes $(wc -c < "$blood_out/$blood_name")"

# Warm each host once, then interleave six timed samples on this machine.
run_host "$work/fft_host_rust" "$root/$rust_dir" "$work/rust.bin" >/dev/null
run_host "$work/fft_host_blood" "$blood_out" "$work/blood.bin" >/dev/null

rust_den=
blood_den=
rust_ns=
blood_ns=
i=1
while [ "$i" -le 6 ]; do
    rust_run=$(run_host "$work/fft_host_rust" "$root/$rust_dir" "$work/rust.bin")
    blood_run=$(run_host "$work/fft_host_blood" "$blood_out" "$work/blood.bin")
    printf 'sample %d rust\n%s\n' "$i" "$rust_run"
    printf 'sample %d blood\n%s\n' "$i" "$blood_run"
    rust_den=$(denormal_of "$rust_run")
    blood_den=$(denormal_of "$blood_run")
    rust_ns="$rust_ns $(sample_ns "$rust_run")"
    blood_ns="$blood_ns $(sample_ns "$blood_run")"
    i=$((i + 1))
done

echo "rust denormal $rust_den"
echo "blood denormal $blood_den"
if [ "$rust_den" != "$blood_den" ]; then
    echo "denormal handling differs: rust $rust_den, blood $blood_den" >&2
    exit 1
fi

# shellcheck disable=SC2086
echo "rust fft16384 $(median_range $rust_ns)"
# shellcheck disable=SC2086
echo "blood fft16384 $(median_range $blood_ns)"

# shellcheck disable=SC2086
if [ "$windows" = 1 ]; then
    # shellcheck disable=SC2086
    "$cc" -std=c11 -O2 tests/fft_cmp.c $math -o "$(win_path "$work/fft_cmp.exe")"
    "$work/fft_cmp.exe" "$work/rust.bin" "$work/blood.bin" 1e-9
else
    # shellcheck disable=SC2086
    "$cc" -std=c11 -O2 tests/fft_cmp.c $math -o "$work/fft_cmp"
    "$work/fft_cmp" "$work/rust.bin" "$work/blood.bin" 1e-9
fi
