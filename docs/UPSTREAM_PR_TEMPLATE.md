# Upstream PR Template: `ravindu644/Droidspaces-OSS`

Use this template in **Phase 4** after publishing a permanent GitHub Release (e.g., `v1.0.0`) and attaching the clean `device_validation_report.md` output from `./scripts/device_verify.sh`.

---

## 1. Row to Add in `Documentation/community-supported-devices.md`

Target section: `## GKI devices (kernel 5.10)` (and mirrored in `Documentation/zh-CN/community-supported-devices.md`).

```markdown
| **OnePlus ACE 2V** | PHP110 | LineageOS 22.2 / RisingOS 7.1 (Android 15) | `RisingOS_Revived-7.1-250619-1909-VANILLA-COMMUNITY-vitamin` (`WuXing90` `ace2v/lineage-22.2`) | `5.10.209-android12-9-o-gb0bb096ffb03` | KernelSU-Next (clean, no SuSFS) / none (Clean) | [Source](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/tree/<TAG>) | [Download](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/releases/tag/<TAG>) | Both | Virgl only | Working | [@fengyuanluo](https://github.com/fengyuanluo) | Built from `lineageos-on-vitamin/android_kernel_oneplus_mt6983` (`lineage-22.2`, MT6983 Dimensity 9000 / Mali-G710 MC10) for WuXing90's Ace 2V Android 15 ROM ecosystem (`PHP110_15.0.0.901` firmware base). Applies official GKI 5.10 kABI patches (Slots 6/7/8 + `user_struct` Slot 1) + `oplus_bsp_midas` ghost-task sentinel with Android Clang r416183b ThinLTO+CFI; CI binary ELF `__versions` gate verifies 0/416 stock `.ko` CRC mismatches (19,790/19,790 symbols), and 403 modules load cleanly on real hardware under SELinux Enforcing. 64-bit ARM64 AnyKernel3 replaces only `Image.gz` in `boot` (no `init_boot` partition; Recovery stays in `vendor_boot`; `dtbo` untouched). Dual variants shipped: `clean` (for Magisk/APatch) and clean `ksun` (no SuSFS). Mali-G710 does not support Turnip (Adreno-only); VirGL works out of the box and PanVK (kbase)+Zink works with `mali_nsfix.ko`. |
```

*(Optional separate cleanup commit in the same PR or follow-up PR: fix the existing OOS/COS OnePlus ACE 2V / Nord 3 / OnePlus Pad rows where `Turnip & Virgl` was mistakenly copied from Snapdragon rows — MT6983 has ARM Mali-G710, not Adreno.)*

---

## 2. PR Description Checklist

- **Device**: OnePlus Ace 2V (`PHP110` / `OP5927`, ProjectID `22823`, MediaTek Dimensity 9000 `MT6983`, ARM Mali-G710 MC10)
- **ROM Tested**: `RisingOS_Revived-7.1-250619-1909-VANILLA-COMMUNITY-vitamin` (`lineage_vitamin-userdebug 15`, `WuXing90` `ace2v/lineage-22.2` tree, `PHP110_15.0.0.901(CN01)` firmware base)
- **Kernel**: `5.10.209-android12-9-o-gb0bb096ffb03` (`android12-5.10` KMI Gen 9)
- **Artifacts**: Permanent GitHub Release with 64-bit ARM64 AnyKernel3 ZIPs (`clean` + `ksun`), `config_diff.txt`, `kabi_crc_report_*.txt`, and `SHA256SUMS.txt`

### Hardware Validation Summary (attach output of `scripts/device_verify.sh`)
- [x] CI binary kABI CRC gate -> **0 mismatches across all 416 stock `.ko` modules** (`19,790 / 19,790` vmlinux symbols matched); **403** modules loaded on real hardware under `SELinux Enforcing`
- [x] `droidspaces check` (v7.2.0) -> **10/10 MUST PASS**, **10/10 RECOMMENDED PASS**, **12/14 OPTIONAL PASS** (only `CONFIG_CFS_BANDWIDTH` and `CONFIG_CGROUP_PIDS` intentionally omitted for GKI 5.10 kABI safety)
- [x] Container runtime check -> ext4 sparse `rootfs.img`, `systemd` PID 1, NAT + DNS, Docker (`overlay2` + `iptables-legacy`) verified working
- [x] Core LineageOS hardware check -> Wi-Fi 6, BT, 5G/Modem, Cameras, Charging, Speaker/Audio, Display & Touch verified working *(Note: `uff_fp_driver.ko` loads cleanly with 0 CRC mismatch; UDFPS could not be confirmed on test unit due to suspected pre-existing hardware/calibration fault)*
- [ ] Re-run fixed `scripts/device_verify.sh` for clean `dmesg` CRC log capture & verify repeated terminal exit stability (Issue #390) before submitting upstream PR
