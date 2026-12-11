#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Copy otaripper, the payload extractor that high-speed flash runs as
# /system/bin/otaripper, into prebuilt/otaripper (not in git).
#
# usage: tools/import-otaripper.sh [FILE]
#
# Without FILE, takes the build that Khargosxh18 ships in
# twrp_device_tree_peridot at $REV and checks its sha256. PERIDOT_TREE names
# the clone (default: ~/twrp_device_tree_peridot).
# Source: https://github.com/khargosxh18/otaripper
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
PERIDOT=${PERIDOT_TREE:-$HOME/twrp_device_tree_peridot}
REV=cd91ed831091bfb6f79be19d379cf6d68303ad6e
SHA256=cd3b7433d2d3e1faf6ef077e47813c88a7de1b69ac07f881fac6199428a4b5f4
OUT=$TREE/prebuilt/otaripper
BIN=recovery/root/system/bin/otaripper

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

if [ $# -gt 0 ]; then
    src=$(readlink -f "$1")
    cp "$src" "$tmp"
else
    git -C "$PERIDOT" cat-file -e "$REV^{commit}" 2>/dev/null || {
        echo "no commit $REV in $PERIDOT: clone" \
             "https://github.com/khargosxh18/twrp_device_tree_peridot or set PERIDOT_TREE" >&2
        exit 1
    }
    src="$PERIDOT at $REV"
    git -C "$PERIDOT" show "$REV:$BIN" > "$tmp"
    echo "$SHA256  $tmp" | sha256sum -c --quiet - ||
        { echo "otaripper at $REV does not match sha256 $SHA256" >&2; exit 1; }
fi

# The recovery has only the bionic loader: take a static aarch64 build.
elf=$(readelf -hl "$tmp" 2>/dev/null) || { echo "$src is not an ELF file" >&2; exit 1; }
grep -q 'Machine:[[:space:]]*AArch64' <<<"$elf" || { echo "$src is not an aarch64 binary" >&2; exit 1; }
if grep -q INTERP <<<"$elf"; then
    echo "$src is dynamically linked" >&2
    exit 1
fi

rm -rf "$OUT"
install -D -m 0755 "$tmp" "$OUT/$BIN"
{
    echo "source: $src"
    (cd "$OUT" && sha256sum "$BIN")
} > "$OUT/PROVENANCE"

echo "imported otaripper into $OUT/$BIN"
