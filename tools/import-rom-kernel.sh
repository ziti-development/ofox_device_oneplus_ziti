#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Import the kernel of a released ROM into prebuilt/kernel-VARIANT (not in
# git), for the build variants that do not run the ACK 6.12 kernel
# (variant.mk). The 6.12 variant imports its kernel with import-kernel.sh.
#
# usage: tools/import-rom-kernel.sh VARIANT SOURCE
#
#   VARIANT  lineage-5.4, lineage-5.4-dlkm or stock
#   SOURCE   a full A/B OTA package (payload.bin), or a directory holding
#            boot.img and vendor_boot.img (and dtbo.img, when there is one)
#
# The recovery runs the ROM's own kernel, so its images must come from the
# ROM build the device runs, and must be imported again after that ROM
# updates its kernel.
#
# lineage-5.4, lineage-5.4-dlkm: the recovery is the ROM's vendor_boot.
#   Imported: the kernel from boot.img, the DTB, the vendor command line and
#   the ramdisk modules with their load lists from vendor_boot.img, and
#   dtbo.img. The ROM's first-stage fstab must match the variant (with or
#   without vendor_dlkm).
# stock: the recovery is boot.img with the stock vendor_boot left in place.
#   Imported: the kernel, the boot header OS version and patch level (the
#   recovery's boot.img repeats them, see variants/stock/BoardConfig.mk) and
#   the modules the stock recovery loads from its boot ramdisk. vendor_boot.img
#   is only checked to be from the same build.
#
# PROVENANCE records the source, the kernel release and SHA-256 sums.
set -euo pipefail

TREE=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
FOX_TOP=$(cd "$TREE/../../.." && pwd)
UNPACK=$FOX_TOP/system/tools/mkbootimg/unpack_bootimg.py

die() { echo "import-rom-kernel: $*" >&2; exit 1; }
note() { echo "import-rom-kernel: $*" >&2; }

[ $# = 2 ] || die "usage: $0 lineage-5.4|lineage-5.4-dlkm|stock OTA.zip|DIR"
variant=$1
src=$(readlink -f "$2")
case "$variant" in
    lineage-5.4|lineage-5.4-dlkm|stock) ;;
    lineage-6.12) die "the 6.12 kernel is imported with tools/import-kernel.sh" ;;
    *) die "unknown variant $variant" ;;
esac
[ -f "$UNPACK" ] || die "no $UNPACK"
OUT=$TREE/prebuilt/kernel-$variant

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Images
mkdir "$work/img"
if [ -f "$src" ]; then
    parts="boot vendor_boot"
    unzip -l "$src" payload.bin >/dev/null 2>&1 || die "$src: no payload.bin (not an A/B OTA package)"
    python3 "$TREE/tools/payload-extract.py" "$src" "$work/img" $parts dtbo 2>/dev/null ||
        python3 "$TREE/tools/payload-extract.py" "$src" "$work/img" $parts
elif [ -d "$src" ]; then
    for i in boot vendor_boot dtbo; do
        [ -f "$src/$i.img" ] && cp "$src/$i.img" "$work/img/"
    done
else
    die "$src: no such file or directory"
fi
[ -f "$work/img/boot.img" ] || die "$src: no boot.img"
[ -f "$work/img/vendor_boot.img" ] || die "$src: no vendor_boot.img"

decompress() {
    case "$(head -c4 "$1" | od -An -tx1 | tr -d ' ')" in
        1f8b*) gzip -dc "$1" ;;
        02214c18|04224d18) lz4 -dc "$1" ;;
        *) cat "$1" ;;
    esac
}

unpack() { # IMAGE DIR: unpack the image, extract its ramdisk into DIR/root
    python3 "$UNPACK" --boot_img "$1" --out "$2" > "$2.info"
    local rd=$2/ramdisk
    [ -f "$rd" ] || rd=$2/vendor_ramdisk
    [ -f "$rd" ] || die "$1: no ramdisk"
    mkdir "$2/root"
    decompress "$rd" | (cd "$2/root" && cpio -idm --quiet --no-absolute-filenames)
}
info() { sed -n "s/^$1: //p" "$2.info" | head -1; }

unpack "$work/img/boot.img" "$work/boot"
unpack "$work/img/vendor_boot.img" "$work/vboot"
[ "$(info 'boot image header version' "$work/boot")" = 3 ] || die "boot.img is not header version 3"
[ "$(info 'vendor boot image header version' "$work/vboot")" = 3 ] || die "vendor_boot.img is not header version 3"

decompress "$work/boot/kernel" > "$work/Image.raw"
release=$(strings "$work/Image.raw" | sed -n 's/^Linux version \([0-9][^ ]*\) .*/\1/p' | head -1)
[ -n "$release" ] || die "cannot read the kernel release from boot.img"
case "$release" in 5.4.*) ;; *) die "boot.img runs $release, not a 5.4 kernel" ;; esac

