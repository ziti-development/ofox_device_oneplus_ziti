#
# SPDX-License-Identifier: Apache-2.0
#
# OrangeFox recovery for the OnePlus Nord CE 3 5G (ziti, CPH2569).
#
# The first part repeats the LineageOS device tree
# (device/oneplus/ziti/BoardConfigCommon.mk and
# device/oneplus/ziti/BoardConfig.mk) with the same values, because the
# vendor_boot built here is the one the ROM boots with. tools/check-sync.py
# compares every variable; change them in the LineageOS tree first.
#

DEVICE_PATH := device/oneplus/ziti

# The ROM this recovery is for (variant.mk). The values below are those of
# the default, lineage-6.12; variants/<variant>/BoardConfig.mk, included at
# the end, overrides them for the others.
include $(DEVICE_PATH)/variant.mk
# For Android.bp: select(soong_config_variable("ziti", "variant"), ...)
$(call soong_config_set,ziti,variant,$(ZITI_VARIANT))

#
# LineageOS device tree
#

# A/B
AB_OTA_UPDATER := true

AB_OTA_PARTITIONS += \
    boot \
    dtbo \
    odm \
    product \
    system \
    system_dlkm \
    system_ext \
    vbmeta \
    vbmeta_system \
    vbmeta_vendor \
    vendor \
    vendor_boot \
    vendor_dlkm

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-2a-dotprod
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_VARIANT := cortex-a76

TARGET_2ND_ARCH := arm
# LineageOS: armv8-2a. The OrangeFox build/make lists cortex-a76 as ARMv8-A
# only for the 32-bit arch and rejects armv8-2a (combo/TARGET_linux-arm.mk).
TARGET_2ND_ARCH_VARIANT := armv8-a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := cortex-a76

# Bootloader
TARGET_BOOTLOADER_BOARD_NAME := lahaina

# Encryption
PLATFORM_VERSION := 99.87.36
PLATFORM_VERSION_LAST_STABLE := $(PLATFORM_VERSION)
PLATFORM_SECURITY_PATCH := 2099-12-31
VENDOR_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH)
BOOT_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH)

# Kernel
BOARD_BOOT_HEADER_VERSION := 3
BOARD_KERNEL_BASE := 0x00000000
BOARD_KERNEL_CMDLINE := \
    androidboot.boot_devices=soc/1d84000.ufshc \
    androidboot.hardware=qcom \
    androidboot.load_modules_parallel=true \
    androidboot.memcg=1 \
    androidboot.usbcontroller=a600000.dwc3 \
    cgroup.memory=nokmem,nosocket \
    loop.max_part=7 \
    pcie_ports=compat \
    ip6table_raw.raw_before_defrag=1 \
    iptable_raw.raw_before_defrag=1
BOARD_KERNEL_IMAGE_NAME := Image
BOARD_KERNEL_PAGESIZE := 4096
BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_MKBOOTIMG_ARGS += --header_version $(BOARD_BOOT_HEADER_VERSION)
BOARD_RAMDISK_USE_LZ4 := true

# Platform
BOARD_USES_QCOM_HARDWARE := true
TARGET_BOARD_PLATFORM := lahaina

# Metadata
BOARD_USES_METADATA_PARTITION := true

# Partitions
BOARD_BOOTIMAGE_PARTITION_SIZE := 201326592
BOARD_DTBOIMG_PARTITION_SIZE := 25165824
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE := 201326592
BOARD_ONEPLUS_DYNAMIC_PARTITIONS_PARTITION_LIST := odm product system system_dlkm system_ext vendor vendor_dlkm
BOARD_ONEPLUS_DYNAMIC_PARTITIONS_SIZE := 14491320320 # BOARD_SUPER_PARTITION_SIZE - 4MB
BOARD_SUPER_PARTITION_GROUPS := oneplus_dynamic_partitions
BOARD_SUPER_PARTITION_SIZE := 14495514624
BOARD_FLASH_BLOCK_SIZE := 262144 # (BOARD_KERNEL_PAGESIZE * 64)
# The vendor partition, as LineageOS. The recovery builds no vendor image,
# but without this AOSP makes the ramdisk's /vendor a symlink to
# /system/vendor (system/core/rootdir/create_root_structure.mk), and the
# recovery ramdisk step cannot copy that symlink over recovery/root/vendor,
# where the recovery's own vendor files are installed.
TARGET_COPY_OUT_VENDOR := vendor
# Not repeated: the other TARGET_COPY_OUT_* and the image file system types.
# They describe the ROM images; the recovery builds none of them and mounts
# the partitions through lineage/fstab.default.

# Display
TARGET_SCREEN_DENSITY := 420

# Recovery
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
TARGET_RECOVERY_FSTAB_GENRULE := gen_fstab_ziti_recovery
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
TARGET_RECOVERY_UI_MARGIN_HEIGHT := 103
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true

# Security
BOOT_SECURITY_PATCH := 2025-06-01
VENDOR_SECURITY_PATCH := $(BOOT_SECURITY_PATCH)

#
# Kernel: the ROM's prebuilt ACK 6.12 kernel (device/oneplus/ziti-kernel)
#
# tools/import-kernel.sh copies the kernel image, the DTB, the dtbo image and
# the vendor_boot ramdisk modules with their lists from the LineageOS tree's
# ziti-kernel (or, to try a kernel, from a ziti_dist) into prebuilt/kernel
# (not in git) and records where they came from.
#

