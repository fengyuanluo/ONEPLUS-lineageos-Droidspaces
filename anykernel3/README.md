# AnyKernel3 Packaging Rules for OnePlus Ace 2V (`PHP110` / `vitamin`)

This directory stores our device-specific `anykernel.sh` overlay, which `scripts/package_ak3.sh` merges into a clean upstream `osm0sis/AnyKernel3` tree during CI or local packaging.

## Hardware Safety Rules (MT6983)

1. **Only `boot` (`boot_a` / `boot_b`) is modified**:
   - Ace 2V uses `BOARD_BOOT_HEADER_VERSION := 4` and **has no `init_boot` partition**.
   - `split_boot` + `flash_boot` unpacks the active slot's `boot.img`, replaces **only** `Image.gz`, and preserves the existing LineageOS Generic Ramdisk and `mt6983.dtb`.
2. **Recovery stays untouched**:
   - LineageOS Recovery resides in `vendor_boot` (`BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true`), so flashing this ZIP never affects Recovery.
3. **`dtbo` hardbrick guard**:
   - `anykernel.sh` explicitly aborts if a `dtbo` / `dtbo.img` file is ever detected inside the archive. OnePlus MT6983 Little Kernel hardbricks to SLA/DAA-locked BROM if `dtbo` is not 1:1 OEM-signed.
4. **Why `do.check_boot_version=0`**:
   - Unlike stock OOS/COS WildKernels packages, LineageOS builds use custom KMI suffixes (`5.10.209-android12-9-o-...`). Disabling the OOS version-gate avoids false aborts while `scripts/verify_config.py` guarantees kABI safety at build time.