check_vermagic() { # MODULE...
    local m vm
    for m in "$@"; do
        vm=$(modinfo -F vermagic "$m" | awk '{print $1}')
        [ "$vm" = "$release" ] || die "$(basename "$m"): vermagic $vm, the kernel is $release"
    done
}

rm -rf "$OUT"
mkdir -p "$OUT"
cp "$work/boot/kernel" "$OUT/Image"

if [ "$variant" = stock ]; then
    [ -e "$work/boot/root/system/bin/recovery" ] ||
        die "boot.img has no recovery: not a stock OxygenOS boot image"
    mods=$(ls "$work/boot/root/vendor/lib/modules/"*.ko 2>/dev/null || true)
    [ -n "$mods" ] || die "the stock boot ramdisk has no vendor/lib/modules"
    check_vermagic $mods
    mkdir -p "$OUT/recovery/root/vendor/lib/modules"
    cp $mods "$OUT/recovery/root/vendor/lib/modules/"
    # The stock vendor_boot stays on the device: it must come from the same
    # build, or its first-stage modules (msm_drm) would not load with this
    # kernel. Its lib/modules/5.4-gki holds modules built for a GKI kernel
    # release (5.4.254-g..., not -qgki); first-stage init fails to load them
    # and falls back to the top-level ones checked here.
    check_vermagic $(find "$work/vboot/root/lib/modules" -maxdepth 1 -name '*.ko')
    {
        echo "os_version $(info 'os version' "$work/boot")"
        echo "os_patch_level $(info 'os patch level' "$work/boot")"
    } > "$OUT/boot-header"
    grep -q '^os_version [0-9]' "$OUT/boot-header" && grep -q '^os_patch_level [0-9]' "$OUT/boot-header" ||
        die "cannot read the boot header OS version and patch level"
else
    fstab=$work/vboot/root/first_stage_ramdisk/system/etc/fstab.default
    [ -f "$fstab" ] || die "vendor_boot.img has no first-stage fstab.default"
    has_dlkm=no
    grep -q '^vendor_dlkm\s' "$fstab" && has_dlkm=yes
    case "$variant:$has_dlkm" in
        lineage-5.4:yes) die "the ROM mounts vendor_dlkm: use the lineage-5.4-dlkm variant" ;;
        lineage-5.4-dlkm:no) die "the ROM has no vendor_dlkm: use the lineage-5.4 variant" ;;
    esac
    cmp -s "$fstab" "$TREE/variants/$variant/fstab.default" ||
        note "the ROM's first-stage fstab differs from variants/$variant/fstab.default (checked against its tree); the recovery uses the latter"

    mkdir -p "$OUT/dtb" "$OUT/vendor_ramdisk"
    cp "$work/vboot/dtb" "$OUT/dtb/vendor_boot.dtb"
    info 'vendor command line args' "$work/vboot" > "$OUT/cmdline"
    [ -s "$OUT/cmdline" ] || die "vendor_boot.img has an empty command line"
    [ -f "$work/img/dtbo.img" ] && cp "$work/img/dtbo.img" "$OUT/"

    lm=$work/vboot/root/lib/modules
    if [ -d "$lm" ]; then
        [ -z "$(find "$lm" -mindepth 1 -type d)" ] || die "vendor_boot.img keeps modules in subdirectories of /lib/modules"
        mods=$(ls "$lm"/*.ko 2>/dev/null || true)
        if [ -n "$mods" ]; then
            check_vermagic $mods
            cp $mods "$OUT/vendor_ramdisk/"
        fi
        for l in modules.load modules.load.recovery; do
            if [ -f "$lm/$l" ]; then
                cp "$lm/$l" "$OUT/vendor_ramdisk/$l"
            else
                : > "$OUT/vendor_ramdisk/$l"
            fi
            while read -r m; do
                [ -f "$OUT/vendor_ramdisk/$m" ] || die "$l names $m, which vendor_boot.img does not have"
            done < "$OUT/vendor_ramdisk/$l"
        done
    else
        : > "$OUT/vendor_ramdisk/modules.load"
        : > "$OUT/vendor_ramdisk/modules.load.recovery"
    fi
fi

{
    echo "variant: $variant"
    echo "release: $release"
    echo "source: $src"
    [ -f "$src" ] && echo "source sha256: $(sha256sum "$src" | cut -d' ' -f1)"
    (cd "$work/img" && sha256sum *.img | sed 's/^/image: /')
    (cd "$OUT" && find . -type f ! -name 'PROVENANCE*' | sort | sed 's|^\./||' | xargs sha256sum)
} > "$OUT/PROVENANCE.tmp"
mv "$OUT/PROVENANCE.tmp" "$OUT/PROVENANCE"

echo "imported $release ($variant) from $src into $OUT"
