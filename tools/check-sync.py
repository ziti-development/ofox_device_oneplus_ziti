#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Check that the ziti OrangeFox tree is in step with the LineageOS device
tree and the ACK 6.12 kernel integration.

usage: tools/check-sync.py [--lineage-top DIR] [--update] [--no-kernel]

  --update     copy the verbatim LineageOS files into lineage/ and record the
               LineageOS revisions in lineage/SOURCES, then check. Makefile
               variables are never edited; differences are reported.
  --no-kernel  skip the prebuilt kernel checks.

Checks:
  board     every variable the LineageOS BoardConfig files set is either
            repeated here with the same value or excluded with a reason
  product   product identity, screen, API levels and SRC_TARGET_DIR inherits
  recovery  every recovery or vendor_ramdisk package of the LineageOS
            product has an equivalent here
  files     lineage/* are byte-identical to their LineageOS sources
  vintf     recovery HAL entries match the LineageOS manifest
  kernel    prebuilt/kernel is the ROM's prebuilt kernel (device/oneplus/ziti-kernel)
  patch     the OrangeFox boot patch level is not newer than the ROM's
  safety    no AVB or encryption patching enabled, no binaries tracked in git

Exit status 1 if any check fails.
"""

import argparse
import filecmp
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

TREE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOX_TOP = os.path.abspath(os.path.join(TREE, "..", "..", ".."))

LINEAGE_DEVICE = "device/oneplus/ziti"
KERNEL_PLATFORM = "kernel/platform/kernel-6.12"
ROM_KERNEL = "device/oneplus/ziti-kernel"

# lineage/<name> <- LineageOS file
VERBATIM = {
    "fstab.default": LINEAGE_DEVICE + "/init/fstab.default",
    "init.qcom.recovery.rc": LINEAGE_DEVICE + "/init/init.qcom.recovery.rc",
    "init.oplus.hw.rc": LINEAGE_DEVICE + "/init/init.oplus.hw.rc",
    "ueventd.qcom.rc": LINEAGE_DEVICE + "/init/ueventd.qcom.rc",
}

# BoardConfig variables repeated here with the same value
BOARD_SYNCED = """
BOARD_DO_NOT_STRIP_VENDOR_RAMDISK_MODULES
AB_OTA_UPDATER AB_OTA_PARTITIONS
TARGET_ARCH TARGET_ARCH_VARIANT TARGET_CPU_ABI TARGET_CPU_VARIANT
TARGET_2ND_ARCH TARGET_2ND_CPU_ABI TARGET_2ND_CPU_ABI2
TARGET_2ND_CPU_VARIANT
TARGET_BOOTLOADER_BOARD_NAME
BOARD_BOOT_HEADER_VERSION BOARD_KERNEL_BASE BOARD_KERNEL_CMDLINE
BOARD_KERNEL_IMAGE_NAME BOARD_KERNEL_PAGESIZE BOARD_KERNEL_SEPARATED_DTBO
BOARD_MKBOOTIMG_ARGS BOARD_RAMDISK_USE_LZ4
BOARD_USES_QCOM_HARDWARE TARGET_BOARD_PLATFORM
BOARD_USES_METADATA_PARTITION TARGET_COPY_OUT_VENDOR
BOARD_BOOTIMAGE_PARTITION_SIZE BOARD_DTBOIMG_PARTITION_SIZE
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE
BOARD_ONEPLUS_DYNAMIC_PARTITIONS_PARTITION_LIST
BOARD_ONEPLUS_DYNAMIC_PARTITIONS_SIZE BOARD_SUPER_PARTITION_GROUPS
BOARD_SUPER_PARTITION_SIZE BOARD_FLASH_BLOCK_SIZE
TARGET_SCREEN_DENSITY TARGET_OTA_ASSERT_DEVICE
BOARD_INCLUDE_DTB_IN_BOOTIMG BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT
TARGET_RECOVERY_PIXEL_FORMAT TARGET_RECOVERY_UI_MARGIN_HEIGHT
TARGET_USERIMAGES_USE_EXT4 TARGET_USERIMAGES_USE_F2FS
BOOT_SECURITY_PATCH VENDOR_SECURITY_PATCH
DEVICE_PATH
""".split()

# BoardConfig values the OrangeFox build system needs spelled differently:
# variable -> (LineageOS value, OrangeFox value, reason)
BOARD_TRANSLATED = {
    "TARGET_2ND_ARCH_VARIANT": ("armv8-2a", "armv8-a",
        "OrangeFox build/make knows cortex-a76 only as ARMv8-A for the 32-bit arch"),
}

# Changes made here ahead of the LineageOS tree, as token replacements in a
# synced variable: variable -> ({LineageOS token: OrangeFox token}, reason).
# The comparison applies them to the LineageOS value; each one is reported
# until LineageOS has the OrangeFox token, and then it must be removed here.
BOARD_PENDING = {}

# BoardConfig variables checked in another way
BOARD_MAPPED = {
    "TARGET_RECOVERY_FSTAB": "TARGET_RECOVERY_FSTAB_GENRULE: lineage/fstab.default (checked byte for byte) "
                             "without checkpoint=fs and the voldmanaged entries",
    "ZITI_KERNEL_PATH": "kernel files from the ROM's ziti-kernel (kernel check)",
    "TARGET_PREBUILT_KERNEL": "kernel files from the ROM's ziti-kernel (kernel check)",
    "BOARD_PREBUILT_DTBIMAGE_DIR": "kernel files from the ROM's ziti-kernel (kernel check)",
    "BOARD_PREBUILT_DTBOIMAGE": "kernel files from the ROM's ziti-kernel (kernel check)",
    "TARGET_KERNEL_SOURCE": "ROM kernel header shim; the recovery builds no kernel headers",
    "TARGET_KERNEL_CONFIG": "ROM kernel header shim; the recovery builds no kernel headers",
    "TARGET_FORCE_PREBUILT_KERNEL": "ROM kernel header shim; the recovery builds no kernel headers",
    "TARGET_KERNEL_NO_GCC": "the recovery builds no kernel",
    "TARGET_KERNEL_VERSION": "the recovery builds no kernel",
    "ZITI_KERNEL_MODULES": "module lists from the ROM's ziti-kernel (kernel check)",
    "BOARD_VENDOR_RAMDISK_KERNEL_MODULES": "module lists from the ROM's ziti-kernel (kernel check)",
    "BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD": "module lists from the ROM's ziti-kernel (kernel check)",
    "BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD": "module lists from the ROM's ziti-kernel (kernel check)",
    "BOARD_SYSTEM_KERNEL_MODULES": "system_dlkm modules; the recovery does not build system_dlkm",
    "BOARD_VENDOR_KERNEL_MODULES": "vendor_dlkm modules; the recovery does not mount vendor_dlkm",
    "BOARD_DO_NOT_STRIP_VENDOR_MODULES": "vendor_dlkm modules; the recovery does not mount vendor_dlkm",
    "BOARD_VENDOR_KERNEL_MODULES_LOAD": "vendor_dlkm load list; the recovery does not mount vendor_dlkm",
}

# BoardConfig variables that do not apply to the recovery, by prefix
BOARD_EXCLUDED = [
    ("AUDIO_FEATURE_", "audio HAL, not in recovery"),
    ("BOARD_SUPPORTS_OPENSOURCE_STHAL", "audio HAL, not in recovery"),
    ("BOARD_SUPPORTS_SOUND_TRIGGER", "audio HAL, not in recovery"),
    ("BOARD_USES_ALSA_AUDIO", "audio HAL, not in recovery"),
    ("TARGET_GRALLOC_HANDLE_HAS_RESERVED_SIZE", "display HAL build flag"),
    ("SOONG_CONFIG_qtidisplay_", "display HAL build flag"),
    ("TARGET_ODM_PROP", "ROM partition properties"),
    ("TARGET_PRODUCT_PROP", "ROM partition properties"),
    ("TARGET_SYSTEM_PROP", "ROM partition properties"),
    ("TARGET_SYSTEM_EXT_PROP", "ROM partition properties"),
    ("TARGET_VENDOR_PROP", "ROM partition properties"),
    ("DEVICE_MANIFEST_FILE", "ROM VINTF manifest (vintf check covers the recovery HALs)"),
    ("TARGET_FS_CONFIG_GEN", "ROM file ownership"),
    ("BOARD_PRODUCTIMAGE_MINIMAL_PARTITION_RESERVED_SIZE", "image the recovery does not build"),
    ("BOARD_ODMIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_SYSTEM_DLKMIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_VENDOR_DLKMIMAGE_FILE_SYSTEM_TYPE", "image the recovery does not build"),
    ("BOARD_USERDATAIMAGE_PARTITION_SIZE", "image the recovery does not build"),
    ("BOARD_EROFS_PCLUSTER_SIZE", "image the recovery does not build"),
    ("TARGET_COPY_OUT_", "partition layout of images the recovery does not build"),
    ("BOARD_AVB_", "ROM image signing; this tree signs nothing and builds no vbmeta"),
    ("ENABLE_VENDOR_RIL_SERVICE", "ROM service"),
    ("BOARD_VENDOR_SEPOLICY_DIRS", "ROM SELinux policy; the recovery runs its own"),
    ("BOARD_WLAN_DEVICE", "Wi-Fi, not in recovery"),
    ("BOARD_HOSTAPD_", "Wi-Fi, not in recovery"),
    ("BOARD_WPA_SUPPLICANT_", "Wi-Fi, not in recovery"),
    ("WIFI_", "Wi-Fi, not in recovery"),
    ("WPA_SUPPLICANT_VERSION", "Wi-Fi, not in recovery"),
    ("COMMON_PATH", "no common tree here"),
]

PRODUCT_SYNCED = """
PRODUCT_DEVICE PRODUCT_MANUFACTURER PRODUCT_BRAND PRODUCT_MODEL
TARGET_SCREEN_HEIGHT TARGET_SCREEN_WIDTH
BOARD_SHIPPING_API_LEVEL PRODUCT_SHIPPING_API_LEVEL
PRODUCT_USE_DYNAMIC_PARTITIONS
""".split()

# LineageOS recovery/vendor_ramdisk packages provided here by a copied file
RECOVERY_PACKAGE_FILES = {
    "init.qcom.recovery.rc": "init.qcom.recovery.rc",
    "init.oplus.hw.rc.recovery": "init.oplus.hw.rc",
}

# LineageOS recovery packages that a stock HAL in recovery-stock-blobs.txt
# replaces here
RECOVERY_PACKAGE_STOCK_BLOBS = {
    "android.hardware.boot-service.qti.recovery": "vendor/bin/hw/android.hardware.boot@1.1-service",
}

SAFETY_FLAGS = re.compile(
    r"^\s*(export\s+)?(FOX_PATCH_VBMETA_FLAG|OF_PATCH_VBMETA_FLAG|OF_PATCH_AVB20"
    r"|OF_DISABLE_DM_VERITY\w*|OF_FORCE_DISABLE_DM_VERITY\w*"
    r"|OF_DISABLE_FORCED_ENCRYPTION|OF_FORCE_DISABLE_FORCED_ENCRYPTION)\s*:?=\s*\"?1",
    re.M)

results = []


def report(level, check, msg):
    results.append(level)
    print(f"{level:4} {check:8} {msg}")


def logical_lines(path):
    out, cur = [], ""
    with open(path) as f:
        for raw in f:
            line = raw.rstrip("\n")
            code = re.sub(r"(^|\s)#.*$", "", line) if "#" in line else line
            if code.rstrip().endswith("\\"):
                cur += code.rstrip()[:-1] + " "
                continue
            out.append(cur + code)
            cur = ""
    if cur:
        out.append(cur)
    return out


ASSIGN = re.compile(r"^\s*(?:export\s+)?([A-Za-z0-9_.]+)\s*(:=|\?=|\+=|=)\s*(.*)$")
INHERIT = re.compile(r"inherit-product,\s*\$\(SRC_TARGET_DIR\)/product/([^)\s]+)\)")


def parse_mk(paths):
    vals, inherits = {}, set()
    for p in paths:
        for line in logical_lines(p):
            m = INHERIT.search(line)
            if m:
                inherits.add(m.group(1))
                continue
            m = ASSIGN.match(line)
            if not m:
                continue
            name, op, val = m.group(1), m.group(2), " ".join(m.group(3).split())
            if op == "+=":
                vals[name] = (vals.get(name, "") + " " + val).strip()
            elif op == "?=":
                vals.setdefault(name, val)
            else:
                vals[name] = val
    return vals, inherits


def git(path, *args):
    r = subprocess.run(["git", "-C", path, *args], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def check_board(lineage):
    lin, _ = parse_mk([os.path.join(lineage, LINEAGE_DEVICE, "BoardConfigCommon.mk"),
                       os.path.join(lineage, LINEAGE_DEVICE, "BoardConfig.mk")])
    fox, _ = parse_mk([os.path.join(TREE, "BoardConfig.mk")])
    bad = 0
    for name in sorted(lin):
        if name in BOARD_TRANSLATED:
            lv, fv, why = BOARD_TRANSLATED[name]
            if lin[name] != lv or fox.get(name) != fv:
                report("FAIL", "board", f"{name}: expected LineageOS '{lv}' -> OrangeFox '{fv}' ({why}), "
                       f"found '{lin[name]}' -> '{fox.get(name)}'")
                bad += 1
            else:
                report("NOTE", "board", f"{name}: LineageOS '{lv}', OrangeFox '{fv}': {why}")
        elif name in BOARD_SYNCED:
            want = lin[name]
            if name in BOARD_PENDING:
                subst, why = BOARD_PENDING[name]
                tokens = want.split()
                for old, new in subst.items():
                    if old in tokens:
                        report("NOTE", "board", f"{name}: '{new}' here, LineageOS still '{old}': {why}")
                    elif new in tokens:
                        report("FAIL", "board", f"{name}: LineageOS now has '{new}'; remove it from BOARD_PENDING")
                        bad += 1
                want = " ".join(subst.get(t, t) for t in tokens)
            if (fox.get(name) or "").split() != want.split():
                report("FAIL", "board", f"{name}: LineageOS '{lin[name]}', OrangeFox '{fox.get(name)}'")
                bad += 1
        elif name in BOARD_MAPPED:
            pass
        elif any(name.startswith(p) for p, _ in BOARD_EXCLUDED):
            pass
        else:
            report("FAIL", "board", f"{name}: new in LineageOS; repeat it here or exclude it in check-sync.py")
            bad += 1
    for name in BOARD_SYNCED:
        if name not in lin:
            report("FAIL", "board", f"{name}: no longer set by LineageOS; remove it here and from BOARD_SYNCED")
            bad += 1
    if not bad:
        report("OK", "board", f"{len(BOARD_SYNCED)} variables equal, "
               f"{len(lin) - len([n for n in lin if n in BOARD_SYNCED])} mapped or excluded")


def stock_blob_listed(path):
    with open(os.path.join(TREE, "recovery-stock-blobs.txt")) as f:
        return any(l.split("#")[0].strip().split(":")[0] == path for l in f)


def check_product(lineage):
    lin_files = [os.path.join(lineage, LINEAGE_DEVICE, "common.mk"),
                 os.path.join(lineage, LINEAGE_DEVICE, "device.mk"),
                 os.path.join(lineage, LINEAGE_DEVICE, "lineage_ziti.mk")]
    fox_files = [os.path.join(TREE, "device.mk"), os.path.join(TREE, "twrp_ziti.mk")]
    lin, lin_inh = parse_mk(lin_files)
    fox, fox_inh = parse_mk(fox_files)
    bad = 0
    for name in PRODUCT_SYNCED:
        if lin.get(name) != fox.get(name):
            report("FAIL", "product", f"{name}: LineageOS '{lin.get(name)}', OrangeFox '{fox.get(name)}'")
            bad += 1
    if lin_inh != fox_inh:
        report("FAIL", "product", f"SRC_TARGET_DIR inherits: only LineageOS {sorted(lin_inh - fox_inh)}, "
               f"only OrangeFox {sorted(fox_inh - lin_inh)}")
        bad += 1
    if not bad:
        report("OK", "product", f"{len(PRODUCT_SYNCED)} variables and {len(lin_inh)} inherits equal")

    lin_pkgs = set(lin.get("PRODUCT_PACKAGES", "").split())
    fox_pkgs = set(fox.get("PRODUCT_PACKAGES", "").split())
    rec = sorted(p for p in lin_pkgs if re.search(r"recovery|vendor_ramdisk", p))
    bad = 0
    for p in rec:
        if p in fox_pkgs:
            continue
        if p in RECOVERY_PACKAGE_FILES and os.path.exists(os.path.join(TREE, "lineage", RECOVERY_PACKAGE_FILES[p])):
            continue
        if p in RECOVERY_PACKAGE_STOCK_BLOBS and stock_blob_listed(RECOVERY_PACKAGE_STOCK_BLOBS[p]):
            continue
        report("FAIL", "recovery", f"LineageOS package {p} has no equivalent here")
        bad += 1
    if not bad:
        report("OK", "recovery", f"{len(rec)} LineageOS recovery/vendor_ramdisk packages covered: {' '.join(rec)}")


def check_files(lineage, update):
    if update:
        for dst, src in VERBATIM.items():
            shutil.copyfile(os.path.join(lineage, src), os.path.join(TREE, "lineage", dst))
        with open(os.path.join(TREE, "lineage", "SOURCES"), "w") as f:
            f.write("# LineageOS revisions the files in this directory were copied from\n")
            for repo in (LINEAGE_DEVICE,):
                f.write(f"{repo} {git(os.path.join(lineage, repo), 'rev-parse', 'HEAD')}\n")
    bad = 0
    for dst, src in VERBATIM.items():
        a, b = os.path.join(TREE, "lineage", dst), os.path.join(lineage, src)
        if not os.path.exists(b):
            report("FAIL", "files", f"{src} no longer exists in LineageOS")
            bad += 1
        elif not os.path.exists(a) or not filecmp.cmp(a, b, shallow=False):
            report("FAIL", "files", f"lineage/{dst} differs from {src}; run --update")
            bad += 1
    if not bad:
        report("OK", "files", f"{len(VERBATIM)} files identical")
    srcs = os.path.join(TREE, "lineage", "SOURCES")
    if os.path.exists(srcs):
        for line in open(srcs):
            if line.startswith("#") or not line.strip():
                continue
            repo, rev = line.split()
            cur = git(os.path.join(lineage, repo), "rev-parse", "HEAD")
            if cur != rev:
                report("NOTE", "files", f"{repo} moved since the last --update ({rev[:12]} -> {(cur or '?')[:12]})")
    for repo in (LINEAGE_DEVICE,):
        dirty = git(os.path.join(lineage, repo), "status", "--porcelain")
        if dirty:
            report("WARN", "files", f"{repo} has uncommitted changes; the comparison uses the working tree")


def hal_key(hal):
    return ET.tostring(hal, encoding="unicode").split()


def check_vintf(lineage):
    lin = ET.parse(os.path.join(lineage, LINEAGE_DEVICE, "vintf", "manifest.xml")).getroot()
    fox = ET.parse(os.path.join(TREE, "recovery/root/vendor/etc/vintf/manifest.xml")).getroot()
    lin_hals = [hal_key(h) for h in lin.findall("hal")]
    bad = 0
    for h in fox.findall("hal"):
        if hal_key(h) not in lin_hals:
            report("FAIL", "vintf", f"{h.findtext('name')} {h.findtext('version')} differs from the LineageOS manifest")
            bad += 1
    if not bad:
        report("OK", "vintf", f"{len(fox.findall('hal'))} HAL entries match")


def check_kernel(lineage):
    plat = os.path.join(lineage, KERNEL_PLATFORM)
    rom = os.path.join(lineage, ROM_KERNEL)
    prov_path = os.path.join(TREE, "prebuilt", "kernel", "PROVENANCE")
    if not os.path.exists(prov_path):
        report("FAIL", "kernel", "prebuilt/kernel not imported; run tools/import-kernel.sh")
        return
    prov = open(prov_path).read()
    release = re.search(r"^release: (.*)$", prov, re.M).group(1)
    m = re.search(r"^rom kernel: (\S+) (\d+)$", prov, re.M)
    if not m:
        report("FAIL", "kernel", f"prebuilt/kernel is {release} from a ziti_dist, not the ROM's "
               f"{ROM_KERNEL}; run tools/import-kernel.sh")
        return
    bad = 0
    rev, dirty = m.group(1), int(m.group(2))
    cur = git(rom, "rev-parse", "HEAD")
    if cur != rev:
        report("FAIL", "kernel", f"{ROM_KERNEL}: imported at {rev[:12]}, now {(cur or '?')[:12]}; re-import")
        bad += 1
    if dirty:
        report("WARN", "kernel", f"{ROM_KERNEL} had {dirty} uncommitted changes at import")
    # The same files as the ROM installs, byte for byte
    fox = os.path.join(TREE, "prebuilt", "kernel")
    pairs = [("Image", "Image"), ("dtbo.img", "dtbo.img"),
             ("vendor_ramdisk/modules.load", "modules/vendor_ramdisk.modules.load"),
             ("vendor_ramdisk/modules.load.recovery", "modules/vendor_ramdisk.modules.load.recovery")]
    dtbs = sorted(os.listdir(os.path.join(rom, "dtb")))
    if sorted(os.listdir(os.path.join(fox, "dtb"))) != dtbs:
        report("FAIL", "kernel", f"dtb/ differs from {ROM_KERNEL}/dtb; re-import")
        bad += 1
    pairs += [(f"dtb/{d}", f"dtb/{d}") for d in dtbs]
    mods = sorted({l.strip() for f in ("vendor_ramdisk.modules.load", "vendor_ramdisk.modules.load.recovery")
                   for l in open(os.path.join(rom, "modules", f)) if l.strip()})
    if sorted(f for f in os.listdir(os.path.join(fox, "vendor_ramdisk")) if f.endswith(".ko")) != mods:
        report("FAIL", "kernel", "vendor_ramdisk/ modules differ from the ROM's vendor_ramdisk lists; re-import")
        bad += 1
    pairs += [(f"vendor_ramdisk/{k}", f"modules/{k}") for k in mods]
    for f, r in pairs:
        if not (os.path.exists(os.path.join(fox, f)) and os.path.exists(os.path.join(rom, r))
                and filecmp.cmp(os.path.join(fox, f), os.path.join(rom, r), shallow=False)):
            report("FAIL", "kernel", f"{f} differs from {ROM_KERNEL}/{r}; re-import")
            bad += 1
    if not bad:
        report("OK", "kernel", f"prebuilt/kernel is the ROM's {release} ({ROM_KERNEL} {rev[:12]})")
    # The ROM's prebuilt against the kernel tree
    rom_prov = open(os.path.join(rom, "PROVENANCE")).read()
    moved = []
    for m in re.finditer(r"^(\S+): ([0-9a-f]{40})", rom_prov, re.M):
        repo, built = m.group(1), m.group(2)
        now = git(os.path.join(plat, repo), "rev-parse", "HEAD")
        if now != built:
            moved.append(f"{repo} {built[:12]} -> {(now or '?')[:12]}")
    if moved:
        report("NOTE", "kernel", f"the kernel tree moved past the ROM's prebuilt ({', '.join(moved)}); "
               f"{ROM_KERNEL}/update-prebuilts.sh --build, then re-import")
    # The LineageOS BoardConfig installs that prebuilt with its lists
    lin, _ = parse_mk([os.path.join(lineage, LINEAGE_DEVICE, "BoardConfigCommon.mk"),
                       os.path.join(lineage, LINEAGE_DEVICE, "BoardConfig.mk")])
    want = {
        "ZITI_KERNEL_PATH": "$(DEVICE_PATH)-kernel",
        "TARGET_PREBUILT_KERNEL": "$(ZITI_KERNEL_PATH)/Image",
        "BOARD_PREBUILT_DTBIMAGE_DIR": "$(ZITI_KERNEL_PATH)/dtb",
        "BOARD_PREBUILT_DTBOIMAGE": "$(ZITI_KERNEL_PATH)/dtbo.img",
        "BOARD_VENDOR_RAMDISK_KERNEL_MODULES_LOAD": "$(call ziti-kernel-list,vendor_ramdisk.modules.load)",
        "BOARD_VENDOR_RAMDISK_RECOVERY_KERNEL_MODULES_LOAD": "$(call ziti-kernel-list,vendor_ramdisk.modules.load.recovery)",
    }
    bad = 0
    for var, val in want.items():
        if lin.get(var) != val:
            report("FAIL", "kernel", f"LineageOS {var} is '{lin.get(var)}', expected '{val}'")
            bad += 1
    if not bad:
        report("OK", "kernel", f"LineageOS installs {ROM_KERNEL} with the same vendor_boot lists")


def patch_level(top, vendor):
    rel = re.search(r"aosp_target_release=(\S+)", open(os.path.join(top, vendor, "vars", "aosp_target_release")).read()).group(1)
    for base in (os.path.join(top, vendor, "release", "flag_values"), os.path.join(top, "build", "release", "flag_values")):
        p = os.path.join(base, rel, "RELEASE_PLATFORM_SECURITY_PATCH.textproto")
        if os.path.exists(p):
            return rel, re.search(r'string_value:\s*"([^"]+)"', open(p).read()).group(1)
    return rel, None


def check_patch(lineage):
    lrel, lpatch = patch_level(lineage, "vendor/lineage")
    frel, fpatch = patch_level(FOX_TOP, "vendor/twrp")
    if not lpatch or not fpatch:
        report("FAIL", "patch", f"cannot read patch levels (LineageOS {lrel}: {lpatch}, OrangeFox {frel}: {fpatch})")
    elif fpatch > lpatch:
        report("FAIL", "patch", f"OrangeFox {frel} {fpatch} is newer than LineageOS {lrel} {lpatch}: "
               "booting its boot.img would upgrade Keymaster keys past the ROM")
    else:
        report("OK", "patch", f"OrangeFox {frel} {fpatch} <= LineageOS {lrel} {lpatch}")


def is_elf(path):
    try:
        with open(path, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def check_safety():
    bad = 0
    for root, dirs, files in os.walk(TREE):
        dirs[:] = [d for d in dirs if d not in (".git", "prebuilt")]
        for f in files:
            p = os.path.join(root, f)
            if p == os.path.abspath(__file__):
                continue
            try:
                text = open(p, errors="ignore").read()
            except OSError:
                continue
            for m in SAFETY_FLAGS.finditer(text):
                report("FAIL", "safety", f"{os.path.relpath(p, TREE)} enables {m.group(2)}")
                bad += 1
    tracked = [t for t in (git(TREE, "ls-files") or "").split("\n") if t]
    binaries = [t for t in tracked if t.startswith("prebuilt/") or
                re.search(r"(\.ko|\.img|\.so|\.dtb|\.dtbo|/Image)$", t) or t == "Image" or
                is_elf(os.path.join(TREE, t))]
    for t in binaries:
        report("FAIL", "safety", f"binary or prebuilt file tracked in git: {t}")
        bad += 1
    if not bad:
        report("OK", "safety", "no AVB/verity/encryption patching enabled, no binaries in git")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--lineage-top", default=os.environ.get("LINEAGE_TOP", "/nvme/lunaris"))
    ap.add_argument("--update", action="store_true")
    ap.add_argument("--no-kernel", action="store_true")
    a = ap.parse_args()
    lineage = os.path.abspath(a.lineage_top)

    check_board(lineage)
    check_product(lineage)
    check_files(lineage, a.update)
    check_vintf(lineage)
    if not a.no_kernel:
        check_kernel(lineage)
    check_patch(lineage)
    check_safety()
    sys.exit(1 if "FAIL" in results else 0)


if __name__ == "__main__":
    main()
