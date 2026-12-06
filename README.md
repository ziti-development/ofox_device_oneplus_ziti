# device_oneplus_ziti (OrangeFox)

OrangeFox recovery tree for the OnePlus Nord CE 3 5G (`ziti`, CPH2569),
`fox_16.0`. It follows the LineageOS device tree and takes its kernel from the
ACK 6.12 kernel integration (`ziti_dist`: GKI with the CLO SoC layer and the
CLO display and GPU techpacks).

```bash
tools/import-kernel.sh --build   # kernel, DTB, vendor_boot modules -> prebuilt/
tools/import-blobs.sh            # decryption blobs -> prebuilt/
tools/check-sync.py              # compare with the LineageOS and kernel trees
```

See [ORANGEFOX.md](ORANGEFOX.md) for the sync rules, the kernel and
decryption setup, the dependencies and the status.

`prebuilt/` holds the kernel build and proprietary blobs and is not in git.
