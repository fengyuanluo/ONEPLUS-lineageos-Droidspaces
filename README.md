<div align="center">

# OnePlus Ace 2V — LineageOS Droidspaces Kernel

**Native Linux Container (`Droidspaces`) Kernel & Toolkit for OnePlus Ace 2V (`PHP110` / `vitamin`, MT6983 Dimensity 9000)**

[![CI Build](https://img.shields.io/github/actions/workflow/status/fengyuanluo/ONEPLUS-lineageos-Droidspaces/build-kernel.yml?branch=main&style=flat-square&label=CI%20Build)](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/actions/workflows/build-kernel.yml)
![Kernel](https://img.shields.io/badge/Kernel-5.10.209%20GKI-2ea44f?style=flat-square)
![kABI CRC Gate](https://img.shields.io/badge/kABI%20CRC%20Gate-416%2F416%20.ko%20Passed-brightgreen?style=flat-square)
![Device Verified](https://img.shields.io/badge/Hardware%20Tested-Ace%202V%20PHP110-blue?style=flat-square)
![SoC](https://img.shields.io/badge/SoC-MT6983%20%7C%20Mali--G710-orange?style=flat-square)

**English** | [简体中文](README.zh-CN.md)

</div>

---

> [!CAUTION]
> **MediaTek MT6983 Hardware Safety Redlines — Read Before Flashing**
> 1. **No `init_boot` partition exists on this device**: Both the GKI kernel (`Image.gz`) and Generic Ramdisk live inside `boot` (64 MB, Header v4). LineageOS Recovery lives in `vendor_boot`. **Never** flash `init_boot`.
> 2. **Never flash or modify `dtbo.img`, `preloader`, or `lk`**: MT6983 enforces hardware SLA/DAA BROM locks (`mtkclient` cannot unbrick it), and OnePlus LK strictly validates stock-signed `dtbo`. Our AnyKernel3 package **replaces only `Image.gz` inside `boot`** and leaves all other partitions untouched.
> 3. **GPU Architecture**: Ace 2V uses **ARM Mali-G710 MC10 (Valhall Gen 3 CSF)**, *not* Qualcomm Adreno. **Turnip is physically unsupported.** Use VirGL (out-of-the-box) or glibc Mesa PanVK (kbase) + Zink + `mali_nsfix.ko`.

---

## Why This Project?

- **OOS/COS kernels do not work on LineageOS**: Existing community Droidspaces kernels for Ace 2V target ColorOS/OxygenOS (WildKernels uncompressed `Image`), which fail on LineageOS `vitamin` due to `Image.gz` vs `Image` format mismatch, `vendor_dlkm` KMI/CRC divergence, and 32-bit AnyKernel3 binaries failing in 64-bit-only Android 15 Recovery.
- **Stock LineageOS `vitamin` kernel lacks container support**: The stock `5.10.209-android12-9-o-gb0bb096ffb03` kernel omits `SYSVIPC`, `POSIX_MQUEUE`, `IPC_NS`, `PID_NS`, `USER_NS`, `DEVTMPFS`, `MACVLAN`, and `IP6_NF_NAT`.
- **100% GKI kABI-safe, binary-verified builds**: Built directly from `lineageos-on-vitamin/android_kernel_oneplus_mt6983` with pinned GKI 5.10 kABI patches (`Slot 6_7_8` + `user_struct Slot 1` + `oplus_bsp_midas` ghost-task sentinel), compiled with exact stock toolchain **Android Clang 12.0.5 (`r416183b`) + ThinLTO + CFI Enforcing**, and gated in CI by an automated binary ELF `__versions` check against all **416 stock `.ko` modules** (**19,790 / 19,790** symbol CRCs matched, **0 mismatches**).

---

## Real-Device Validation Status

Verified on real hardware with **SELinux `Enforcing`** and **403 loaded kernel modules**:

- **Device**: OnePlus Ace 2V (`PHP110` / `OP5927` / ProjectID `22823`)
- **Tested ROM**: `RisingOS_Revived-7.1-250619-1909-VANILLA-COMMUNITY-vitamin` (Android 15 QPR2, `lineage_vitamin-userdebug`, `WuXing90` `ace2v/lineage-22.2` tree)
- **Kernel (`uname -r`)**: `5.10.209-android12-9-o-gb0bb096ffb03`

| Subsystem | Status | Notes |
| :--- | :---: | :--- |
| **CI Binary kABI CRC Gate** | ✅ Pass | **0 mismatches** across all 416 stock `.ko` modules (`19,790 / 19,790` vmlinux symbols) |
| **Runtime Kernel Modules & SELinux** | ✅ Pass | **403** vendor modules loaded cleanly under `SELinux Enforcing` |
| **`droidspaces check` (v7.2.0)** | ✅ Pass | **10/10 MUST**, **10/10 RECOMMENDED**, **12/14 OPTIONAL** |
| **Linux Containers (`systemd` / NAT / Docker)** | ✅ Pass | Full ext4 `rootfs.img`, `systemd` PID 1, NAT + DNS, Docker (`overlay2` + `iptables-legacy`) |
| **Core Hardware** | ✅ Pass | Wi-Fi 6 (`wlan_drv_gen4m_6983`), Bluetooth (`bt_drv_6983`), 5G/Modem (`ccci_md_all`), Mali-G710 GPU (`mali_kbase_mt6983`), Cameras, Charging (`oplus_chg`), Audio (`snd_soc_tfa98xx`), Touch & Display |
| **Under-Display Fingerprint (UDFPS)** | ⚠️ Unverified | `uff_fp_driver.ko` loads cleanly (0 CRC errors); UDFPS was non-functional on the test unit (suspected pre-existing hardware/display calibration fault on the test device, not kernel-induced). Community confirmation welcome! |

<details>
<summary><b>Click to expand real-device <code>droidspaces check</code> v7.2.0 output</b></summary>

```text
Droidspaces v7.2.0 - Checking system requirements...

[MUST HAVE]
  [✓] Root privileges
  [✓] Linux version
  [✓] PID namespace
  [✓] Mount namespace
  [✓] UTS namespace
  [✓] IPC namespace
  [✓] pivot_root syscall
  [✓] /proc filesystem
  [✓] /sys filesystem
  [✓] Seccomp support

[RECOMMENDED]
  [✓] epoll support
  [✓] signalfd support
  [✓] PTY support
  [✓] devpts support
  [✓] Loop device
  [✓] ext4 filesystem
  [✓] Cgroup v2 support
  [✓] Cgroup namespace
  [✓] New mount API
  [✓] devtmpfs support

[OPTIONAL]
  [✓] FUSE support
  [✓] TUN/TAP support
  [✓] OverlayFS support
  [✓] Network namespace
  [✓] Bridge device support
  [✓] Veth pair support
  [✓] Macvlan support
  [✓] IPv6 NAT support
  [✓] Memory limit support
  [✓] Swap limit support
  [✗] CPU limit support       (CONFIG_CFS_BANDWIDTH intentionally disabled to preserve GKI 5.10 kABI)
  [✓] CPU usage accounting
  [✗] Process limit support   (CONFIG_CGROUP_PIDS intentionally disabled to preserve GKI 5.10 kABI)
  [✓] Sandboxing (user namespaces)

Summary:
  [✓] All required features found!
```

</details>

---

## Supported ROMs & Dual Release Variants

### Compatible ROM Baseline (Phase 1)
- **Target ROMs**: Android 15 QPR2 ROMs built from **`WuXing90`'s `ace2v/lineage-22.2`** tree shipping stock kernel `5.10.209-android12-9-o-gb0bb096ffb03` (ColorOS 15 `PHP110_15.0.0.901` firmware base) — including **LineageOS 22.2**, **RisingOS Revived 7.1**, and **PixelOS 15**.
  *(Note: Upstream `lineageos-on-vitamin` by Mashopy dropped Ace 2V support; flashing Mashopy ROMs directly breaks the OV64B main camera.)*
- **Future Targets**: `configs/targets.json` already reserves `5.10.226` and `5.10.236` entries for Android 16/17 ROMs (Phase 3).

### Choose Your Kernel Variant

| Variant | What's Inside | Recommended For |
| :--- | :--- | :--- |
| **`ksun`** *(Recommended)* | Droidspaces 5.10 GKI Kernel + **Clean KernelSU-Next (No SuSFS)** | Turnkey experience and maximum Droidspaces stability |
| **`clean`** | Pure Droidspaces 5.10 GKI Kernel (**No built-in Root**) | Users who prefer **Magisk** (patched `boot.img`) or **APatch** |

> [!NOTE]
> **Why is SuSFS excluded by default?** Upstream Droidspaces explicitly warns that SuSFS's *"Hide sus mounts for all processes"* intercepts mount & cgroup probes and breaks container startup (Issue #386). Keeping `ksun` clean avoids this completely.

---

## Quick Start

### 1. Flash via LineageOS Recovery (`adb sideload`)
Always keep a backup of your ROM's stock `boot.img` before flashing (`fastboot flash boot stock_boot.img` restores instantly).

```bash
# Reboot into LineageOS Recovery (located in vendor_boot)
adb reboot recovery

# On the device: Apply Update -> Apply from ADB
adb sideload AK3_OnePlus_Ace2V_los-22.2_Droidspaces_ksun_YYYYMMDD.zip
```
Our packaging script enforces **64-bit ARM64 `magiskboot` & `busybox`** (via `WildKernels/AnyKernel3@gki-2.0`) so `adb sideload` works cleanly on 64-bit-only Android 15 Recovery.

### 2. Build Locally (or Use GitHub Actions)
```bash
# 1. Dry-run patch check against the pinned 5.10.209 kernel tree
./scripts/build_kernel.sh --target los-22.2 --variant clean --dry-run-patches

# 2. Full build (runs verify_config.py + 416-module binary kABI CRC gate)
./scripts/build_kernel.sh --target los-22.2 --variant ksun

# 3. Package 64-bit AnyKernel3 ZIP (aborts if dtbo or 32-bit tools are detected)
./scripts/package_ak3.sh \
  --image out/los-22.2-ksun/Image.gz \
  --target los-22.2 \
  --variant ksun
```

### 3. Run Read-Only Real-Device Verification
Collects `lsmod`, `dmesg` CRC/CFI audit, SELinux status, and `droidspaces check` output without modifying anything on the phone:
```bash
./scripts/device_verify.sh device_validation_report.md
```

---

## Documentation

| Guide | Description |
| :--- | :--- |
| [Flashing, A/B OTA & Anti-Brick Guide](docs/FLASHING_AND_OTA.md) *(zh-CN)* | MT6983 partition layout, sideload steps, A/B OTA survival, and safety rules |
| [Mali-G710 GPU, PanVK & Anland 6.x](docs/MALI_G710_GPU_AND_ANLAND.md) *(zh-CN)* | VirGL vs PanVK (kbase) + Zink, `mali_nsfix.ko`, `softpipe` workaround, 4K MediaCodec decode |
| [Troubleshooting Handbook](docs/TROUBLESHOOTING.md) *(zh-CN)* | Solutions for CRC/CFI, `systemd 259+`, SELinux audit storm (#390), Docker `iptables-legacy`, VPN & DNS |
| [Upstream Droidspaces PR Template](docs/UPSTREAM_PR_TEMPLATE.md) *(EN)* | Ready-to-submit row & checklist for `ravindu644/Droidspaces-OSS` |

---

## Roadmap

- [x] **Phase 1**: Repository architecture, pinned GKI 5.10 kABI patches, Kconfig safety gate, mandatory 416-module binary ELF CRC gate, 64-bit ARM64 AnyKernel3 packaging, and dual-variant GitHub Actions CI.
- [x] **Phase 2**: Real-device validation on OnePlus Ace 2V (`PHP110`, RisingOS Revived 7.1 / `lineage_vitamin` Android 15) — SELinux Enforcing, 403 modules loaded, `droidspaces check` 10/10 MUST + 10/10 RECOMMENDED + 12/14 OPTIONAL, full Linux container (`systemd` + NAT + DNS + Docker) verified. *(Community confirmation welcome for UDFPS.)*
- [ ] **Phase 3**: Mali-G710 `mali_nsfix.ko` + PanVK/Zink + Anland 6.x integration, `5.10.226` / `5.10.236` (Android 16/17) targets, and optional experimental `MAIN/EXT` cgroup-limit branch (gated by binary CRC check).
- [x] **Phase 4**: Published permanent [`v1.0.0`](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/releases/tag/v1.0.0) GitHub Release and submitted community device support PR to `ravindu644/Droidspaces-OSS` ([PR #410](https://github.com/ravindu644/Droidspaces-OSS/pull/410)).

---

## Credits & Upstream

- [Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) — Container runtime & GKI 5.10 kABI reference patches
- [lineageos-on-vitamin](https://github.com/lineageos-on-vitamin/android_kernel_oneplus_mt6983) — Clean MT6983 `lineage-22.2` kernel source tree
- [WuXing90](https://github.com/WuXing90/android_device_oneplus_vitamin) — Ace 2V (`PHP110`) Android 15/16 LineageOS device ecosystem
- [KernelSU-Next](https://github.com/KernelSU-Next/KernelSU-Next) & [WildKernels/AnyKernel3](https://github.com/WildKernels/AnyKernel3) — Clean root & ARM64 GKI 2.0 AnyKernel3 toolchain
