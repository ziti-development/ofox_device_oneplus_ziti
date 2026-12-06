#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Import the ACK 6.12 kernel for ziti into prebuilt/kernel (not in git).
#
# usage: tools/import-kernel.sh --build      build ziti_dist, then import it
#        tools/import-kernel.sh DIST         import an existing ziti_dist
#
# LINEAGE_TOP (default /nvme/lunaris) is the LineageOS tree that holds the
# kernel platform tree at kernel/platform/kernel-6.12. --build runs the same
# Kleaf target and stamp settings as vendor/lineage/build/tasks/kernel.mk,
# into prebuilt/dist.
#
# Imported: Image, the dist's *.dtb, dtbo.img packed from the dist's *.dtbo
# (only when the dist has overlays), and the vendor_boot ramdisk
# modules named in vendor_ramdisk.modules.load{,.recovery}. PROVENANCE records
# the kernel release, the kernel repository revisions and SHA-256 sums;
# tools/check-sync.py compares it with the kernel tree.
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
FOX_TOP=$(cd "$TREE/../../.." && pwd)
LINEAGE_TOP=${LINEAGE_TOP:-/nvme/lunaris}
PLAT=$LINEAGE_TOP/kernel/platform/kernel-6.12
OUT=$TREE/prebuilt/kernel
MKDTBOIMG=$FOX_TOP/system/libufdt/utils/src/mkdtboimg.py
# Every repository ziti_dist is built from: ACK, the AOSP build, the CLO SoC
# layer and techpacks with their build rules, the workspace glue
# (vendor/qcom/sm7325) and the Qualcomm and OnePlus device trees and modules.
KERNEL_REPOS="common build/kernel build/bazel_common_rules soc-repo qcom/opensource/devicetree
    vendor/qcom/opensource/display-drivers vendor/qcom/opensource/mm-drivers
    vendor/qcom/opensource/graphics-kernel vendor/qcom/opensource/graphics-devicetree
    vendor/qcom/opensource/securemsm-kernel
    vendor/qcom/sm7325 vendor/qcom/sm7325-devicetrees
    vendor/oplus/sm7325 vendor/oplus/sm7325-devicetrees vendor/oplus/sm7325-kernel"

die() { echo "import-kernel: $*" >&2; exit 1; }

[ $# = 1 ] || die "usage: $0 --build | DIST"
built=no
if [ "$1" = --build ]; then
    DIST=$TREE/prebuilt/dist
    manifest=$TREE/prebuilt/kernel-manifest.xml
    mkdir -p "$TREE/prebuilt"
    (cd "$LINEAGE_TOP" && python3 device/oneplus/sm8350-common/kernel/gen-kleaf-manifest.py 6.12) > "$manifest"
    rm -rf "$DIST"
    (cd "$PLAT" && ./tools/bazel run --repo_manifest="$PLAT:$manifest" --config=stamp \
        --cpu=arm64 //vendor/oplus/sm7325-kernel/ziti:ziti_dist -- --destdir="$DIST")
    built=yes
else
    DIST=$(cd "$1" && pwd)
fi

cd "$DIST"
[ -s Image ] || die "$DIST: no Image"
dtbs=$(ls *.dtb 2>/dev/null || true)
[ -n "$dtbs" ] || die "$DIST: no *.dtb"
for l in vendor_ramdisk.modules.load vendor_ramdisk.modules.load.recovery; do
    [ -s "$l" ] || die "$DIST: no $l (kernel integration older than the vendor_boot lists?)"
done

release=$(strings Image | sed -n 's/^Linux version \([^ ]*\) .*/\1/p' | head -1)
[ -n "$release" ] || die "cannot read the kernel release from Image"

# Ramdisk modules: present, dependencies listed first, same release as Image
for l in vendor_ramdisk.modules.load vendor_ramdisk.modules.load.recovery; do
    seen=" "
    while read -r m; do
        [ -f "$m" ] || die "$l: $m is not in the dist"
        vm=$(modinfo -F vermagic "$m" | awk '{print $1}')
        [ "$vm" = "$release" ] || die "$m: vermagic $vm, Image is $release"
        for d in $(modinfo -F depends "$m" | tr ',' ' '); do
            case "$seen" in *" $d.ko "*) ;; *) die "$l: $m needs $d.ko listed before it" ;; esac
        done
        seen="$seen$m "
    done < "$l"
done

rm -rf "$OUT"
mkdir -p "$OUT/dtb" "$OUT/vendor_ramdisk"
cp Image "$OUT/"
cp $dtbs "$OUT/dtb/"
cp vendor_ramdisk.modules.load "$OUT/vendor_ramdisk/modules.load"
cp vendor_ramdisk.modules.load.recovery "$OUT/vendor_ramdisk/modules.load.recovery"
for m in $(sort -u vendor_ramdisk.modules.load vendor_ramdisk.modules.load.recovery); do
    cp "$m" "$OUT/vendor_ramdisk/"
done
dtbos=$(ls *.dtbo 2>/dev/null || true)
if [ -n "$dtbos" ]; then
    python3 "$MKDTBOIMG" create "$OUT/dtbo.img" --page_size=4096 $dtbos
fi

{
    echo "release: $release"
    echo "dist: $DIST"
    echo "built by import-kernel.sh: $built"
    echo "dtbo entries: $(echo $dtbos | wc -w)"
    for r in $KERNEL_REPOS; do
        echo "repo: $r $(git -C "$PLAT/$r" rev-parse HEAD) $(git -C "$PLAT/$r" status --porcelain | wc -l)"
    done
    (cd "$OUT" && find . -type f ! -name PROVENANCE | sort | sed 's|^\./||' | xargs sha256sum)
} > "$OUT/PROVENANCE.tmp"
mv "$OUT/PROVENANCE.tmp" "$OUT/PROVENANCE"

echo "imported $release from $DIST into $OUT"
[ "$built" = yes ] || echo "note: $DIST was not built by this script; PROVENANCE records the current kernel tree revisions"
