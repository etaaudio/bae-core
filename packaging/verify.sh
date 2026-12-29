#!/bin/sh
# shellcheck disable=SC2015   # [ a ] && [ b ] || fail: fail unless both hold, as meant
# Checks a folder of add-on files as ETA Player does before it loads one. SHA256SUMS.sig is codesign's detached
# signature of SHA256SUMS (packaging/sums.sh): a CodeDirectory that holds the SHA-256 of SHA256SUMS, and a CMS
# signature of that CodeDirectory by the certificate with this SHA-256 fingerprint. Then every file must match SHA256SUMS.
#   sh packaging/verify.sh dist AB:CD:...   (macOS, Linux, Git Bash on Windows; needs openssl)
# The format, for a player that checks it itself (all numbers big-endian; Apple's cs_blobs.h):
#   SHA256SUMS.sig  u32 0xfade0cc0, u32 length, u32 count, then count times (u32 type, u32 offset).
#                   Type 0 is the CodeDirectory blob, type 0x10000 the CMS blob (u32 0xfade0b01, u32 length, DER).
#   CodeDirectory   u32 0xfade0c02 at 0; hashOffset u32 at 16; nCodeSlots u32 at 28; codeLimit u32 at 32;
#                   hashSize u8 at 36 (32); hashType u8 at 37 (2, SHA-256); pageSize u8 at 39 (log2, 0: one page).
#                   Slot i at hashOffset + 32 i is the SHA-256 of page i of SHA256SUMS; codeLimit is its size.
#   The CMS signs the whole CodeDirectory blob (detached, SHA-256).
# SPDX-License-Identifier: MPL-2.0
set -eu
dir=$1 want=$(echo "$2" | tr -d ': ' | tr a-f A-F)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$dir"
fail() { echo "verify.sh: $*" >&2; exit 1; }
size() { wc -c < "$1" | tr -d ' '; }
u8() { od -An -tu1 -j "$2" -N 1 "$1" | tr -d ' '; }
u32() { od -An -tu1 -j "$2" -N 4 "$1" | awk 'NF == 4 { print (($1 * 256 + $2) * 256 + $3) * 256 + $4 }'; }
sha256() { openssl dgst -sha256 | sed 's/.* //'; }
# blob <offset> <magic> <out>: the blob of SHA256SUMS.sig at offset, checked for its magic and its bounds
blob() {
    [ "$1" -ge 0 ] && [ $(($1 + 8)) -le "$sig_size" ] && [ "$(u32 SHA256SUMS.sig "$1")" = "$2" ] || fail "SHA256SUMS.sig is damaged"
    len=$(u32 SHA256SUMS.sig $(($1 + 4)))
    [ "$len" -ge 8 ] && [ $(($1 + len)) -le "$sig_size" ] || fail "SHA256SUMS.sig is damaged"
    dd if=SHA256SUMS.sig of="$3" bs=1 skip="$1" count="$len" 2>/dev/null
}

[ -f SHA256SUMS.sig ] || fail "no SHA256SUMS.sig: these files are not signed"
sig_size=$(size SHA256SUMS.sig)
[ "$sig_size" -ge 12 ] && [ "$(u32 SHA256SUMS.sig 0)" = 4208856256 ] || fail "SHA256SUMS.sig is not codesign's signature"   # 0xfade0cc0
n=$(u32 SHA256SUMS.sig 8) cd_at='' cms_at='' i=0
[ "$n" -le 16 ] && [ $((12 + 8 * n)) -le "$sig_size" ] || fail "SHA256SUMS.sig is damaged"
while [ "$i" -lt "$n" ]; do
    case $(u32 SHA256SUMS.sig $((12 + 8 * i))) in
        0) cd_at=$(u32 SHA256SUMS.sig $((16 + 8 * i))) ;;
        65536) cms_at=$(u32 SHA256SUMS.sig $((16 + 8 * i))) ;;
    esac
    i=$((i + 1))
done
[ -n "$cd_at" ] && [ -n "$cms_at" ] || fail "SHA256SUMS.sig has no CodeDirectory or no signature (ad hoc?)"
blob "$cd_at" 4208856066 "$tmp/cd"    # 0xfade0c02
blob "$cms_at" 4208855809 "$tmp/cms"  # 0xfade0b01
dd if="$tmp/cms" of="$tmp/cms.der" bs=8 skip=1 2>/dev/null
[ -s "$tmp/cms.der" ] || fail "SHA256SUMS.sig has no signature (ad hoc?)"

# -noverify: ETA's certificate is self-signed, so it's trusted by its fingerprint, not by a chain.
openssl cms -verify -binary -inform DER -in "$tmp/cms.der" -content "$tmp/cd" -noverify -signer "$tmp/signer" -out /dev/null 2>"$tmp/err" ||
    { cat "$tmp/err" >&2; fail "SHA256SUMS.sig's signature doesn't match its CodeDirectory"; }
got=$(openssl x509 -in "$tmp/signer" -noout -fingerprint -sha256 | sed 's/.*=//' | tr -d ':')
[ "$got" = "$want" ] || fail "signed by $got, not $want"

cd_size=$(size "$tmp/cd") at=$(u32 "$tmp/cd" 16) slots=$(u32 "$tmp/cd" 28) limit=$(u32 "$tmp/cd" 32) log=$(u8 "$tmp/cd" 39)
[ "$(u8 "$tmp/cd" 36)" = 32 ] && [ "$(u8 "$tmp/cd" 37)" = 2 ] || fail "SHA256SUMS.sig's CodeDirectory isn't SHA-256"
[ "$limit" = "$(size SHA256SUMS)" ] || fail "SHA256SUMS is not the file that was signed"
if [ "$log" = 0 ]; then page=$limit; else page=$((1 << log)); fi
[ "$page" -gt 0 ] && [ "$slots" = $(((limit + page - 1) / page)) ] && [ $((at + 32 * slots)) -le "$cd_size" ] || fail "SHA256SUMS.sig is damaged"
i=0
while [ "$i" -lt "$slots" ]; do
    signed=$(od -An -tx1 -v -j $((at + 32 * i)) -N 32 "$tmp/cd" | tr -d ' \n')
    [ "$(dd if=SHA256SUMS bs="$page" skip="$i" count=1 2>/dev/null | sha256)" = "$signed" ] || fail "SHA256SUMS is not the file that was signed"
    i=$((i + 1))
done
if command -v sha256sum >/dev/null; then sha256sum -c SHA256SUMS; else shasum -a 256 -c SHA256SUMS; fi
