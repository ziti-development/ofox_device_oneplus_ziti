#
# SPDX-License-Identifier: Apache-2.0
#
# Values marked "LineageOS" follow device/oneplus/{sm8350-common/common.mk,
# ziti/device.mk}; tools/check-sync.py compares them.
#

LOCAL_PATH := device/oneplus/ziti

# Virtual A/B (LineageOS)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/launch_with_vendor_ramdisk.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/vabc_features.mk)

# Storage (LineageOS)
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

# API levels (LineageOS)
BOARD_SHIPPING_API_LEVEL := 30
PRODUCT_SHIPPING_API_LEVEL := $(BOARD_SHIPPING_API_LEVEL)

# Dynamic partitions (LineageOS)
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Screen (LineageOS)
TARGET_SCREEN_HEIGHT := 2400
TARGET_SCREEN_WIDTH := 1080

# Boot control: the stock QTI HAL from recovery-stock-blobs.txt (as the dodge
# tree ships its stock HAL), not hardware/qcom-caf/bootctrl built here: its
# gpt-utils needs generated_kernel_headers, which vendor/twrp makes only by
# running headers_install on a kernel source tree, and this tree has a
# prebuilt kernel. The QTI HAL sets the slot attributes in the GPT that the
# bootloader reads; the AOSP default HAL does not.

# fastbootd, without a fastboot HAL: fastbootd runs without one (no OEM
# commands). LineageOS ships android.hardware.fastboot@1.1-impl.custom from
# hardware/lineage/interfaces, which OrangeFox does not have. The AOSP example
# HAL is not a substitute: its device manifest fragment lands in the recovery
# framework manifest, hwservicemanager then fails to parse it and exits, and
# without hwservicemanager.ready the decryption services (qseecomd, Keymaster
# 4.1) never start.
PRODUCT_PACKAGES += \
    fastbootd

# Decryption (device/qcom/twrp-common)
PRODUCT_PACKAGES += \
    qcom_decrypt \
    qcom_decrypt_fbe

# First-stage fstab in the vendor_boot ramdisk (LineageOS
# fstab.default.vendor_ramdisk). The vendor_boot this tree builds is also the
# one the ROM boots with, so it carries the ROM's first-stage fstab.
PRODUCT_PACKAGES += \
    fstab.default.vendor_ramdisk

# Recovery init files from the LineageOS tree (installed where LineageOS
# installs their recovery variants)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/lineage/init.qcom.recovery.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.qcom.recovery.rc \
    $(LOCAL_PATH)/lineage/init.oplus.hw.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.oplus.hw.rc

# Device node permissions from the LineageOS tree. qseecomd drops to the
# system user, and its RPMB listener opens the UFS RPMB node
# /dev/0:0:0:49476; without these rules the node stays root-only, the
# Keymaster TA cannot check its rollback-resistant keys, and the metadata
# key fails to load (begin returns INCOMPATIBLE_BLOCK_MODE).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/lineage/ueventd.qcom.rc:$(TARGET_COPY_OUT_RECOVERY)/root/vendor/etc/ueventd.rc

# Task profiles for the recovery. AOSP installs task_profiles.json only to
# the system partition; without it logd aborts at start (no
# SCHED_SP_BACKGROUND profile) and there is no logcat.
PRODUCT_COPY_FILES += \
    system/core/libprocessgroup/profiles/task_profiles.json:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/task_profiles.json

PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)
