# OrangeFox for ziti

OrangeFox recovery (`fox_16.0`) for the OnePlus Nord CE 3 5G (`ziti`,
CPH2569). It exists to test the ACK 6.12 kernel and to install custom ROMs
built from the LineageOS device tree. It is not a stock-ROM recovery.

## Three trees, one device

```text
LineageOS tree (/nvme/lunaris)
  device/oneplus/sm8350-common, device/oneplus/ziti
        │ board values, fstab, recovery init files, HAL entries
        ▼
OrangeFox tree (/nvme/ofox/device/oneplus/ziti)      ◄── tools/check-sync.py
        ▲
        │ Image, DTB, vendor_boot modules and their lists
Kernel tree (/nvme/lunaris/kernel/platform/kernel-6.12)
  //vendor/oplus/sm7325-kernel/ziti:ziti_dist
```

The vendor_boot this tree builds is also the one the ROM boots with. Ziti uses
boot image header v3, so the recovery ramdisk lives in vendor_boot
(`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT`, as in LineageOS), and
vendor_boot also holds the DTB, the kernel command line, the first-stage
fstab and the first-stage modules for normal boot. Everything in it must
therefore be what the ROM expects, and its modules must come from the same
kernel build as the `Image` in boot. That is why the three trees are kept in
step.

## Layout

```text
BoardConfig.mk          LineageOS values (checked), kernel import, recovery flags
device.mk, twrp_ziti.mk product; LineageOS values marked and checked
vendorsetup.sh          OrangeFox build settings
Android.bp              fstab.default module, same as LineageOS, and the
                        recovery fstab made from it
lineage/                verbatim LineageOS files and the revisions they came from
  fstab.default         the first-stage fstab, and the recovery fstab
                        without checkpoint=fs and the voldmanaged entries
  init.qcom.recovery.rc, init.oplus.hw.rc
  SOURCES
recovery/root/          recovery-only files (decryption import, twrp.flags, HALs)
recovery-blobs.txt      stock decryption blobs to import (LineageOS vendor tree)
recovery-stock-blobs.txt  stock boot control HAL to import (stock dump)
tools/
  check-sync.py         compare with the LineageOS and kernel trees
  import-kernel.sh      build or take a ziti_dist and import it
  import-blobs.sh       copy the blobs from the LineageOS vendor tree and the
                        stock dump (STOCK_DUMP)
  import-otaripper.sh   copy the high-speed flash extractor
prebuilt/               imported kernel, blobs and otaripper (git-ignored)
```

## Sync rules

`tools/check-sync.py` fails when the trees drift:

| Check | Rule |
|---|---|
| board | Every variable the LineageOS `BoardConfigCommon.mk` and `BoardConfig.mk` set is repeated with the same value, translated, mapped to another check, or excluded with a reason. A value changed here ahead of LineageOS is listed in `BOARD_PENDING` as a token replacement and reported as a NOTE until LineageOS has it. A new LineageOS variable fails until it is classified. |
| product | Device identity, screen size, API levels, dynamic partitions and the `$(SRC_TARGET_DIR)` inherits (virtual A/B, 64-bit, storage) are equal. |
| recovery | Each LineageOS package with `recovery` or `vendor_ramdisk` in its name has an equivalent here. |
| files | `lineage/*` are byte-identical to their LineageOS sources. |
| vintf | The recovery HAL entries are identical to the LineageOS manifest. |
| kernel | `prebuilt/kernel` was imported from the current kernel repository revisions, and its module lists equal the ones in the kernel tree. |
| patch | The OrangeFox boot patch level is not newer than the ROM's. |
| safety | No AVB, DM-verity or forced-encryption patching is enabled; no binary is tracked in git. |

When the LineageOS tree changes:

1. Run `tools/check-sync.py --update`. It copies the verbatim files and records
   the LineageOS revisions; it never edits makefiles.
2. Fix each `FAIL board` or `FAIL product` line by hand, then rerun until it
   passes.
3. Commit the OrangeFox change with the LineageOS revision in the message.

When the kernel changes, run `tools/import-kernel.sh --build` and then
`tools/check-sync.py`.

### Differences from LineageOS

| Item | LineageOS | Here | Why |
|---|---|---|---|
| `TARGET_2ND_ARCH_VARIANT` | `armv8-2a` | `armv8-a` | The OrangeFox `build/make` lists `cortex-a76` only as ARMv8-A for the 32-bit arch and rejects `armv8-2a`. It only affects 32-bit code. |
| Kernel | `TARGET_KERNEL_SOURCE` (5.4 today) | `prebuilt/kernel` from `ziti_dist` | The OrangeFox checkout has no kernel tree, and its `kernel.mk` has no Kleaf path. |
| `TARGET_COPY_OUT_*`, image file system types, AVB, audio, Wi-Fi, RIL, SELinux dirs, props | set | not set | ROM images and services; the recovery builds none of them. |

## Kernel

```bash
tools/import-kernel.sh --build    # builds ziti_dist into prebuilt/dist, imports it
tools/import-kernel.sh DIST       # imports an existing ziti_dist
```

