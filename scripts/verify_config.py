#!/usr/bin/env python3
"""
Pre-build Kconfig safety & kABI verification gate for OnePlus Ace 2V (MT6983).

Validates a merged kernel .config BEFORE compiling:
  1. Ensures all Droidspaces GKI 5.10 ABI-safe required & recommended flags are =y.
  2. Explicitly FORBIDS GKI 5.10 kABI/boot-breaking options:
     - CONFIG_BRIDGE_NETFILTER (shifts enum skb_ext_id in skbuff.h)
     - CONFIG_NF_TABLES        (inserts netns_nftables in struct net)
     - CONFIG_VLAN_8021Q       (inserts vlan_info in struct net_device)
     - CONFIG_DEVTMPFS_MOUNT   (mounts /dev before Android first_stage_init)
     - CONFIG_CFS_BANDWIDTH / CONFIG_CGROUP_PIDS (without Phase 3 MAIN/EXT flag)
  3. Ensures MT6983 CFI / ThinLTO / MODVERSIONS / symbol-retention invariants hold.
  4. Validates LOCALVERSION matches targets.json and variant Root constraints hold.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

MUST_BE_Y = [
    # ABI / toolchain alignment with LineageOS vitamin prebuilt .ko
    "CONFIG_LTO_CLANG_THIN",
    "CONFIG_CFI_CLANG",
    "CONFIG_MODVERSIONS",
    # Must-have IPC & Namespaces
    "CONFIG_SYSCTL",
    "CONFIG_SYSVIPC",
    "CONFIG_POSIX_MQUEUE",
    "CONFIG_NAMESPACES",
    "CONFIG_UTS_NS",
    "CONFIG_IPC_NS",
    "CONFIG_PID_NS",
    "CONFIG_NET_NS",
    # Must-have FS & Dev nodes (GKI-safe: DEVTMPFS=y ONLY, never DEVTMPFS_MOUNT)
    "CONFIG_DEVTMPFS",
    "CONFIG_OVERLAY_FS",
    "CONFIG_TMPFS",
    "CONFIG_TMPFS_POSIX_ACL",
    "CONFIG_TMPFS_XATTR",
    "CONFIG_EXT4_FS",
    "CONFIG_BLK_DEV_LOOP",
    "CONFIG_FUSE_FS",
    # Must-have Seccomp & Cgroups
    "CONFIG_SECCOMP",
    "CONFIG_SECCOMP_FILTER",
    "CONFIG_CGROUPS",
    "CONFIG_CGROUP_SCHED",
    "CONFIG_FAIR_GROUP_SCHED",
    "CONFIG_CGROUP_FREEZER",
    "CONFIG_CGROUP_CPUACCT",
    "CONFIG_MEMCG",
    "CONFIG_MEMCG_SWAP",
    # Networking, NAT66, Macvlan, UFW & Fail2ban (GKI ABI-safe set)
    "CONFIG_VETH",
    "CONFIG_BRIDGE",
    "CONFIG_MACVLAN",
    "CONFIG_TUN",
    "CONFIG_IP_NF_IPTABLES",
    "CONFIG_IP_NF_NAT",
    "CONFIG_IP_NF_TARGET_MASQUERADE",
    "CONFIG_IP_NF_TARGET_REJECT",
    "CONFIG_IP6_NF_IPTABLES",
    "CONFIG_IP6_NF_NAT",
    "CONFIG_IP6_NF_TARGET_MASQUERADE",
    "CONFIG_IP6_NF_TARGET_REJECT",
    "CONFIG_NETFILTER_XT_MATCH_ADDRTYPE",
    "CONFIG_NETFILTER_XT_MATCH_CONNTRACK",
    "CONFIG_NETFILTER_XT_MATCH_RECENT",
    "CONFIG_NETFILTER_XT_TARGET_LOG",
    "CONFIG_IP_SET",
    # Sandboxing & Diagnostics
    "CONFIG_USER_NS",
    "CONFIG_BINFMT_MISC",
    "CONFIG_IKCONFIG",
    "CONFIG_IKCONFIG_PROC",
]

MUST_NOT_BE_Y_ALWAYS = [
    "CONFIG_LTO_CLANG_FULL",       # Breaks ThinLTO alignment & OOMs 16GB CI runners
    "CONFIG_TRIM_UNUSED_KSYMS",    # Trims MTK/OPlus vendor_dlkm exported symbols
    "CONFIG_LOCALVERSION_AUTO",    # Appends unpredictable git SHA suffix
    "CONFIG_KSU_SUSFS",            # Explicitly unsupported by Droidspaces
    # Proven GKI 5.10 kABI / early-boot breakers on MT6983:
    "CONFIG_BRIDGE_NETFILTER",     # Shifts enum skb_ext_id in include/linux/skbuff.h
    "CONFIG_NF_TABLES",            # Inserts struct netns_nftables in include/net/net_namespace.h
    "CONFIG_VLAN_8021Q",           # Inserts vlan_info in include/linux/netdevice.h
    "CONFIG_DEVTMPFS_MOUNT",       # Mounts devtmpfs over /dev before Android first_stage_init
]

KABI_SENSITIVE_PHASE1 = [
    "CONFIG_CFS_BANDWIDTH",        # Breaks struct cfs_rq kABI without MAIN/EXT patch
    "CONFIG_CGROUP_PIDS",          # Breaks cgroup subsys enum kABI without MAIN/EXT patch
]

KSUN_MUST_BE_Y = [
    "CONFIG_KSU",
    "CONFIG_KPROBES",
]


def parse_kconfig(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    set_re = re.compile(r"^(CONFIG_[A-Z0-9_]+)=(.*)$")
    unset_re = re.compile(r"^# (CONFIG_[A-Z0-9_]+) is not set$")
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        m = set_re.match(line)
        if m:
            values[m.group(1)] = m.group(2)
            continue
        m = unset_re.match(line)
        if m:
            values[m.group(1)] = "n"
    return values


def main() -> int:
    ap = argparse.ArgumentParser(description="Verify Ace 2V LineageOS Droidspaces kernel .config")
    ap.add_argument("--config", required=True, type=Path, help="Path to kernel .config")
    ap.add_argument("--targets-json", type=Path, help="Path to configs/targets.json")
    ap.add_argument("--target", default="los-22.2", help="Target key in targets.json")
    ap.add_argument("--variant", choices=["clean", "ksun"], default="clean")
    ap.add_argument(
        "--allow-experimental-cgroup-limits",
        action="store_true",
        help="Allow CONFIG_CFS_BANDWIDTH / CONFIG_CGROUP_PIDS (Phase 3 MAIN/EXT branch only)",
    )
    args = ap.parse_args()

    if not args.config.is_file():
        print(f"ERROR: Config file not found: {args.config}", file=sys.stderr)
        return 2

    cfg = parse_kconfig(args.config)
    errors: list[str] = []

    for sym in MUST_BE_Y:
        if cfg.get(sym) != "y":
            errors.append(f"REQUIRED {sym}=y, got {cfg.get(sym, '<missing>')!r}")

    for sym in MUST_NOT_BE_Y_ALWAYS:
        if cfg.get(sym) == "y":
            errors.append(f"FORBIDDEN {sym}=y (violates GKI 5.10 kABI / Android init / CI policy)")

    if not args.allow_experimental_cgroup_limits:
        for sym in KABI_SENSITIVE_PHASE1:
            if cfg.get(sym) == "y":
                errors.append(
                    f"kABI DANGER: {sym}=y without --allow-experimental-cgroup-limits "
                    "(breaks ~4000 GKI 5.10 vendor_dlkm symbol CRCs!)"
                )

    if args.variant == "ksun":
        for sym in KSUN_MUST_BE_Y:
            if cfg.get(sym) != "y":
                errors.append(f"KSUN VARIANT requires {sym}=y, got {cfg.get(sym, '<missing>')!r}")
    else:
        if cfg.get("CONFIG_KSU") == "y":
            errors.append("CLEAN VARIANT must NOT enable CONFIG_KSU=y")

    if args.targets_json and args.targets_json.is_file():
        tdata = json.loads(args.targets_json.read_text(encoding="utf-8"))
        if args.target in tdata.get("targets", {}):
            expected_lv = tdata["targets"][args.target]["localversion"]
            actual_lv = cfg.get("CONFIG_LOCALVERSION", "").strip('"')
            if actual_lv != expected_lv:
                errors.append(
                    f"LOCALVERSION mismatch: expected {expected_lv!r}, got {actual_lv!r}"
                )

    if errors:
        print(f"FAIL: {len(errors)} Kconfig verification error(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"PASS: {args.config} verified ({len(MUST_BE_Y)} required flags =y, "
        f"variant={args.variant}, GKI 5.10 kABI policy clean)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
