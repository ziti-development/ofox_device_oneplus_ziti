#
# SPDX-License-Identifier: Apache-2.0
#
# stock: OxygenOS. Overrides the lineage-6.12 values of BoardConfig.mk.
#
# OxygenOS keeps its recovery in boot.img, next to the kernel, and loads the
# kernel's DTB and first-stage modules from its own vendor_boot. This variant
# does the same: it builds only boot.img (the stock kernel with the recovery
# ramdisk) and leaves the stock vendor_boot on the device. The kernel comes
# from the stock boot.img (tools/import-rom-kernel.sh stock).
#

ZITI_KERNEL_DIR := $(DEVICE_PATH)/prebuilt/kernel-stock

ifeq ($(wildcard $(ZITI_KERNEL_DIR)/PROVENANCE),)
$(error ziti: no kernel in $(ZITI_KERNEL_DIR). Run $(DEVICE_PATH)/tools/import-rom-kernel.sh stock <OxygenOS OTA package or dump>)
endif

TARGET_PREBUILT_KERNEL := $(ZITI_KERNEL_DIR)/Image

# Recovery in boot.img, no vendor_boot (variants/stock/device.mk): the DTB,
# the vendor command line, the first-stage fstab and modules stay those of
# the stock vendor_boot.
BOARD_USES_RECOVERY_AS_BOOT := true
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT :=
BOARD_INCLUDE_DTB_IN_BOOTIMG :=
# The stock boot.img has an empty command line; the vendor one is in vendor_boot
BOARD_KERNEL_CMDLINE :=

# Boot header OS version and patch level: those of the stock boot.img. The
# TEE binds Keymaster keys to them, and OxygenOS boots with this boot.img's
# header once it is flashed. Newer values would upgrade the keys of /data
# past the stock boot.img; older ones would make Keymaster refuse them.
# mkbootimg takes the last value given, and BOARD_MKBOOTIMG_ARGS follows the
# build's own --os_version/--os_patch_level.
ZITI_STOCK_OS_VERSION := $(shell sed -n 's/^os_version //p' $(ZITI_KERNEL_DIR)/boot-header)
ZITI_STOCK_OS_PATCH_LEVEL := $(shell sed -n 's/^os_patch_level //p' $(ZITI_KERNEL_DIR)/boot-header)
ifeq ($(ZITI_STOCK_OS_VERSION)$(ZITI_STOCK_OS_PATCH_LEVEL),)
$(error ziti: no boot header values in $(ZITI_KERNEL_DIR)/boot-header; import the stock kernel again)
endif
BOARD_MKBOOTIMG_ARGS += --os_version $(ZITI_STOCK_OS_VERSION) --os_patch_level $(ZITI_STOCK_OS_PATCH_LEVEL)

# The ADSP modules the stock recovery loads from its boot ramdisk
# (prebuilt/kernel-stock/recovery/root/vendor/lib/modules), for the battery
TARGET_RECOVERY_DEVICE_DIRS += $(ZITI_KERNEL_DIR)

TARGET_RECOVERY_FSTAB_GENRULE := gen_fstab_ziti_recovery_stock

# Not overridden: AB_OTA_PARTITIONS and the dynamic partition list. The
# recovery builds no OTA package and no super image, and reads the layout of
# super (with the OxygenOS my_* partitions) from the device.
