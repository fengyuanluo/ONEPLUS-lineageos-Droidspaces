# OnePlus Ace 2V (LineageOS) + Droidspaces 实战排障手册

本手册汇总 6 大故障域的高频与致命问题，均附精确诊断命令与已验证解决方案。

---

## 1. 刷机、驱动模块与启动故障

### 1.1 刷核后 Wi-Fi/蓝牙/触控/相机失灵或黑屏 Bootloop
- **诊断**（主机侧过滤，避免 Android `su -c` 引号嵌套问题）：
  ```bash
  adb shell "su -c dmesg" | grep -iE "disagrees about version|CRC mismatch|Unknown symbol|CFI failure" | head -n 40
  ```
- **原因**：① 刷入了不匹配当前 ROM 内核小版本的内核包；② 编译时遗漏 5.10 kABI 补丁或误开了非 GKI 安全选项（`CONFIG_CFS_BANDWIDTH` / `CONFIG_CGROUP_PIDS` / `CONFIG_BRIDGE_NETFILTER` / `CONFIG_NF_TABLES` / `CONFIG_VLAN_8021Q` / `CONFIG_DEVTMPFS_MOUNT`）；③ 未使用 `clang-r416183b` + ThinLTO 引发 CFI 校验失败。
- **解决**：进入 Fastboot 刷回原厂 `boot.img`，确认内核小版本与 `targets.json` 一致后，重新刷入本仓库通过 `verify_config.py` 与 `verify_kabi_crc.py`（416/416 `.ko` 0 CRC 冲突）双门禁的构建产物。

### 1.2 Recovery 侧载报 `magiskboot: inaccessible or not found`
- **原因**：上游 `osm0sis/AnyKernel3` 默认打包 32 位 ARM `magiskboot`，无法在 MT6983 Android 15 纯 64 位 Recovery 中执行（此时 `boot` 不会被改动）。
- **解决**：使用本仓库通过 `scripts/package_ak3.sh` 生成的刷机包（基于 `WildKernels/AnyKernel3@gki-2.0` 纯 64 位 `aarch64` 静态二进制）。

### 1.3 屏下光感指纹 (UDFPS) 无法录入或识别失败
- **排查**：先确认内核模块是否正常加载：
  ```bash
  adb shell "su -c lsmod" | grep -iE "uff_fp|fp_|mtk_disp_notify"
  ```
  本仓库内核对 `uff_fp_driver.ko` 保持 0 CRC 冲突且正常挂载。若在第三方 AOSP / LineageOS / RisingOS 上仍无法使用指纹，通常与 ColorOS 底包版本不匹配（需 `PHP110_15.0.0.901`）、`/mnt/vendor/persist` 光学校准数据异常、或设备本身屏幕/传感器硬件状态有关，而非内核引起。

### 1.4 升级至 5.10.226/236 后外放扬声器完全静音
- **诊断**：`dmesg | grep -i tfa98` 出现固件路径包含 `..` 被拒。
- **原因**：`5.10.236` 上游 `name_contains_dotdot()` 拦截了 `snd-soc-tfa98xx.ko` 请求的 `../../odm/firmware/tfa98xx.cnt`。
- **解决**：确保构建 `cos-16-5.10.236` 目标时启用了 `patches/5.10.236-plus/005-mtk-tfa98xx-firmware-dotdot-allowlist.patch`。

---

## 2. 5.10 内核与现代 Linux 发行版 (`systemd 259+`) 冲突

### 2.1 Debian 13 / Arch / Fedora 43+ 容器启动报 `CREDENTIALS: Function not implemented`
- **原因**：systemd 259+ 依赖 Linux 5.2+ 新 Mount API (`fsopen`)；5.10 返回 `ENOSYS` 触发退出。
- **解决**：
  1. 确保 **Droidspaces App 与后端版本 `>= v7.2.0`**（内置 Seccomp 垫片将 `fsopen` 转为 `EPERM` 并注入 `LIBMOUNT_FORCE_MOUNT2=always`）。
  2. 在容器内编辑 `/etc/sudoers`（防止 `sudo` 清除该环境变量导致 `mount` 失败）：
     ```text
     Defaults env_keep += "LIBMOUNT_FORCE_MOUNT2"
     ```

---

## 3. SELinux、审计风暴与 SuSFS 冲突

