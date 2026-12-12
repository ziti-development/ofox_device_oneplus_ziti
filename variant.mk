#
# SPDX-License-Identifier: Apache-2.0
#
# The ROM this recovery is built for. Set ZITI_VARIANT in the environment
# before sourcing build/envsetup.sh (vendorsetup.sh reads it too); included by
# BoardConfig.mk and device.mk.
#
# Each ROM boots its own kernel, DTB and vendor_boot modules, and the
# recovery carries them, so one recovery image cannot serve every ROM:
#
#   lineage-6.12      LineageOS with the ACK 6.12 kernel (this tree's base,
#                     the default). Recovery in vendor_boot. Kernel from
#                     tools/import-kernel.sh.
#   lineage-5.4       LineageOS-based ROMs with the 5.4 kernel and no
#                     vendor_dlkm (ziti-resources device trees). Recovery in
#                     vendor_boot.
#   lineage-5.4-dlkm  LineageOS-based ROMs with the 5.4 kernel and
#                     vendor_dlkm (pjgowtham device trees). Recovery in
#                     vendor_boot.
#   stock             OxygenOS. Recovery in boot, the stock vendor_boot stays.
#
# The other variants take their kernel from the ROM's own images
# (tools/import-rom-kernel.sh) and their fstab and recovery init from
# variants/<variant>.
#

ZITI_VARIANTS := lineage-6.12 lineage-5.4 lineage-5.4-dlkm stock
ZITI_VARIANT ?= lineage-6.12

ifeq ($(filter $(ZITI_VARIANT),$(ZITI_VARIANTS)),)
$(error ziti: unknown ZITI_VARIANT '$(ZITI_VARIANT)', expected one of: $(ZITI_VARIANTS))
endif
