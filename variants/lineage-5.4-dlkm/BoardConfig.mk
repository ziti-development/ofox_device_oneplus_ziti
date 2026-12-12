#
# SPDX-License-Identifier: Apache-2.0
#
# lineage-5.4-dlkm: LineageOS-based ROMs on the 5.4 kernel with vendor_dlkm,
# from the pjgowtham device trees (SOURCES). Overrides the lineage-6.12
# values of BoardConfig.mk where those trees differ.
#

AB_OTA_PARTITIONS := \
    boot \
    dtbo \
    odm \
    product \
    system \
    system_ext \
    vbmeta \
    vbmeta_system \
    vbmeta_vendor \
    vendor \
    vendor_boot \
    vendor_dlkm

BOARD_ONEPLUS_DYNAMIC_PARTITIONS_PARTITION_LIST := odm product system system_ext vendor vendor_dlkm

include $(DEVICE_PATH)/variants/lineage-5.4-kernel.mk

TARGET_RECOVERY_FSTAB_GENRULE := gen_fstab_ziti_recovery_lineage_5_4_dlkm
