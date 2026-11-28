#!/usr/bin/env python3
"""
Binary kABI Symbol CRC Verifier for OnePlus Ace 2V (MT6983) LineageOS.

Compares our freshly compiled kernel's `vmlinux.symvers` (exported symbol CRCs)
directly against the ELF `__versions` section of EVERY prebuilt stock `.ko`
module in `vendor_ramdisk` and `vendor_dlkm` (from `android_device_oneplus_vitamin-kernel`).

Why this exists:
  Passing static Kconfig checks is NOT sufficient proof of kABI compatibility.
  If even ONE symbol CRC imported by a first-stage `vendor_ramdisk` or
  `vendor_dlkm` `.ko` changes, Android early init fails to load storage/display/
  Wi-Fi/touch drivers and black-screens before ADB starts.
  This gate verifies 100.00% binary CRC equality across ALL stock `.ko` modules
  directly inside CI before packaging AnyKernel3.
"""

from __future__ import annotations

import argparse
import struct
import sys
from collections import defaultdict
from pathlib import Path


def parse_symvers(path: Path) -> dict[str, int]:
    """Parse Linux vmlinux.symvers / Module.symvers into {symbol_name: crc32}."""
    syms: dict[str, int] = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = line.strip().split("\t")
        if len(parts) < 2:
            parts = line.strip().split()
        if len(parts) >= 2 and parts[0].startswith("0x"):
            syms[parts[1]] = int(parts[0], 16) & 0xFFFFFFFF
    return syms


