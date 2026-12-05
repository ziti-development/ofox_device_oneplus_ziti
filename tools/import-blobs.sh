#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Copy the recovery decryption blobs listed in recovery-blobs.txt from the
# LineageOS vendor tree into prebuilt/recovery/root (not in git).
#
# usage: tools/import-blobs.sh [LINEAGE_TOP]   (default: /nvme/lunaris)
#
# Reads the vendor tree only. Fails if a listed blob is missing, or if a
# listed binary needs a library from vendor/lib64 that is not listed.
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
LINEAGE_TOP=${1:-${LINEAGE_TOP:-/nvme/lunaris}}
SRC=$LINEAGE_TOP/vendor/oneplus/sm8350-common/proprietary
OUT=$TREE/prebuilt/recovery/root
LIST=$TREE/recovery-blobs.txt

[ -d "$SRC/vendor" ] || { echo "no LineageOS vendor tree at $SRC" >&2; exit 1; }

entries=$(sed -e 's/#.*//' -e '/^[[:space:]]*$/d' "$LIST")

fail=0
listed_libs=" "
for e in $entries; do
    s=${e%%:*}
    [ -f "$SRC/$s" ] || { echo "missing in vendor tree: $s" >&2; fail=1; }
    case "$s" in vendor/lib64/*) listed_libs="$listed_libs${s#vendor/lib64/} " ;; esac
done
[ "$fail" = 0 ] || exit 1

# Every vendor/lib64 library a listed file needs must be listed too.
for e in $entries; do
    s=${e%%:*}
    for lib in $(readelf -d "$SRC/$s" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p'); do
        [ -f "$SRC/vendor/lib64/$lib" ] || continue
        case "$listed_libs" in
            *" $lib "*) ;;
            *) echo "$s needs vendor/lib64/$lib, which recovery-blobs.txt does not list" >&2; fail=1 ;;
        esac
    done
done
[ "$fail" = 0 ] || exit 1

rm -rf "$OUT"
for e in $entries; do
    s=${e%%:*}; d=${e#*:}
    install -D -m 0644 "$SRC/$s" "$OUT/$d"
    case "$d" in system/bin/*) chmod 0755 "$OUT/$d" ;; esac
done

{
    echo "source: $SRC"
    vt=$LINEAGE_TOP/vendor/oneplus/sm8350-common
    echo "vendor tree: $(git -C "$vt" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "vendor tree uncommitted changes: $(git -C "$vt" status --porcelain 2>/dev/null | wc -l)"
    (cd "$OUT" && find . -type f | sort | sed 's|^\./||' | xargs sha256sum)
} > "$TREE/prebuilt/BLOBS"

echo "imported $(echo "$entries" | wc -l) blobs into $OUT"
