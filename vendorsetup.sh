#
# SPDX-License-Identifier: Apache-2.0
#
# OrangeFox build settings for ziti. Sourced by build/envsetup.sh.
#
# ZITI_VARIANT picks the ROM the recovery is for (variant.mk): lineage-6.12
# (default), lineage-5.4, lineage-5.4-dlkm or stock. Export it before
# sourcing build/envsetup.sh, and source it again after changing it.
#
# Not set on purpose (OrangeFox defaults keep them off): FOX_PATCH_VBMETA_FLAG,
# OF_DISABLE_DM_VERITY*, OF_FORCE_DISABLE_*. The recovery does not patch AVB,
# DM-verity or forced encryption. tools/check-sync.py fails if one is enabled.
#

FDEVICE="ziti"

fox_get_target_device() {
    local chkdev
    chkdev=$(echo "$BASH_SOURCE" | grep -w "$FDEVICE")
    if [ -n "$chkdev" ]; then
        FOX_BUILD_DEVICE="$FDEVICE"
    else
        chkdev=$(set | grep BASH_ARGV | grep -w "$FDEVICE")
        [ -n "$chkdev" ] && FOX_BUILD_DEVICE="$FDEVICE"
    fi
}

if [ -z "$1" -a -z "$FOX_BUILD_DEVICE" ]; then
    fox_get_target_device
fi

if [ "$1" = "$FDEVICE" -o "$FOX_BUILD_DEVICE" = "$FDEVICE" ]; then
    export ZITI_VARIANT=${ZITI_VARIANT:-lineage-6.12}
    case "$ZITI_VARIANT" in
        lineage-6.12|lineage-5.4|lineage-5.4-dlkm|stock) ;;
        *) echo "ziti: unknown ZITI_VARIANT '$ZITI_VARIANT'" >&2 ;;
    esac
    # Names the zip and image: OrangeFox-<version>_<variant>-...
    export FOX_VARIANT="$ZITI_VARIANT"

    # Virtual A/B. The recovery is in a header v3 vendor_boot (as the
    # LineageOS trees), except on stock, where it is in boot as OxygenOS keeps
    # it (variants/stock).
    export FOX_AB_DEVICE=1
    export FOX_VIRTUAL_AB_DEVICE=1
    if [ "$ZITI_VARIANT" = stock ]; then
        unset FOX_VENDOR_BOOT_RECOVERY
        # What FOX_VENDOR_BOOT_RECOVERY turns on for the other variants
        # (bootable/recovery/orangefox.mk), so that all build the same
        # feature set
        export FOX_VANILLA_BUILD=1
        export OF_NO_SPLASH_CHANGE=1
    else
        export FOX_VENDOR_BOOT_RECOVERY=1
    fi

    # Tools (nano is built from source by default; FOX_USE_NANO_EDITOR is
    # obsolete and stops the build)
    export FOX_USE_BASH_SHELL=1
    export FOX_USE_SED_BINARY=1
    export FOX_USE_TAR_BINARY=1
    export FOX_USE_XZ_UTILS=1
    export FOX_ASH_IS_BASH=1

    # Display: 1080x2412 panel, theme at 1080 px wide (1 theme px = 1 px).
    # Status bar as in the LineageOS overlays: 123 px high
    # (status_bar_height_portrait) and 70 px from either edge for the rounded
    # corners (rounded_corner_content_padding; status_bar_padding_start/end
    # are 0). The theme puts the right edge at 1060 - indent, so the right
    # indent is 70 - 20. The punch hole sits in the middle
    # (config_mainBuiltInDisplayCutout, x 505-575), so the clock may go left
    # or right but not in the centre (OF_CLOCK_POS 1).
    export OF_SCREEN_H=2400
    export OF_STATUS_H=123
    export OF_STATUS_INDENT_LEFT=70
    export OF_STATUS_INDENT_RIGHT=50
    export OF_CLOCK_POS=1
    export OF_ALLOW_DISABLE_NAVBAR=0

    # Device identity for zip asserts
    export FOX_TARGET_DEVICES="ziti,CPH2569,OP5953L1"
    export TARGET_DEVICE_ALT="CPH2569,OP5953L1"

    export FOX_BUILD_TYPE="Unofficial"
fi
