#
# SPDX-License-Identifier: Apache-2.0
#
# lineage-5.4: files from the ziti-resources device trees (SOURCES), in place
# of the lineage-6.12 ones in device.mk.
#

# First-stage fstab in the vendor_boot ramdisk, where the 6.12 variant's
# fstab.default module installs it (the vendor_boot this variant builds is
# also the one the ROM boots with)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/variants/lineage-5.4/fstab.default:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/system/etc/fstab.default

# The 5.4 recovery init: USB peripheral mode through the UDC's parent and
# /dev/block/bootdevice from androidboot.bootdevice
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/variants/lineage-5.4/init.qcom.recovery.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.qcom.recovery.rc
