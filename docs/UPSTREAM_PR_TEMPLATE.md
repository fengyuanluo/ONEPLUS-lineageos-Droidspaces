# Upstream PR Template: `ravindu644/Droidspaces-OSS`

Use this template in **Phase 4** after completing real-device verification via `./scripts/device_verify.sh` and publishing a permanent GitHub Release.

---

## 1. Row to Add in `Documentation/community-supported-devices.md`

Target section: `## GKI devices (kernel 5.10)` (and mirrored in `Documentation/zh-CN/community-supported-devices.md`).

```markdown
| **OnePlus ACE 2V** | PHP110 | LineageOS 22.2 (Android 15) | `lineage-22.2-YYYYMMDD-UNOFFICIAL-vitamin` | `5.10.209-android12-9-o-gb0bb096ffb03` | KernelSU-Next (clean, no SuSFS) / none (Clean) | [Source](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/tree/<TAG>) | [Download](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/releases/tag/<TAG>) | Both | Virgl only | Working | [@fengyuanluo](https://github.com/fengyuanluo) | Built from `lineageos-on-vitamin/android_kernel_oneplus_mt6983` (`lineage-22.2`, MT6983 Dimensity 9000 / Mali-G710 MC10) for WuXing90's Ace 2V LineageOS 22.2 (`PHP110_15.0.0.901` firmware base). Applies official GKI 5.10 kABI patches (Slots 6/7/8 + `user_struct` Slot 1) with Android Clang r416183b ThinLTO+CFI; all 198+ `vendor_dlkm` modules load with 0 CRC mismatches. AnyKernel3 replaces only `Image.gz` in `boot` (no `init_boot` partition; Recovery stays in `vendor_boot`; `dtbo` untouched). Dual variants shipped: `clean` (for Magisk/APatch) and clean `ksun` (no SuSFS). Mali-G710 does not support Turnip (Adreno-only); VirGL works out of the box and PanVK (kbase)+Zink works with `mali_nsfix.ko`. |
```

*(Optional separate cleanup commit in the same PR or follow-up PR: fix the existing OOS/COS OnePlus ACE 2V / Nord 3 / OnePlus Pad rows where `Turnip & Virgl` was mistakenly copied from Snapdragon rows — MT6983 has ARM Mali-G710, not Adreno.)*

---

## 2. PR Description Checklist

- **Device**: OnePlus Ace 2V (`PHP110`, ProjectID `22823`, MediaTek Dimensity 9000 `MT6983`, Mali-G710 MC10)
- **ROM Tested**: LineageOS 22.2 (`WuXing90` `ace2v/lineage-22.2`, Android 15 QPR2, `PHP110_15.0.0.901(CN01)` firmware base)
- **Kernel**: `5.10.209-android12-9-o-gb0bb096ffb03` (`android12-5.10` KMI Gen 9)
- **Artifacts**: Permanent GitHub Release with AnyKernel3 ZIPs (`clean` + `ksun`), `config_diff.txt`, and `SHA256SUMS.txt`

### Hardware Validation Summary (attach output of `scripts/device_verify.sh`)
- [ ] `dmesg | grep -iE 'disagrees about version|CRC mismatch|Unknown symbol|CFI failure'` -> **0 errors**
- [ ] `droidspaces check` -> **10/10 MUST PASS**, recommended + networking/Docker/Macvlan/IPv6/UserNS PASS
- [ ] Stock LineageOS hardware regression check -> Wi-Fi 6, BT, 5G/VoLTE, OV64B camera, UDFPS fingerprint, 80W SuperVOOC, speaker & Type-C audio all working
- [ ] Container runtime check -> Debian/Ubuntu ext4 sparse `rootfs.img`, `systemd` PID 1 (`0 failed units`), NAT + DNS, `docker run hello-world` (`overlay2`)
- [ ] Stability check -> Repeated terminal exit without watchdog reboot (Issue #390), VirGL rendering verified
