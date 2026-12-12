#
# SPDX-License-Identifier: Apache-2.0
#
# lineage-5.4-dlkm: files from the pjgowtham device trees (SOURCES), in place
# of the lineage-6.12 ones in device.mk.
#

# The 5.4 recovery init: USB peripheral mode through the UDC's parent and
# /dev/block/bootdevice from androidboot.bootdevice
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/variants/lineage-5.4-dlkm/init.qcom.recovery.rc:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/init/init.qcom.recovery.rc
