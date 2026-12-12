#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Extract partition images from a full A/B OTA package.

usage: tools/payload-extract.py OTA.zip OUTDIR PARTITION...

Writes OUTDIR/<partition>.img for each PARTITION and checks it against the
SHA-256 in the payload manifest. Python standard library only (no protobuf):
the manifest is decoded field by field. Full payloads only (REPLACE,
REPLACE_BZ, REPLACE_XZ, ZERO, DISCARD); an incremental OTA is refused.
"""

import bz2
import hashlib
import lzma
import os
import struct
import sys
import zipfile


def varint(b, i):
    r = s = 0
    while True:
        c = b[i]
        i += 1
        r |= (c & 0x7f) << s
        s += 7
        if c < 0x80:
            return r, i


def fields(b):
    i, out = 0, []
    while i < len(b):
        key, i = varint(b, i)
        num, wire = key >> 3, key & 7
        if wire == 0:
            v, i = varint(b, i)
        elif wire == 2:
            n, i = varint(b, i)
            v = b[i:i + n]
            i += n
        elif wire == 1:
            v, i = b[i:i + 8], i + 8
        elif wire == 5:
            v, i = b[i:i + 4], i + 4
        else:
            raise ValueError(f"unknown protobuf wire type {wire}")
        out.append((num, v))
    return out


def get(fs, num, default=None):
    vals = [v for n, v in fs if n == num]
    return vals if default is None else (vals[0] if vals else default)


# update_metadata.proto field numbers
MANIFEST_BLOCK_SIZE, MANIFEST_PARTITIONS = 3, 13
PART_NAME, PART_NEW_INFO, PART_OPERATIONS = 1, 7, 8
INFO_SIZE, INFO_HASH = 1, 2
OP_TYPE, OP_DATA_OFFSET, OP_DATA_LENGTH, OP_DST_EXTENTS = 1, 2, 3, 6
EXTENT_START, EXTENT_BLOCKS = 1, 2
REPLACE, REPLACE_BZ, ZERO, DISCARD, REPLACE_XZ = 0, 1, 6, 7, 8


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__.strip())
    package, outdir, wanted = sys.argv[1], sys.argv[2], set(sys.argv[3:])
    payload = zipfile.ZipFile(package).open("payload.bin")
    header = payload.read(24)
    if header[:4] != b"CrAU":
        sys.exit(f"{package}: payload.bin is not an update payload")
    version, manifest_size, sig_size = struct.unpack(">QQI", header[4:])
    if version != 2:
        sys.exit(f"{package}: payload version {version}, expected 2")
    manifest = fields(payload.read(manifest_size))
    data_base = 24 + manifest_size + sig_size
    block = get(manifest, MANIFEST_BLOCK_SIZE, 4096)

    found = set()
    for part in get(manifest, MANIFEST_PARTITIONS):
        pf = fields(part)
        name = get(pf, PART_NAME, b"").decode()
        if name not in wanted:
            continue
        info = fields(get(pf, PART_NEW_INFO, b""))
        image = bytearray(get(info, INFO_SIZE, 0))
        for op in get(pf, PART_OPERATIONS):
            of = fields(op)
            kind = get(of, OP_TYPE, REPLACE)
            payload.seek(data_base + get(of, OP_DATA_OFFSET, 0))
            data = payload.read(get(of, OP_DATA_LENGTH, 0))
            if kind == REPLACE_BZ:
                data = bz2.decompress(data)
            elif kind == REPLACE_XZ:
                data = lzma.decompress(data)
            elif kind in (ZERO, DISCARD):
                data = None
            elif kind != REPLACE:
                sys.exit(f"{name}: operation type {kind}: not a full OTA package")
            pos = 0
            for ext in get(of, OP_DST_EXTENTS):
                ef = fields(ext)
                start = get(ef, EXTENT_START, 0) * block
                length = get(ef, EXTENT_BLOCKS, 0) * block
                chunk = bytes(length) if data is None else data[pos:pos + length]
                image[start:start + len(chunk)] = chunk
                pos += length
        want_hash = get(info, INFO_HASH)
        if want_hash and hashlib.sha256(image).digest() != want_hash[0]:
            sys.exit(f"{name}: SHA-256 does not match the payload manifest")
        with open(os.path.join(outdir, name + ".img"), "wb") as f:
            f.write(image)
        print(f"{name}.img: {len(image)} bytes, SHA-256 checked")
        found.add(name)

    missing = wanted - found
    if missing:
        sys.exit(f"{package}: no partition {' '.join(sorted(missing))} in the payload")


main()
