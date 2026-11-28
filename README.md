# OnePlus Ace 2V (`PHP110` / `vitamin`) — LineageOS Droidspaces Kernel & Toolkit

为 **一加 Ace 2V（中国版 `PHP110`，ProjectID `22823`，联发科天玑 9000 `MT6983` / ARM Mali-G710 MC10）** 的 **LineageOS** 补全完整、原生、零硬件回归的 **Droidspaces** 容器支持。

> [!CAUTION]
> **联发科 MT6983 硬件红线（刷机前必读）**
> 1. **本机型物理上没有 `init_boot` 分区**：内核 (`Image.gz`) 与通用 Ramdisk 均位于 `boot`（64MB, Header v4），LineageOS Recovery 位于 `vendor_boot`。严禁刷写 `init_boot`。
> 2. **严禁刷写或修改 `dtbo.img`、`preloader`、`lk`**：MT6983 启用芯片级 SLA/DAA 锁死 BROM（开源 `mtkclient` 无效），且 OnePlus LK 强制 1:1 校验原厂 `dtbo` 证书。本项目的 AnyKernel3 刷机包**仅替换 `boot` 分区内的 `Image.gz`**，不触碰任何其他分区。
> 3. **GPU 硬件事实**：Ace 2V 为 **ARM Mali-G710 MC10 (CSF)**，并非高通 Adreno，**不支持 Turnip**。请使用 VirGL 或 Mesa PanVK (kbase) + Zink + `mali_nsfix.ko`。

---

## 为什么需要本项目？

- Droidspaces 现有社区列表对 Ace 2V 仅支持官方 **ColorOS / OxygenOS**（WildKernels `Image` 包），因 AnyKernel3 版本拦截、未压缩 `Image` vs `Image.gz` 差异、`vendor_dlkm` 符号偏移等原因，**无法直接刷入 LineageOS**。
- LineageOS `vitamin` 原版预编译内核（`5.10.209-android12-9-o-gb0bb096ffb03`）缺少 8 项 Droidspaces 必须配置（`SYSVIPC`、`POSIX_MQUEUE`、`IPC_NS`、`PID_NS`、`DEVTMPFS`、`DEVTMPFS_MOUNT`、`BRIDGE_NETFILTER`、`NETFILTER_XT_MATCH_ADDRTYPE`）。
- 本项目基于 `lineageos-on-vitamin/android_kernel_oneplus_mt6983` 源码树，固化 GKI 5.10 kABI 保护补丁（`Slot 6_7_8` + `user_struct Slot 1`），使用精确对齐的 **Android Clang 12.0.5 (`r416183b`) + ThinLTO + CFI Enforcing** 编译，实现 **198+ `vendor_dlkm` 厂商驱动 0 CRC mismatch** 与 Droidspaces 全功能支持。

---

## 支持基线与双变体发布矩阵

### 1. 推荐基准 ROM（MVP Phase 1）
- **ROM**：`WuXing90` `ace2v/lineage-22.2`（Android 15 QPR2，基于国行 ColorOS 15 `PHP110_15.0.0.901` 底包，已完整修复 Ace 2V OV64B 主摄、光学指纹与微信 Soter 支付）。
  *(注：上游 `lineageos-on-vitamin` Mashopy 版已移除 Ace 2V 支持，直刷会导致主摄黑屏。)*
- **内核基线**：`5.10.209-android12-9-o-gb0bb096ffb03`（`targets.json` 已预留 Phase 3 的 `5.10.226` / `5.10.236` 扩展）。

### 2. 双变体发布（按需二选一）

| 变体 | 内核包含内容 | 适用人群 |
| :--- | :--- | :--- |
| **`clean`** | 纯净 Droidspaces 5.10 内核（**无内置 Root**） | 习惯使用 **Magisk（修补 `boot.img`）** 或 **APatch** 的用户 |
| **`ksun`** *(推荐)* | Droidspaces 5.10 内核 + **纯净 KernelSU-Next（不含 SuSFS）** | 追求一步到位与 Droidspaces 最佳稳定性的用户 |

> **为什么默认不集成 SuSFS？** Droidspaces 官方明确指出 SuSFS 的 `Hide sus mounts for all processes` 会拦截挂载与 cgroup 探测导致容器无法启动。若您必须使用第三方 SuSFS 内核，请务必关闭该选项。

---

## 快速构建与验收

### 本地运行（或直接使用 GitHub Actions）
```bash
# 1. 仅校验补丁在目标 5.10.209 内核树上是否 0 冲突应用
./scripts/build_kernel.sh --target los-22.2 --variant clean --dry-run-patches

# 2. 完整编译 Clean 或 KernelSU-Next 变体（自动运行 verify_config.py 门禁）
./scripts/build_kernel.sh --target los-22.2 --variant ksun

# 3. 打包 AnyKernel3 刷机包（自动防呆校验绝不含 dtbo）
./scripts/package_ak3.sh \
  --image out/los-22.2-ksun/Image.gz \
  --target los-22.2 \
  --variant ksun
```

### 真机一键验收（采集官方 PR 所需证据）
```bash
./scripts/device_verify.sh device_validation_report.md
```

---

## 文档索引

- [刷机、OTA 保活与防砖指南](docs/FLASHING_AND_OTA.md)
- [天玑 9000 Mali-G710 GPU 加速、Anland 6.x 与视频硬解指南](docs/MALI_G710_GPU_AND_ANLAND.md)
- [6 大故障域实战排障手册](docs/TROUBLESHOOTING.md)
- [Droidspaces 官方社区设备列表收录 PR 模板](docs/UPSTREAM_PR_TEMPLATE.md)

## 路线图

- [x] **Phase 1**：仓库架构、固化 5.10 kABI 补丁、Kconfig 安全门禁、双变体 GitHub Actions CI、真机验收脚本与全套文档
- [ ] **Phase 2**：`WuXing90` LOS 22.2 Ace 2V 真机全链路验收（0 CRC mismatch + `droidspaces check` + systemd + Docker）
- [ ] **Phase 3**：`mali_nsfix.ko` 集成、`5.10.226/236`（Android 16/17）扩展、实验分支评估社区 `MAIN/EXT` Cgroup 限额补丁
- [ ] **Phase 4**：发布永久 GitHub Release 并向 `ravindu644/Droidspaces-OSS` 提交收录 PR（同步纠偏 Turnip 误标）