ifeq ($(ZITI_VARIANT),lineage-6.12)
ZITI_KERNEL_DIR := $(DEVICE_PATH)/prebuilt/kernel

ifeq ($(wildcard $(ZITI_KERNEL_DIR)/PROVENANCE),)
$(error ziti: no kernel in $(ZITI_KERNEL_DIR). Run $(DEVICE_PATH)/tools/import-kernel.sh)
endif

TARGET_PREBUILT_KERNEL := $(ZITI_KERNEL_DIR)/Image
BOARD_PREBUILT_DTBIMAGE_DIR := $(ZITI_KERNEL_DIR)/dtb
ifneq ($(wildcard $(ZITI_KERNEL_DIR)/dtbo.img),)
BOARD_PREBUILT_DTBOIMAGE := $(ZITI_KERNEL_DIR)/dtbo.img
endif

BOARD_VENDOR_RAMDISK_KERNEL_MODULES := $(sort $(wildcard $(ZITI_KERNEL_DIR)/vendor_ramdisk/*.ko))
BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD := $(strip $(shell cat $(ZITI_KERNEL_DIR)/vendor_ramdisk/modules.load))
BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD := $(strip $(shell cat $(ZITI_KERNEL_DIR)/vendor_ramdisk/modules.load.recovery))
# Installed as Kleaf signed them, as in the ROM's vendor_boot
BOARD_DO_NOT_STRIP_VENDOR_RAMDISK_MODULES := true
endif # lineage-6.12

#
# Recovery
#

# prebuilt/recovery/root holds the decryption blobs (tools/import-blobs.sh),
# prebuilt/otaripper the high-speed flash extractor (tools/import-otaripper.sh)
TARGET_RECOVERY_DEVICE_DIRS += \
    $(DEVICE_PATH) \
    $(DEVICE_PATH)/prebuilt \
    $(DEVICE_PATH)/prebuilt/otaripper
ifeq ($(wildcard $(DEVICE_PATH)/prebuilt/otaripper/PROVENANCE),)
$(warning ziti: no otaripper, high-speed flash will fail. Run $(DEVICE_PATH)/tools/import-otaripper.sh)
endif

TARGET_OTA_ASSERT_DEVICE := ziti,OP5953L1
TARGET_NO_BOOTLOADER := true

# Decryption: FBE v2 with wrapped keys and metadata encryption, as in
# lineage/fstab.default. Keymaster 4.1 and gatekeeper run from the stock
# vendor blobs.
BOARD_USES_QCOM_FBE_DECRYPTION := true
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
TW_USE_FSCRYPT_POLICY := 2
# Decrypt with the recovery's fstab (no checkpoint=fs, Android.bp) instead of
# the ROM's /vendor/etc/fstab.default, which has the same entries.
TW_SKIP_ADDITIONAL_FSTAB := true
TW_OVERRIDE_SYSTEM_PROPS := "ro.build.version.release;ro.build.version.security_patch;ro.vendor.build.security_patch"
TW_OVERRIDE_PROPS_ADDITIONAL_PARTITIONS := /vendor

#
# libsysutils: the recovery binary links it when built with
# TW_INCLUDE_FBE_METADATA_DECRYPT, but bootable/recovery copies it into the
# ramdisk only together with logd (prebuilt/Android.mk). Without it the
# recovery exits at once ("Service 'recovery' exited with status 1").
TARGET_RECOVERY_DEVICE_MODULES += \
    android.hardware.gatekeeper@1.0 \
    android.hardware.keymaster@4.0 \
    android.hardware.keymaster@4.1 \
    libion \
    libsysutils \
    libxml2
RECOVERY_LIBRARY_SOURCE_FILES += \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.gatekeeper@1.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.keymaster@4.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.keymaster@4.1.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libion.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libsysutils.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libxml2.so

# Display: panel0 backlight with the 0-4095 range of the Ziti panels
TW_BRIGHTNESS_PATH := "/sys/class/backlight/panel0-backlight/brightness"
TW_MAX_BRIGHTNESS := 4095
# Default about 10%: 1200 was found too bright on the device.
TW_DEFAULT_BRIGHTNESS := 400
TW_THEME := portrait_hdpi

# Battery: read /sys/class/power_supply/battery (oplus_chg) directly. The
# recovery has no health HAL, and without one it shows 100% and charging.
TW_USE_LEGACY_BATTERY_SERVICES := true

# Tools
# logcat and logd in the recovery, for adb logcat while debugging
TWRP_INCLUDE_LOGCAT := true
TARGET_USES_LOGD := true
TW_INCLUDE_FASTBOOTD := true
TW_INCLUDE_LPDUMP := true
TW_INCLUDE_LPTOOLS := true
TW_INCLUDE_REPACKTOOLS := true
TW_INCLUDE_RESETPROP := true
TW_INCLUDE_LIBRESETPROP := true

# Misc
RECOVERY_SDCARD_ON_DATA := true
TARGET_RECOVERY_QCOM_RTC_FIX := true
TW_EXCLUDE_APEX := true
TW_EXTRA_LANGUAGES := true
TW_DEFAULT_LANGUAGE := en
TW_USE_TOOLBOX := true
TW_DEVICE_VERSION := ziti

#
# Variant overrides (variant.mk)
#
ifneq ($(ZITI_VARIANT),lineage-6.12)
include $(DEVICE_PATH)/variants/$(ZITI_VARIANT)/BoardConfig.mk
endif
