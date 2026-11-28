# 天玑 9000 (Mali-G710 MC10) 图形加速、Anland 桌面与多媒体方案

OnePlus Ace 2V 搭载 **ARM Mali-G710 MC10（Valhall Gen 3，ARM 第一代 CSF 命令流前端架构）**，其 GPU 与显示栈与高通 Adreno 有本质区别。

> [!IMPORTANT]
> **官方社区设备表误标纠偏**：
> 既有 OOS/COS 条目将 Ace 2V 误标为 `Turnip & Virgl`。**Turnip 是高通 Adreno 专有 Vulkan 驱动，Mali-G710 物理上绝无法运行 Turnip**。此外，开源内核驱动 **Panfrost 不支持 CSF 架构**，而 **Panthor 要求 Linux 6.10+**，在 5.10 GKI 上完全不可行。

---

## 1. Mali-G710 图形加速路线对比与推荐排序

| 优先级 | 方案 | 特性与性能 | 适用场景与配置要点 |
| :---: | :--- | :--- | :--- |
| **1 (保底开箱)** | **VirGL (`--virgl`)** | 零内核补丁、开箱即用；30~45 FPS；仅 OpenGL ES（无 Vulkan） | MVP 首测、轻量 GUI 应用与排障基准 |
| **2 (原生首选)** | **glibc Mesa PanVK (kbase v26.3.1+) + Mesa Zink** | 直接通过 `/dev/mali0` (ioctl `0x80`) 通信；**原生 Vulkan 1.4 + OpenGL**；性能损耗 <5% | 完整 KDE/XFCE 桌面、3D 渲染与高性能场景 |
| **3 (实验备选)** | `Droidspaces-Mali` (`libhybris` + Vendor Blobs) | 依赖宿主 `/vendor/lib64/egl/mt6983/libGLES_mali.so` + `vgem.ko` | **LineageOS 22.2 (A15) 慎用**：A15 废弃 VNDK 且 bionic TLS 易引发崩溃 |
| **4 (排障软解)** | **`softpipe`** | 纯 CPU 渲染 | **避坑**：MTK 5.10 下 `llvmpipe` 存在 futex 永久死锁（CPU 0% 假死），排障必须用 `softpipe` |

---

## 2. 启用原生 PanVK (kbase) + Zink 的关键步骤（Phase 3 生态）

### 2.1 解决 `mali_kbase` 跨 PID Namespace 失败 (`mali_nsfix.ko`)
原厂 `mali_kbase_mt6983.ko` 在创建 GPU 上下文时调用 `find_get_pid(current->tgid)`，在容器独立 PID 命名空间内查找宿主 PID 会返回 `NULL` 并报 `-ESRCH` / `-ENOMEM`。
- **解法**：通过 KernelSU/Magisk 加载社区模块 `mali_nsfix.ko`（来自 `misaka5202/droidspaces-lkm` 对应 `android12-5.10`），自动通过 kprobe 重定向 `mali_kbase` 的 PID 查找，无需替换原厂 `vendor_dlkm`。

### 2.2 容器内环境变量与防看门狗调优
1. 驱动版本**必须锁定 `panvk-kbase >= v26.3.1`**（修复早期 CSF tiler heap OOM 触发整机看门狗重启问题）。
2. 在容器 `/etc/environment` 中写入：
   ```bash
   VK_ICD_FILENAMES=/etc/vulkan/icd.d/panvk_g.json
   GALLIUM_DRIVER=zink
   MESA_LOADER_DRIVER_OVERRIDE=zink
   DRIRC_CONFIGURATION=pan_enable_vertex_pipeline_stores_atomics=false
   ```
3. 建议限制单纹理尺寸不超过 `4096`，避免 CSF 虚拟显存上报 `0xFFFFFFFF` 引发图集 OOM。

### 2.3 排障回退到 `softpipe`（避开 `llvmpipe` 死锁）
若图形程序启动后画面冻结且 CPU 占用 `0%`，请勿使用 `llvmpipe`，强制切换 `softpipe` 排查：
```bash
export GALLIUM_DRIVER=softpipe
export MESA_LOADER_DRIVER_OVERRIDE=swrast
export LIBGL_ALWAYS_SOFTWARE=1
```

---

## 3. 显示输出、音频与 4K 硬件视频解码

### 3.1 显示输出（Ace 2V 物理限制：USB-C 2.0，无 DP-Alt Mode）
Ace 2V 的 Type-C 接口**不支持有线视频输出 (DP-Alt)**：
- **机内桌面首推**：**Anland 6.x**（`waylandbridge` + BLAST 零拷贝 Wayland，延迟 `<16ms`，支持 60~120Hz，完美兼容 LineageOS 22.2 / Android 15）。
- **传统 X11 桌面**：**Termux-X11**（稳定配合 VirGL）。
- **外接大屏**：无线局域网使用 **Sunshine + Moonlight**（60 FPS）；有线唯一选择为 **DisplayLink USB 2.0 扩展坞**（需 EVDI 驱动）。

### 3.2 容器音频与硬件视频解码
- **音频**：启用 Droidspaces 内置 PulseAudio 转发（`127.0.0.1:4713` 或共享 Socket）；Anland 6.x 原生支持扬声器与麦克风双向转发。
- **视频硬解**：使用 **`ravindu644/droidspaces-media-decode`**（本地 TCP 端口 `20003` 代理调用宿主 Android MediaCodec `c2.mtk.avc.decoder` / `c2.mtk.hevc.decoder`），绕开 SELinux 与 MTK V4L2 secure 节点 SysMMU Panic，4K 硬解 CPU 占用 `<15%`。
