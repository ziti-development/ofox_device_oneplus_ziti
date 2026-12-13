#
# SPDX-License-Identifier: Apache-2.0
#
# Kernel of the 5.4 kernel variants (variants/lineage-5.4*), included
# by their BoardConfig.mk. The recovery is the ROM's vendor_boot, so it
# carries the ROM's own DTB, vendor command line and ramdisk modules, all
# imported from the ROM's images by tools/import-rom-kernel.sh, which also
# checks that the modules match the kernel.
#

ZITI_KERNEL_DIR := $(DEVICE_PATH)/prebuilt/kernel-$(ZITI_VARIANT)

ifeq ($(wildcard $(ZITI_KERNEL_DIR)/PROVENANCE),)
$(error ziti: no kernel in $(ZITI_KERNEL_DIR). Run $(DEVICE_PATH)/tools/import-rom-kernel.sh $(ZITI_VARIANT) <the ROM's OTA package>)
endif

TARGET_PREBUILT_KERNEL := $(ZITI_KERNEL_DIR)/Image
BOARD_PREBUILT_DTBIMAGE_DIR := $(ZITI_KERNEL_DIR)/dtb
BOARD_PREBUILT_DTBOIMAGE := $(wildcard $(ZITI_KERNEL_DIR)/dtbo.img)

# The ROM's vendor command line, unchanged: it has no
# androidboot.boot_devices, and the 5.4 init.qcom.recovery.rc links
# /dev/block/bootdevice from the bootloader's androidboot.bootdevice instead.
BOARD_KERNEL_CMDLINE := $(strip $(shell cat $(ZITI_KERNEL_DIR)/cmdline))

# The ROM's vendor_boot modules and load lists. An empty first-stage list
# stays empty ("false"); the build would otherwise load every module.
BOARD_VENDOR_RAMDISK_KERNEL_MODULES := $(sort $(wildcard $(ZITI_KERNEL_DIR)/vendor_ramdisk/*.ko))
BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD := $(or $(strip $(shell cat $(ZITI_KERNEL_DIR)/vendor_ramdisk/modules.load)),false)
BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD := $(strip $(shell cat $(ZITI_KERNEL_DIR)/vendor_ramdisk/modules.load.recovery))

TW_NO_SCREEN_BLANK := true