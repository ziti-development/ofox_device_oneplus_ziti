#
# SPDX-License-Identifier: Apache-2.0
#
# stock: OxygenOS (variants/stock/BoardConfig.mk).
#

# No vendor_boot: the recovery is boot.img, and the stock vendor_boot stays
PRODUCT_BUILD_VENDOR_BOOT_IMAGE := false

# Virtual A/B without compression, as OxygenOS (ro.virtual_ab.enabled, no
# snapuserd in its ramdisks), in place of launch_with_vendor_ramdisk.mk and
# vabc_features.mk
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/launch.mk)

# Recovery init: the LineageOS 5.4 one (the stock kernel has the same USB and
# boot device names and is started with the same bootloader arguments), and
# the stock ADSP module loading
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/variants/lineage-5.4/init.qcom.recovery.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.qcom.recovery.rc \
    $(LOCAL_PATH)/variants/stock/init.recovery.stock.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.recovery.stock.rc
