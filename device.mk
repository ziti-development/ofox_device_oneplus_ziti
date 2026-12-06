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

# Boot control: the QTI HAL, as in LineageOS. It sets the slot attributes in
# the GPT that the bootloader reads; the AOSP default HAL does not. Needs
# hardware/qcom-caf/bootctrl (see ORANGEFOX.md).
PRODUCT_PACKAGES += \
    android.hardware.boot-service.qti.recovery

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

PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)