`ziti_dist` is the unmodified GKI kernel (ACK android16-6.12) with the CLO
SoC layer (`soc-repo`, lahaina perf modules), the CLO display (`msm_drm`) and
GPU (`msm_kgsl`) techpacks and the CLO Yupik device tree with the Ziti
additions. `--build` runs the same Kleaf target and stamp settings as
`vendor/lineage/build/tasks/kernel.mk`. The import:

- checks that each module in the two lists is in the dist, has its
  dependencies listed before it, and carries the `Image`'s release in its
  vermagic;
- copies `Image`, `*.dtb` and the listed modules, and packs `*.dtbo` into
  `dtbo.img` (two entries today, one per OPlus project: 22813, 22867);
- writes `PROVENANCE`: the kernel release, the revision and
  uncommitted-change count of each repository `ziti_dist` is built from
  (`KERNEL_REPOS`: ACK, the build rules, the CLO SoC layer, devicetree and
  techpacks, the Qualcomm and OnePlus trees), and SHA-256 sums.

The module lists belong to the kernel tree
(`vendor/oplus/sm7325-kernel/ziti/modules.vendor_ramdisk*`), and `ziti_dist`
ships them. The LineageOS tree reads the same files (`ZITI_KERNEL_LISTS` in
`ziti/BoardConfig.mk`), and the kernel check verifies that.

| vendor_boot content | Source |
|---|---|
| DTB | `prebuilt/kernel/dtb/*.dtb` (`BOARD_PREBUILT_DTBIMAGE_DIR`) |
| `modules.load` | `vendor_ramdisk.modules.load` |
| `modules.load.recovery` | `vendor_ramdisk.modules.load.recovery` |
| Command line | `BOARD_KERNEL_CMDLINE` (LineageOS) |
| `first_stage_ramdisk/fstab.default` | `lineage/fstab.default` |
| Recovery ramdisk | this tree |

The bootloader applies the overlays in the `dtbo` partition to the vendor_boot
DTB. The stock `dtbo` holds 5.4 overlays that do not apply to the 6.12 base
DTB (libufdt, the bootloader's overlay library, fails on their downstream
labels). A 6.12 test needs `dtbo.img` from the same `ziti_dist`;
`prebuilt/kernel/dtbo.img` is that image, and the build installs it as the
`dtbo` image.

Two command-line options matter for the recovery on 6.12:

- `androidboot.boot_devices=soc/1d84000.ufshc`, the platform path of the UFS
  host in the CLO device tree. Without it first-stage init creates no
  `/dev/block/by-name` links. `init.qcom.recovery.rc` builds
  `/dev/block/bootdevice` from it, which `twrp.flags` and the fstab use.
- `androidboot.usbcontroller=a600000.dwc3`, the UDC of the DWC3 core under
  the `dwc3-msm` glue. `init.qcom.recovery.rc` writes `peripheral` to the
  glue's `mode` attribute (`/sys/class/udc/a600000.dwc3/device/../mode`).

What the recovery list (`vendor_ramdisk.modules.load.recovery`, 116 modules)
loads on top of the first stage, from the kernel tree's
`ziti/modules.recovery-additions`:

| Function | Modules |
|---|---|
| Power and volume keys | `qcom-pon`, `pm8941-pwrkey`, `pinctrl-spmi-gpio` (volume down through `gpio-keys` in GKI) |
| adb, fastbootd | `dwc3-msm` with its EUD extcon (`eud`, which it waits for), the HS PHY `phy-msm-snps-hs` and `phy-generic` |
| Recovery UI on the panel | `msm_drm` (CLO SDE/DSI with the three Ziti panels) and `refgen`; the backlight is `panel0-backlight`, 0 to 4095, as `TW_BRIGHTNESS_PATH` expects |

## Decryption

The fstab uses FBE v2 with wrapped keys and metadata encryption
(`wrappedkey_v0`). Decryption uses the stock Keymaster 4.1, gatekeeper and
`qseecomd` blobs, which `tools/import-blobs.sh` copies from the LineageOS
vendor tree (`vendor/oneplus/sm8350-common/proprietary`) into `prebuilt/`.
They are proprietary and never committed. The script checks that the
`vendor/lib64` libraries each blob links against are listed; the `qseecomd`
listener libraries are listed because it `dlopen()`s them.

The recovery fstab is `lineage/fstab.default` without `checkpoint=fs`. With
that flag, vold mounts `/data` with `checkpoint=disable` while the booted slot
is not marked successful, which is the case after every flash until the ROM
has booted, and f2fs then drops everything the recovery wrote to `/data` at
the next mount. `TW_SKIP_ADDITIONAL_FSTAB` makes the recovery decrypt with
this fstab instead of the ROM's `/vendor/etc/fstab.default`. The ROM and the
first-stage fstab keep the flag.

The recovery fstab also drops the vold-managed SD card and USB OTG entries
(`/storage/sdcard1`, `/storage/usbotg`). TWRP finds partitions by the first
component of their mount point, so it never found those mount points: the
SD card did not show up, and an error about its parent partition was logged
after decryption. `twrp.flags` declares them as `/external_sd` and
`/usb_otg`.