### 3.1 退出容器终端时整机瞬间卡死，约 20 秒后硬重启（Issue #390）
- **诊断**：`adb shell "su -c 'dmesg -w | grep audit_lost'"` 出现 `audit_backlog_limit=64`。
- **原因**：Permissive 子域在关闭 PTY 时产生大量 AVC 日志击穿默认 64 长度的内核审计队列，进程进入 `TASK_UNINTERRUPTIBLE` 触发看门狗复位。
- **解决**：
  1. 升级包含 PR #391 `dontaudit` 规则的最新 Droidspaces 后端。
  2. 在开机脚本（`service.sh`）中调大队列上限：
     ```bash
     auditctl -b 8192 -e 1 2>/dev/null || echo 8192 > /proc/sys/kernel/audit_backlog_limit
     ```

### 3.2 使用 SuSFS 时容器无法启动 / `mount` 卡死（Issue #386）
- **原因**：`Hide sus mounts for all processes` 隐藏了 `/proc/self/mountinfo` 关键挂载点，破坏 Droidspaces 初始化与 cgroup 探测。
- **解决**：首选本项目**纯净无 SuSFS 的 `ksun` 变体**；若使用第三方 SuSFS 内核，必须在 SuSFS 设置中**关闭 “Hide sus mounts for all processes”** 并重启手机。

### 3.3 容器内报 `libstdc++.so.6` 崩溃或 `OverlayFS: Operation not supported`
- **原因**：使用了目录型容器（Android SELinux 污染容器二进制，且宿主 F2FS 无法作为 5.10 OverlayFS `lowerdir`）。
- **解决**：**强制使用 ext4 稀疏镜像 (`rootfs.img`)**；若遇 `loop: Permission denied`，执行：
  ```bash
  su -c "chcon u:object_r:vold_data_file:s0 /data/local/Droidspaces/Containers/*/rootfs.img"
  ```
- **回收已删除文件的宿主机磁盘空间**：在容器内部执行 `fstrim -av`。

---

## 4. 后台进程被杀（Phantom Process Killer & `lmkd`）

- **诊断**：`adb logcat -d | grep -iE 'PhantomProcess|lmkd'`
- **解决**：
  1. 在宿主执行一次（重启持久生效）：
     ```bash
     adb shell device_config set_sync_disabled_for_tests persistent
     adb shell device_config put activity_manager max_phantom_processes 2147483647
     ```
  2. 确保 Droidspaces 运行在 **Daemon 模式**（自动设 `oom_score_adj = -1000` 免疫 `lmkd`）。

---

## 5. 网络、运营商 DNS、VPN 与 Docker

### 5.1 移动数据下能 `ping` IP 但无法解析域名
- **原因**：国内运营商蜂窝网络拦截公网 UDP 53。
- **解决**：提取当前运营商 DNS 写入容器 `/etc/resolv.conf`（或容器内启用 DoH 代理）：
  ```bash
  dumpsys connectivity | grep -m1 'DnsAddresses' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'
  ```

### 5.2 开启 Clash / Sing-box / WireGuard 后容器断网
- **解决**：
  1. 在代理软件分流/绕过列表中添加 Droidspaces NAT 子网 **`172.28.0.0/16`**。
  2. 若 `ip_forward` 被 Android `netd` 重置，在宿主 Root Shell 补齐转发规则：
     ```bash
     echo 1 > /proc/sys/net/ipv4/ip_forward
     iptables -I FORWARD -s 172.28.0.0/16 -j ACCEPT
     iptables -I FORWARD -d 172.28.0.0/16 -j ACCEPT
     ```

### 5.3 Host 模式导致手机 Wi-Fi 断连
- **解决**：首选 **NAT 模式**；若必须用 `--net=host`，启动前必须在容器内屏蔽网络管理服务：
  ```bash
  systemctl mask systemd-networkd NetworkManager networking
  ```

### 5.4 容器内运行 Docker (`overlay2`)
- 确认容器基于 **ext4 稀疏镜像**（支持完整 POSIX xattr，避免 Issue #316 `xattr_permission EPERM`）。
- 本项目内核已启用 `CONFIG_OVERLAY_FS=y`、`CONFIG_VETH=y`、`CONFIG_BRIDGE=y`、`CONFIG_MACVLAN=y`、`CONFIG_NETFILTER_XT_MATCH_ADDRTYPE=y`、`CONFIG_IP6_NF_NAT=y`；同时为确保 416 个原厂 `.ko` 0 kABI 冲突，刻意关闭了会改动 `net_namespace`/`skbuff` 布局的 `CONFIG_NF_TABLES` 与 `CONFIG_BRIDGE_NETFILTER`。
- 在 **Debian 12+ / Ubuntu 24.04+** 容器中运行 Docker 若报 `nftables` 错误，切换为 `iptables-legacy` 即可开箱正常使用：
  ```bash
  update-alternatives --set iptables /usr/sbin/iptables-legacy
  update-alternatives --set ip6tables /usr/sbin/ip6tables-legacy
  systemctl restart docker
  ```
