#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Copy the recovery blobs into prebuilt/recovery/root (not in git):
# - recovery-blobs.txt from the LineageOS vendor tree (decryption);
# - recovery-stock-blobs.txt from a stock OxygenOS dump (HALs that LineageOS
#   builds from source, such as boot control).
#
# usage: tools/import-blobs.sh [LINEAGE_TOP]   (default: /nvme/lunaris)
#        STOCK_DUMP=DIR overrides the stock dump (default below)
#
# Reads both sources only. Fails if a listed blob is missing, or if a listed
# binary needs a library from its source's vendor/lib64 that neither list
# names.
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
LINEAGE_TOP=${1:-${LINEAGE_TOP:-/nvme/lunaris}}
SRC=$LINEAGE_TOP/vendor/oneplus/sm8350-common/proprietary
STOCK=${STOCK_DUMP:-/harddrive/Amit/android/oxygenos/2001_a63311111e324e88ad1cd70ec52b7da3}
OUT=$TREE/prebuilt/recovery/root
LIST=$TREE/recovery-blobs.txt
STOCK_LIST=$TREE/recovery-stock-blobs.txt

[ -d "$SRC/vendor" ] || { echo "no LineageOS vendor tree at $SRC" >&2; exit 1; }
[ -d "$STOCK/vendor" ] || { echo "no stock dump at $STOCK (set STOCK_DUMP)" >&2; exit 1; }

entries() { sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$1"; }
lineage_entries=$(entries "$LIST")
stock_entries=$(entries "$STOCK_LIST")

fail=0
listed_libs=" "
check_present() { # SRC ENTRIES
    local e s
    for e in $2; do
        s=${e%%:*}
        [ -f "$1/$s" ] || { echo "missing in $1: $s" >&2; fail=1; }
        case "$s" in vendor/lib64/*) listed_libs="$listed_libs${s#vendor/lib64/} " ;; esac
    done
}
check_present "$SRC" "$lineage_entries"
check_present "$STOCK" "$stock_entries"
[ "$fail" = 0 ] || exit 1

# Every vendor/lib64 library a listed file needs must be listed too.
check_needed() { # SRC ENTRIES
    local e s lib
    for e in $2; do
        s=${e%%:*}
        case "$s" in *.xml|*.rc|*.conf) continue ;; esac
        for lib in $(readelf -d "$1/$s" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
            [ -f "$1/vendor/lib64/$lib" ] || continue
            case "$listed_libs" in
                *" $lib "*) ;;
                *) echo "$s needs vendor/lib64/$lib, which no blob list names" >&2; fail=1 ;;
            esac
        done
    done
}
check_needed "$SRC" "$lineage_entries"
check_needed "$STOCK" "$stock_entries"
[ "$fail" = 0 ] || exit 1

rm -rf "$OUT"
install_entries() { # SRC ENTRIES
    local e s d
    for e in $2; do
        s=${e%%:*}; d=${e#*:}
        install -D -m 0644 "$1/$s" "$OUT/$d"
        case "$d" in system/bin/*|vendor/bin/*) chmod 0755 "$OUT/$d" ;; esac
    done
}
install_entries "$SRC" "$lineage_entries"
install_entries "$STOCK" "$stock_entries"

{
    echo "source: $SRC"
    vt=$LINEAGE_TOP/vendor/oneplus/sm8350-common
    echo "vendor tree: $(git -C "$vt" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "vendor tree uncommitted changes: $(git -C "$vt" status --porcelain 2>/dev/null | wc -l)"
    echo "stock dump: $STOCK"
    echo "stock vendor fingerprint: $(sed -n 's/^ro.vendor.build.fingerprint=//p' "$STOCK/vendor/build.prop")"
    (cd "$OUT" && find . -type f | sort | sed 's|^\./||' | xargs sha256sum)
} > "$TREE/prebuilt/BLOBS"

echo "imported $(echo "$lineage_entries" | wc -l) LineageOS and $(echo "$stock_entries" | wc -l) stock blobs into $OUT"