On the 6.12 kernel, decryption is not expected to work yet. The CLO layer
has the UFS inline crypto with HWKM (`ufshcd-crypto-qti`, `qcom_ice`), but
whether it unwraps the stock keys has not been checked, and the QSEECOM
driver that `qseecomd` and Keymaster need is in the CLO securemsm-kernel
techpack, which `ziti_dist` does not build yet (kernel tree,
`docs/CLO_PLATFORM.md`). The recovery must not format data or turn
encryption off to work around this.

## High-speed flash

The recovery's high-speed flash (bootable/recovery branch `high-speed-flash`)
writes the payload partitions with `/system/bin/otaripper`, a static aarch64
build of https://github.com/khargosxh18/otaripper. `tools/import-otaripper.sh`
copies the one Khargosxh18 ships in `twrp_device_tree_peridot` and checks its
sha256, or takes a binary given as an argument. Without it, `lunch` warns and
a high-speed install stops before it writes anything.

## Boot patch level

Keymaster stores the highest `os_patch_level` it has seen. If an image with a
newer level boots, the keys are upgraded and the ROM can no longer use them.
OrangeFox ships vendor_boot, which has no patch level, so in normal use the
kernel and patch level come from the ROM's boot partition. The OrangeFox
build also produces a `boot.img`, stamped with its own platform patch level
(`bp2a`, 2025-06-05). The check fails if that level is newer than the ROM's
(`bp4a` with the LineageOS override, 2026-11-01 today). An older level is safe
for the ROM, but Keymaster may refuse to decrypt while that `boot.img` runs.

## AVB

This tree does not sign images and does not build or change vbmeta. The
LineageOS vbmeta is built with `--set_verification_disabled_flag` and
`--set_hashtree_disabled_flag`, so an unsigned vendor_boot boots with it.
Signing the recovery with the ROM's key layout would be an AVB change and
needs a separate decision.

## Dependencies

None beyond the OrangeFox checkout. Boot control comes from the stock QTI
HIDL HAL (`recovery-stock-blobs.txt`, started by `init.recovery.qcom.rc`), as
the dodge tree ships its stock HAL. Building `hardware/qcom-caf/bootctrl`
instead does not work here: its `gpt-utils` needs `generated_kernel_headers`,
which vendor/twrp makes only by running `headers_install` on a kernel source
tree, and this tree has a prebuilt kernel. The QTI HAL sets the slot
attributes in the GPT that the bootloader reads; the AOSP default HAL does
not. `update_engine_sideload` needs it to install an A/B package.

## Build

```bash
cd /nvme/ofox
device/oneplus/ziti/tools/import-kernel.sh --build
device/oneplus/ziti/tools/import-blobs.sh
device/oneplus/ziti/tools/import-otaripper.sh
device/oneplus/ziti/tools/check-sync.py
source build/envsetup.sh
lunch twrp_ziti-bp2a-userdebug
mka adbd vendorbootimage
```

`lunch` fails with a clear message if `prebuilt/kernel` is missing.

## Safety

- The scripts read the LineageOS, vendor and kernel trees, the stock dump and
  the peridot tree, and write only to `prebuilt/`.
- Nothing here flashes, erases or formats a partition, changes the bootloader
  lock state, vbmeta or the super metadata.
- `FOX_PATCH_VBMETA_FLAG`, `OF_DISABLE_DM_VERITY*` and `OF_FORCE_DISABLE_*`
  stay unset; the check fails if one is enabled.
- OrangeFox labels `FOX_VENDOR_BOOT_RECOVERY` experimental. Its installer
  replaces the ramdisk of the current vendor_boot, which is also the ROM's
  first-stage ramdisk.
- A recovery that boots does not show that the ROM works on the same kernel.

## Status

| Item | State |
|---|---|
| Tree, sync checks | done; `check-sync.py` passes |
| Product configuration | `lunch twrp_ziti-bp2a-userdebug` resolves (header v3, recovery in vendor_boot, 6.12 prebuilt, module lists, command line) |
| Kernel | `ziti_dist` on the CLO SoC layer, imported (`6.12.92-android16-6-gea16424de190-4k`) |
| Build | builds (C22); boot control from the stock HAL not built in yet |
| Boot | not tried. Kernel side: first-stage storage (UFS), keys, USB peripheral (adb, fastbootd) and the CLO display for the recovery UI are in the recovery list; none of it has run on hardware. Touch and charging are not ported: the UI cannot be operated by touch (use adb and the keys) and the battery is not managed by the kernel. |
| Decryption on 6.12 | not expected to work: QSEECOM (securemsm-kernel) is not built, wrapped keys on the CLO UFS crypto not checked |
| LineageOS tree | builds the same `ziti_dist` with the same lists, command line and fstab. A LineageOS install with a 5.4 boot image must still not be combined with this vendor_boot: the 5.4 kernel would start with 6.12 modules and DTB. |
