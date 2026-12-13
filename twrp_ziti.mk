#
# SPDX-License-Identifier: Apache-2.0
#
# OrangeFox recovery for the OnePlus Nord CE 3 5G (ziti, CPH2569).
# Product values follow device/oneplus/ziti/lineage_ziti.mk in the LineageOS
# tree; tools/check-sync.py compares them.
#

$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

$(call inherit-product, vendor/twrp/config/common.mk)

$(call inherit-product, device/oneplus/ziti/device.mk)

ifneq ($(ZITI_VARIANT),lineage-6.12)
PRODUCT_ENABLE_UFFD_GC := true
endif

PRODUCT_NAME := twrp_ziti
PRODUCT_DEVICE := ziti
PRODUCT_MANUFACTURER := OnePlus
PRODUCT_BRAND := OnePlus
PRODUCT_MODEL := CPH2569
