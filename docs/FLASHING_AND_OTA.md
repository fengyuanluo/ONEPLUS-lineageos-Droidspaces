# 一加 Ace 2V (`PHP110`) LineageOS 刷机、OTA 保活与安全红线指南

## 1. 硬件分区真相与防砖红线

OnePlus Ace 2V (`PHP110`, ProjectID `22823`, MT6983) 虽出厂搭载 Android 13，但底层沿用 **Android 12 GKI 5.10 (`BOARD_BOOT_HEADER_VERSION := 4`)** 分区架构：

| 分区 | 大小 | 存放内容 | 本项目是否触碰 |
| :--- | :---: | :--- | :---: |
| `boot_a` / `boot_b` | 64 MB | **GKI 内核 (`Image.gz`) + Generic Ramdisk + `mt6983.dtb`** | ✅ **仅替换其中的 `Image.gz`** |
| `vendor_boot_a` / `vendor_boot_b` | 64 MB | Vendor Ramdisk + 早期 `.ko` + **LineageOS Recovery** | ❌ 绝不触碰（Recovery 安全） |
| `dtbo_a` / `dtbo_b` | 8 MB | OEM 证书签名 DTBO (`0x58881688`) | ❌ **严禁触碰（改即硬砖）** |
| `vendor_dlkm` | 动态 | 416 个联发科/一加原厂闭源驱动 `.ko`（真机运行加载 403 个） | ❌ 绝不触碰（CI 全量校验 0/416 CRC 冲突） |
| `init_boot` | **不存在** | — | ❌ **物理无此分区** |

> [!CAUTION]
> **联发科 MT6983 变砖红线**：
> - 绝不要执行 `fastboot flash init_boot ...`（分区不存在）。
> - 绝不要刷入自编译的 `dtbo.img`，也绝不要使用任何批量刷入 `preloader`/`lk`/`sspm`/`tee` 的脚本。MT6983 硬件启用 SLA/DAA 锁死 BROM，开源 `mtkclient` 无法救砖。
> - 跨刷或切换底包前，强烈建议备份 `ocdt`、`nvram`、`nvdata`（保存 IMEI 与基带校准参数）。

---

## 2. 前置条件与首次刷入步骤

### 2.1 前置要求
1. 手机已解锁 Bootloader，并刷入面向 Ace 2V 适配的 **Android 15 LineageOS 22.2 系 ROM**（推荐 `WuXing90` `ace2v/lineage-22.2` 生态，如 LineageOS 22.2 / RisingOS Revived 7.1 / PixelOS 15，原厂内核为 `5.10.209-android12-9-o-gb0bb096ffb03`，基于国行 ColorOS 15 `PHP110_15.0.0.901` 底包）。
2. 从本仓库 GitHub Releases 下载与你 Root 方案匹配的 AnyKernel3 ZIP（内置纯 64 位 ARM64 `magiskboot` 与 `busybox`，原生兼容 Android 15 纯 64 位 Recovery）：
   - **选 `ksun` 变体**：无需预先安装 Magisk（如已装 Magisk 建议先卸载或直接覆盖 `boot`）。
   - **选 `clean` 变体**：适合 Magisk / APatch 用户。
3. **强制备份原厂 `boot.img`**：刷入前保留当前可用 ROM 的 `boot.img`，万一异常可随时进入 Fastboot 执行 `fastboot flash boot stock_boot.img` 瞬间恢复。

### 2.2 刷入方式 A：通过 LineageOS Recovery 侧载（最安全推荐）
1. 手机重启至 LineageOS Recovery（位于 `vendor_boot`，`adb reboot recovery`）。
2. 选择 **Apply Update -> Apply from ADB**。
3. 电脑端执行：
   ```bash
   adb sideload AK3_OnePlus_Ace2V_los-22.2_Droidspaces_ksun_YYYYMMDD.zip
   ```
   *(若 Lineage Recovery 提示签名校验失败，选择 `Yes` 继续安装。)*
4. 安装完成选择 **Reboot system now**。

### 2.3 刷入方式 B：在已 Root 环境下直接刷入（Horizon Kernel Flasher / KernelSU / Franco）
- 也可在已获取 Root 的系统内使用支持 AnyKernel3 的内核刷入工具（如 Kernel Flasher）直接选择 ZIP 刷入当前活跃槽位并重启。

### 2.4 首次配置 Droidspaces
1. 安装最新 **Droidspaces APK（要求 `>= v7.2.0`）**。
2. 授予 Root 权限：
   - **KernelSU-Next (`ksun`)**：安装 KernelSU-Next Manager，在“超级用户”列表中为 Droidspaces 授权。
   - **Magisk (`clean`)**：刷完 `clean` 内核重启后，用 Magisk App 修补当前 `boot.img` 并刷入，授权 Droidspaces。
3. 打开 Droidspaces -> **Get Started -> Check Root Access**，等待自动安装后端与 Boot Module，按提示重启手机。
4. 重启后确认 Home 页显示 **`Backend: Installed` + `DAEMON` 标签**（Magisk/APatch 用户**必须**处于 Daemon 模式）。
5. 进入 **Settings -> Requirements -> Check Requirements**，验证 MUST 项全部绿灯。
6. 创建容器时**务必使用默认 ext4 稀疏镜像 (`rootfs.img`)**，严禁使用目录型容器。

---

## 3. LineageOS A/B OTA 升级后的可靠保活流程

LineageOS OTA 更新会将官方纯净 `boot.img` 写入**非活跃槽位（Inactive Slot）**。由于 Android A/B 的 `postinstall` (`addon.d-v2`) 在 SELinux Enforcing 下通常被禁止直接 `dd` 写入块设备 `boot_<other_slot>`，请遵循以下 **100% 可靠的 OTA 流程**：

1. 在系统更新器或 Recovery 完成 LineageOS OTA 安装。
2. **在重新启动进入系统之前**（或 OTA 重启进新槽位后立即重启至 Recovery）：
   - **方法 1（Recovery 侧载，通用最稳）**：OTA 完成后进入 LineageOS Recovery，直接再次 `adb sideload AK3_OnePlus_Ace2V_...zip`（AnyKernel3 会自动检测目标槽位并替换 `Image.gz`）。
   - **方法 2（`clean` + Magisk 用户）**：先刷完 AnyKernel3 ZIP -> 重启进系统或使用 Magisk 的“安装到未使用的槽位（OTA 后）”。
3. **跨小版本警告**：若某次 LineageOS 大版本更新更换了底层内核小版本（例如从 `5.10.209` 升级到 `5.10.226` 或 `5.10.236`），请先确认本仓库 Releases 已发布对应新小版本的构建包后再刷入，避免跨小版本混刷引起 `vendor_dlkm` CRC 不匹配！