def parse_ko_versions_and_exports(ko_path: Path) -> tuple[list[tuple[str, int]], set[str]]:
    """
    Parse an ELF64 little-endian .ko module:
      - returns (imports, exports)
      - imports: list of (symbol_name, crc32) from ELF section `__versions`
      - exports: set of symbol names exported by this module (from `__ksymtab_strings`
                 or `__crc_*` absolute symbols)
    """
    data = ko_path.read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise ValueError(f"Not a 64-bit little-endian ELF: {ko_path}")

    e_shoff = struct.unpack_from("<Q", data, 40)[0]
    e_shentsize, e_shnum, e_shstrndx = struct.unpack_from("<HHH", data, 58)
    shstr_off, shstr_sz = struct.unpack_from(
        "<QQ", data, e_shoff + e_shstrndx * e_shentsize + 24
    )
    shstr = data[shstr_off : shstr_off + shstr_sz]

    imports: list[tuple[str, int]] = []
    exports: set[str] = set()

    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        sh_name, _sh_type, _sh_flags, _sh_addr, s_off, s_size = struct.unpack_from(
            "<IIQQQQ", data, off
        )
        name = shstr[sh_name : shstr.find(b"\x00", sh_name)].decode(errors="replace")
        sec = data[s_off : s_off + s_size]

        if name == "__versions":
            # Each struct modversion_info on 64-bit Linux is 64 bytes:
            #   u64 crc (only lower 32 bits used); char name[56];
            for j in range(0, len(sec) - (len(sec) % 64), 64):
                crc = struct.unpack_from("<Q", sec, j)[0] & 0xFFFFFFFF
                sym = sec[j + 8 : j + 64].split(b"\x00", 1)[0].decode(errors="replace")
                if sym:
                    imports.append((sym, crc))
        elif name == "__ksymtab_strings":
            for raw_sym in sec.split(b"\x00"):
                if raw_sym:
                    exports.add(raw_sym.decode(errors="replace"))

    return imports, exports


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Verify compiled vmlinux.symvers CRCs against stock .ko modules"
    )
    ap.add_argument("--symvers", required=True, type=Path, help="Path to built vmlinux.symvers")
    ap.add_argument(
        "--modules-dir",
        required=True,
        type=Path,
        help="Directory containing stock prebuilt .ko modules",
    )
    ap.add_argument("--report", type=Path, help="Optional path to write detailed text report")
    ap.add_argument(
        "--fail-on-missing",
        action="store_true",
        help="Also fail if a symbol is missing from both vmlinux.symvers and all stock .ko exports",
    )
    args = ap.parse_args()

    if not args.symvers.is_file():
        print(f"ERROR: vmlinux.symvers not found: {args.symvers}", file=sys.stderr)
        return 2
    if not args.modules_dir.is_dir():
        print(f"ERROR: stock modules dir not found: {args.modules_dir}", file=sys.stderr)
        return 2

    vmlinux_syms = parse_symvers(args.symvers)
    if not vmlinux_syms:
        print(f"ERROR: Parsed 0 symbols from {args.symvers}", file=sys.stderr)
        return 2

    ko_files = sorted(args.modules_dir.rglob("*.ko"))
    if not ko_files:
        print(f"ERROR: No .ko files found under {args.modules_dir}", file=sys.stderr)
        return 2

    all_ko_imports: dict[str, list[tuple[str, int]]] = {}
    all_ko_exports: set[str] = set()
    for ko in ko_files:
        imps, exps = parse_ko_versions_and_exports(ko)
        all_ko_imports[ko.name] = imps
        all_ko_exports.update(exps)

    mismatches_by_sym: dict[str, tuple[int, int, list[str]]] = {}
    missing_by_sym: dict[str, list[str]] = defaultdict(list)
    mismatched_modules: set[str] = set()
    checked_vmlinux_refs = 0
    inter_module_refs = 0

    for mod_name, imps in all_ko_imports.items():
        for sym, expected_crc in imps:
            if sym in vmlinux_syms:
                checked_vmlinux_refs += 1
                actual_crc = vmlinux_syms[sym]
                if actual_crc != expected_crc:
                    mismatched_modules.add(mod_name)
                    if sym not in mismatches_by_sym:
                        mismatches_by_sym[sym] = (expected_crc, actual_crc, [])
                    mismatches_by_sym[sym][2].append(mod_name)
            elif sym in all_ko_exports:
                inter_module_refs += 1
            else:
                missing_by_sym[sym].append(mod_name)

    lines: list[str] = [
        "=================================================================",
        " MT6983 Binary kABI Symbol CRC Verification Report",
        "=================================================================",
        f"vmlinux.symvers symbols : {len(vmlinux_syms)}",
        f"Stock .ko modules tested: {len(ko_files)}",
        f"vmlinux CRC refs checked: {checked_vmlinux_refs}",
        f"Inter-module refs       : {inter_module_refs}",
        f"CRC mismatched symbols  : {len(mismatches_by_sym)}",
        f"CRC mismatched modules  : {len(mismatched_modules)}",
        f"Unresolved symbols      : {len(missing_by_sym)}",
        "=================================================================",
    ]

    if mismatches_by_sym:
        lines.append("\n[CRC MISMATCHES — BREAKS MODULE LOADING!]")
        for sym, (exp_crc, act_crc, mods) in sorted(
            mismatches_by_sym.items(), key=lambda kv: (-len(kv[1][2]), kv[0])
        ):
            sample = ", ".join(mods[:5])
            extra = f" (+{len(mods)-5} more)" if len(mods) > 5 else ""
            lines.append(
                f"  MISMATCH {sym:42s} stock=0x{exp_crc:08x} built=0x{act_crc:08x} "
                f"({len(mods)} mods: {sample}{extra})"
            )

    if missing_by_sym:
        lines.append("\n[MISSING SYMBOLS — NOT IN vmlinux.symvers OR STOCK .ko EXPORTS]")
        for sym, mods in sorted(missing_by_sym.items()):
            sample = ", ".join(mods[:5])
            extra = f" (+{len(mods)-5} more)" if len(mods) > 5 else ""
            lines.append(f"  MISSING  {sym:42s} ({len(mods)} mods: {sample}{extra})")

    report_text = "\n".join(lines) + "\n"
    print(report_text)
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(report_text, encoding="utf-8")

    if mismatches_by_sym:
        print(
            f"FAIL: {len(mismatches_by_sym)} symbol CRC mismatch(es) affecting "
            f"{len(mismatched_modules)}/{len(ko_files)} stock modules!",
            file=sys.stderr,
        )
        return 1

    if args.fail_on_missing and missing_by_sym:
        print(
            f"FAIL: {len(missing_by_sym)} missing symbol(s) not exported by vmlinux or stock .ko!",
            file=sys.stderr,
        )
        return 1

    print(
        f"PASS: 0 CRC mismatches across ALL {len(ko_files)} stock .ko modules "
        f"({checked_vmlinux_refs} vmlinux symbol checks 100% matched)!"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
