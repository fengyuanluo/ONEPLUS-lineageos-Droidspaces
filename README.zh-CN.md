<div align="center">

# OnePlus Ace 2V — LineageOS Droidspaces 内核与工具集

**为一加 Ace 2V（`PHP110` / `vitamin`，天玑 9000 `MT6983`）的 LineageOS 生态提供原生、零 kABI 破坏的 Droidspaces Linux 容器支持**

[![CI Build](https://img.shields.io/github/actions/workflow/status/fengyuanluo/ONEPLUS-lineageos-Droidspaces/build-kernel.yml?branch=main&style=flat-square&label=CI%20Build)](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/actions/workflows/build-kernel.yml)
![Kernel](https://img.shields.io/badge/Kernel-5.10.209%20GKI-2ea44f?style=flat-square)
![kABI CRC Gate](https://img.shields.io/badge/kABI%20CRC%20Gate-416%2F416%20.ko%20Passed-brightgreen?style=flat-square)
![Device Verified](https://img.shields.io/badge/Hardware%20Tested-Ace%202V%20PHP110-blue?style=flat-square)
![SoC](https://img.shields.io/badge/SoC-MT6983%20%7C%20Mali--G710-orange?style=flat-square)

[English](README.md) | **简体中文**

</div>

---

> [!CAUTION]
> **联发科 MT6983 硬件安全红线（刷机前必读）**
> 1. **本机物理上不存在 `init_boot` 分区**：内核（`Image.gz`）与通用 Ramdisk 均位于 `boot`（64 MB，Header v4），LineageOS Recovery 位于 `vendor_boot`。**严禁**刷写 `init_boot`。
> 2. **严禁刷写或修改 `dtbo.img`、`preloader`、`lk`**：MT6983 启用芯片级 SLA/DAA 锁死 BROM（开源 `mtkclient` 无法救砖），且 OnePlus LK 强制 1:1 校验原厂签名 `dtbo`。本项目 AnyKernel3 刷机包**仅替换 `boot` 分区内的 `Image.gz`**，不触碰任何其他分区。
> 3. **GPU 硬件事实**：Ace 2V 搭载 **ARM Mali-G710 MC10 (Valhall Gen 3 CSF)**，并非高通 Adreno，**物理上不支持 Turnip**。请使用 VirGL（开箱即用）或 glibc Mesa PanVK (kbase) + Zink + `mali_nsfix.ko`。

---

## 为什么需要本项目？

- **官包 OOS/COS 内核无法用于 LineageOS**：社区现有 Ace 2V Droidspaces 内核仅面向官方 ColorOS/OxygenOS（WildKernels 未压缩 `Image`），在 LineageOS `vitamin` 上会因 `Image.gz` 格式差异、`vendor_dlkm` 符号 CRC 偏移，以及 32 位 AnyKernel3 工具无法在纯 64 位 Android 15 Recovery 下运行而失败。
- **LineageOS `vitamin` 原版内核缺失容器特性**：原厂预编译内核 `5.10.209-android12-9-o-gb0bb096ffb03` 未开启 `SYSVIPC`、`POSIX_MQUEUE`、`IPC_NS`、`PID_NS`、`USER_NS`、`DEVTMPFS`、`MACVLAN`、`IP6_NF_NAT` 等必需项。
- **100% GKI kABI 安全 + 全量二进制门禁**：基于 `lineageos-on-vitamin/android_kernel_oneplus_mt6983` 源码树，固化 GKI 5.10 kABI 槽位保护补丁（`Slot 6_7_8` + `user_struct Slot 1` + `oplus_bsp_midas` 幽灵任务防护），严格对齐原厂工具链 **Android Clang 12.0.5 (`r416183b`) + ThinLTO + CFI Enforcing**，并在 CI 中对全部 **416 个原厂 `.ko` 驱动模块**执行二进制 ELF `__versions` CRC 全量比对（**19,790 / 19,790 符号 100% 匹配，0 mismatch**）。

---

## 真机实测验收状态

已在一加 Ace 2V 真机 **SELinux `Enforcing`** 模式下完成开机与容器全链路验证（**403 个驱动模块正常加载**）：

- **测试机型**：OnePlus Ace 2V（`PHP110` / `OP5927` / ProjectID `22823`）
- **测试 ROM**：`RisingOS_Revived-7.1-250619-1909-VANILLA-COMMUNITY-vitamin`（Android 15 QPR2，`lineage_vitamin-userdebug`，`WuXing90` `ace2v/lineage-22.2` 生态）
- **运行内核（`uname -r`）**：`5.10.209-android12-9-o-gb0bb096ffb03`

| 验证项 | 状态 | 实测说明 |
| :--- | :---: | :--- |
| **CI 二进制 kABI CRC 门禁** | ✅ 通过 | 全部 416 个原厂 `.ko` 模块 **0 冲突**（`19,790 / 19,790` 符号 CRC 完全一致） |
| **驱动加载与 SELinux** | ✅ 通过 | `SELinux Enforcing` 正常开机，**403 个**原厂内核模块全部正常加载 |
| **`droidspaces check` (v7.2.0)** | ✅ 通过 | **MUST 10/10**、**RECOMMENDED 10/10**、**OPTIONAL 12/14** |
| **Linux 容器运行（`systemd` / 网络 / Docker）** | ✅ 通过 | ext4 `rootfs.img`、`systemd` PID 1、NAT + DNS、Docker（`overlay2` + `iptables-legacy`）均完全正常 |
| **基础硬件功能** | ✅ 通过 | Wi-Fi 6 (`wlan_drv_gen4m_6983`)、蓝牙 (`bt_drv_6983`)、5G/基带 (`ccci_md_all`)、Mali-G710 GPU (`mali_kbase_mt6983`)、相机、充电 (`oplus_chg`)、扬声器 (`snd_soc_tfa98xx`)、触控与显示均正常 |
| **屏下光感指纹 (UDFPS)** | ⚠️ 待社区确认 | 内核模块 `uff_fp_driver.ko` 已正常加载且 0 CRC 报错；测试机本身屏下指纹不可用（不排除测试机原有屏幕/硬件或底包校准问题，非内核引入），欢迎其他机友反馈确认 |

<details>
<summary><b>点击展开真机 <code>droidspaces check</code> v7.2.0 完整输出</b></summary>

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
  [✗] CPU limit support       (为确保 5.10 GKI kABI 零破坏，刻意关闭 CONFIG_CFS_BANDWIDTH)
  [✓] CPU usage accounting
  [✗] Process limit support   (为确保 5.10 GKI kABI 零破坏，刻意关闭 CONFIG_CGROUP_PIDS)
  [✓] Sandboxing (user namespaces)

Summary:
  [✓] All required features found!
```

</details>

---

## 支持 ROM 与双变体发布矩阵

### 适配基准 ROM（Phase 1）
- **兼容范围**：所有基于 **`WuXing90` `ace2v/lineage-22.2`** 设备树、且原厂内核为 `5.10.209-android12-9-o-gb0bb096ffb03` 的 Android 15 QPR2 类原生 ROM（基于国行 ColorOS 15 `PHP110_15.0.0.901` 底包），包括 **LineageOS 22.2**、**RisingOS Revived 7.1**、**PixelOS 15** 等。
  *(注：上游 Mashopy 版 `lineageos-on-vitamin` 已移除 Ace 2V 支持，直刷会导致 OV64B 主摄异常。)*
- **后续扩展**：[configs/targets.json](configs/targets.json) 已预留 `5.10.226` / `5.10.236`（Android 16/17）扩展目标（Phase 3）。

### 双变体按需二选一

| 变体 | 内核包含内容 | 适用人群 |
| :--- | :--- | :--- |
| **`ksun`** *(推荐)* | Droidspaces 5.10 内核 + **纯净 KernelSU-Next（不含 SuSFS）** | 追求一步到位与 Droidspaces 最佳稳定性的用户 |
| **`clean`** | 纯净 Droidspaces 5.10 内核（**无内置 Root**） | 习惯使用 **Magisk（修补 `boot.img`）** 或 **APatch** 的用户 |

> [!NOTE]
> **为什么默认不集成 SuSFS？** Droidspaces 官方明确指出 SuSFS 的 `Hide sus mounts for all processes` 会拦截挂载与 cgroup 探测导致容器无法启动（Issue #386）。默认保持纯净 `ksun` 可彻底规避此问题。

---

## 快速上手

### 1. 通过 LineageOS Recovery 侧载刷入（推荐）
刷入前请务必保留一份当前 ROM 的原厂 `boot.img` 备份（异常时可通过 `fastboot flash boot stock_boot.img` 秒级恢复）。

```bash
# 重启至 LineageOS Recovery（位于 vendor_boot）
adb reboot recovery

# 在手机 Recovery 中选择：Apply Update -> Apply from ADB
adb sideload AK3_OnePlus_Ace2V_los-22.2_Droidspaces_ksun_YYYYMMDD.zip
```
本仓库打包脚本强制使用 **64 位 ARM64 `magiskboot` 与 `busybox`**（基于 `WildKernels/AnyKernel3@gki-2.0`），确保在纯 64 位 Android 15 Recovery 下可直接侧载成功。

### 2. 本地编译（或直接使用 GitHub Actions）
```bash
# 1. 仅校验补丁在目标 5.10.209 内核树上是否 0 冲突应用
./scripts/build_kernel.sh --target los-22.2 --variant clean --dry-run-patches

# 2. 完整编译（自动运行 verify_config.py + 416 个 .ko 二进制 kABI CRC 门禁）
./scripts/build_kernel.sh --target los-22.2 --variant ksun

# 3. 打包 64 位 AnyKernel3 刷机包（自动防呆拦截 dtbo 及 32 位工具）
./scripts/package_ak3.sh \
  --image out/los-22.2-ksun/Image.gz \
  --target los-22.2 \
  --variant ksun
```

### 3. 只读真机验收脚本
仅通过 `adb` 读取系统状态并输出本地报告，不在手机内写入任何残留文件：
```bash
./scripts/device_verify.sh device_validation_report.md
```

---

## 文档索引

| 文档 | 内容简介 |
| :--- | :--- |
| [刷机、A/B OTA 保活与防砖指南](docs/FLASHING_AND_OTA.md) | MT6983 分区真相、侧载步骤、OTA 升级保活流程与安全红线 |
| [天玑 9000 Mali-G710 GPU 加速与 Anland 6.x](docs/MALI_G710_GPU_AND_ANLAND.md) | VirGL 与 PanVK (kbase)+Zink 对比、`mali_nsfix.ko`、`softpipe` 避坑与 4K 硬解 |
| [实战排障手册](docs/TROUBLESHOOTING.md) | CRC/CFI 诊断、`systemd 259+`、SELinux 审计风暴（#390）、Docker `iptables-legacy`、VPN 与 DNS |
| [Droidspaces 官方社区收录 PR 模板](docs/UPSTREAM_PR_TEMPLATE.md) | 提交给 `ravindu644/Droidspaces-OSS` 官方支持列表的表格与验收清单 |

---

## 路线图

- [x] **Phase 1**：仓库架构、固化 GKI 5.10 kABI 补丁、Kconfig 安全门禁、416 模块二进制 ELF CRC 全量校验、64 位 ARM64 AnyKernel3 打包与双变体 GitHub Actions CI。
- [x] **Phase 2**：一加 Ace 2V（`PHP110`，RisingOS Revived 7.1 / `lineage_vitamin` Android 15）真机全链路验证——SELinux Enforcing、403 模块加载、`droidspaces check` MUST 10/10 + RECOMMENDED 10/10 + OPTIONAL 12/14、Linux 容器（`systemd` + NAT + DNS + Docker）全部通过。*（屏下指纹待其他设备社区确认。）*
- [ ] **Phase 3**：Mali-G710 `mali_nsfix.ko` + PanVK/Zink + Anland 6.x 生态集成、`5.10.226` / `5.10.236`（Android 16/17）内核目标扩展、实验分支评估社区 `MAIN/EXT` Cgroup 限额补丁（经二进制 CRC 门禁验证）。
- [x] **Phase 4**：已发布永久 [`v1.0.0`](https://github.com/fengyuanluo/ONEPLUS-lineageos-Droidspaces/releases/tag/v1.0.0) GitHub Release 并向 `ravindu644/Droidspaces-OSS` 提交官方社区支持 PR（[PR #410](https://github.com/ravindu644/Droidspaces-OSS/pull/410)）。

---

## 致谢与上游项目

- [Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) — 容器运行环境与 GKI 5.10 kABI 参考补丁
- [lineageos-on-vitamin](https://github.com/lineageos-on-vitamin/android_kernel_oneplus_mt6983) — 规范的 MT6983 `lineage-22.2` 内核源码树
- [WuXing90](https://github.com/WuXing90/android_device_oneplus_vitamin) — 一加 Ace 2V（`PHP110`）Android 15/16 LineageOS 生态维护
- [KernelSU-Next](https://github.com/KernelSU-Next/KernelSU-Next) & [WildKernels/AnyKernel3](https://github.com/WildKernels/AnyKernel3) — 纯净 Root 与 ARM64 GKI 2.0 AnyKernel3 工具链
