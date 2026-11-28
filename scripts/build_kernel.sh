#!/usr/bin/env bash
# =============================================================================
# Unified Kernel Builder for OnePlus Ace 2V (PHP110 / MT6983) LineageOS
# Supports Dual Variants:
#   - clean : Pure Droidspaces-enabled 5.10 GKI kernel (no baked-in Root)
#   - ksun  : Droidspaces + clean KernelSU-Next (NO SuSFS by default)
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET="los-22.2"
VARIANT="clean"
WORK_DIR="${REPO_ROOT}/work"
OUT_DIR=""
TOOLCHAIN_DIR=""
KERNEL_DIR=""
MODULES_DIR=""
STOCK_PREBUILT_DIR=""
ENABLE_USERNS_GUARD=0
DRY_RUN_PATCHES=0
SKIP_BUILD=0
SKIP_KABI_CRC=0
JOBS="$(nproc 2>/dev/null || echo 4)"

usage() {
  cat << 'EOF'
Usage: scripts/build_kernel.sh [options]

Options:
  --target <name>          Target key in configs/targets.json (default: los-22.2)
  --variant <clean|ksun>   Build variant (default: clean)
  --work-dir <path>        Working directory for clones/toolchain (default: ./work)
  --kernel-dir <path>      Use existing kernel source directory (skip git clone)
  --modules-dir <path>     Use existing companion modules repo (provides ../vendor/)
  --stock-prebuilt-dir <p> Use existing stock prebuilt repo (provides modules/*.ko for CRC gate)
  --toolchain-dir <path>   Use existing clang-r416183b directory (skip download)
  --out-dir <path>         Output directory for Image.gz & artifacts
  --enable-userns-guard    Apply optional patches/optional/001-guard-user-ns-for-non-root.patch
  --dry-run-patches        Only apply/verify patches and exit
  --skip-build             Configure & verify .config only, skip compilation
  --skip-kabi-crc          Skip post-build binary CRC check against stock .ko modules
  -j, --jobs <N>           Parallel compile jobs (default: nproc)
  -h, --help               Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --variant) VARIANT="$2"; shift 2 ;;
    --work-dir) WORK_DIR="$2"; shift 2 ;;
    --kernel-dir) KERNEL_DIR="$2"; shift 2 ;;
    --modules-dir) MODULES_DIR="$2"; shift 2 ;;
    --stock-prebuilt-dir) STOCK_PREBUILT_DIR="$2"; shift 2 ;;
    --toolchain-dir) TOOLCHAIN_DIR="$2"; shift 2 ;;
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --enable-userns-guard) ENABLE_USERNS_GUARD=1; shift ;;
    --dry-run-patches) DRY_RUN_PATCHES=1; shift ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --skip-kabi-crc) SKIP_KABI_CRC=1; shift ;;
    -j|--jobs) JOBS="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ "${VARIANT}" != "clean" && "${VARIANT}" != "ksun" ]]; then
  echo "ERROR: --variant must be 'clean' or 'ksun' (got: '${VARIANT}')" >&2
  exit 1
fi

# Read target metadata from configs/targets.json
eval "$(python3 - "${REPO_ROOT}/configs/targets.json" "${TARGET}" << 'PYEOF'
import json, shlex, sys

cfg = json.load(open(sys.argv[1], encoding="utf-8"))
target_name = sys.argv[2]
if target_name not in cfg["targets"]:
    sys.stderr.write(f"ERROR: Target '{target_name}' not found in targets.json\n")
    sys.exit(1)

t = cfg["targets"][target_name]
tc = cfg["toolchain"]

print(f"KERNEL_REPO={shlex.quote(t['kernel_repo'])}")
print(f"KERNEL_BRANCH={shlex.quote(t['kernel_branch'])}")
print(f"MODULES_REPO={shlex.quote(t.get('modules_repo', ''))}")
print(f"MODULES_BRANCH={shlex.quote(t.get('modules_branch', ''))}")
print(f"STOCK_PREBUILT_REPO={shlex.quote(t.get('stock_prebuilt_repo', ''))}")
print(f"STOCK_PREBUILT_BRANCH={shlex.quote(t.get('stock_prebuilt_branch', ''))}")
print(f"LOCALVERSION_STR={shlex.quote(t['localversion'])}")
print(f"KCFLAGS_EXTRA={shlex.quote(t.get('kcflags', ''))}")
print(f"DEFCONFIG_CHAIN=({' '.join(shlex.quote(x) for x in t['defconfig_chain'])})")
print(f"PATCH_DIRS=({' '.join(shlex.quote(x) for x in t['patch_dirs'])})")
print(f"CLANG_VERSION={shlex.quote(tc['clang_version'])}")
print(f"CLANG_URL={shlex.quote(tc['clang_archive_url'])}")
print(f"CROSS_COMPILE_64={shlex.quote(tc['cross_compile'])}")
print(f"CROSS_COMPILE_32={shlex.quote(tc['cross_compile_compat'])}")
PYEOF
)"

mkdir -p "${WORK_DIR}"
WORK_DIR="$(cd "${WORK_DIR}" && pwd)"
KERNEL_DIR="${KERNEL_DIR:-${WORK_DIR}/kernel-${TARGET}-${VARIANT}}"
MODULES_DIR="${MODULES_DIR:-${WORK_DIR}/modules-${TARGET}}"
STOCK_PREBUILT_DIR="${STOCK_PREBUILT_DIR:-${WORK_DIR}/stock-prebuilt-${TARGET}}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-${WORK_DIR}/${CLANG_VERSION}}"
OUT_DIR="${OUT_DIR:-${REPO_ROOT}/out/${TARGET}-${VARIANT}}"
KBUILD_OUT="${KERNEL_DIR}/out"

echo "================================================================="
echo " Ace 2V (PHP110 / MT6983) LineageOS Droidspaces Kernel Builder"
echo "  Target   : ${TARGET} (${KERNEL_BRANCH})"
echo "  Variant  : ${VARIANT}"
echo "  Toolchain: ${CLANG_VERSION}"
echo "  LocalVer : ${LOCALVERSION_STR}"
echo "  Out Dir  : ${OUT_DIR}"
echo "================================================================="

# 1. Fetch kernel source & companion modules repo (required for ../vendor/ symlinks)
if [[ ! -d "${KERNEL_DIR}/.git" && ! -f "${KERNEL_DIR}/Makefile" ]]; then
  echo "[1/7] Cloning kernel source (${KERNEL_REPO} @ ${KERNEL_BRANCH})..."
  git clone --depth=1 --branch "${KERNEL_BRANCH}" "${KERNEL_REPO}" "${KERNEL_DIR}"
else
  echo "[1/7] Using existing kernel source at ${KERNEL_DIR}"
fi

if [[ "${DRY_RUN_PATCHES}" -eq 0 && -n "${MODULES_REPO}" ]]; then
  if [[ ! -d "${MODULES_DIR}/vendor" ]]; then
    echo "[1b/7] Cloning companion modules repo (${MODULES_REPO} @ ${MODULES_BRANCH}) for ../vendor/ OPlus Kconfig/headers..."
    git clone --depth=1 --branch "${MODULES_BRANCH}" "${MODULES_REPO}" "${MODULES_DIR}"
  else
    echo "[1b/7] Using existing companion modules repo at ${MODULES_DIR}"
  fi
  KERNEL_PARENT="$(cd "$(dirname "${KERNEL_DIR}")" && pwd)"
  ln -sfn "${MODULES_DIR}/vendor" "${KERNEL_PARENT}/vendor"
  echo "  -> Linked ${KERNEL_PARENT}/vendor -> ${MODULES_DIR}/vendor"
fi

# 2. Apply pinned patches
echo "[2/7] Applying patches..."
apply_patch_file() {
  local pfile="$1"
  echo "  -> Checking/applying $(basename "${pfile}")"
  if (cd "${KERNEL_DIR}" && patch --dry-run -p1 -N --silent < "${pfile}" >/dev/null 2>&1); then
    if [[ "${DRY_RUN_PATCHES}" -eq 0 ]]; then
      (cd "${KERNEL_DIR}" && patch -p1 -N < "${pfile}")
    else
      echo "     [dry-run] OK"
    fi
  elif (cd "${KERNEL_DIR}" && patch --dry-run -p1 -R --silent < "${pfile}" >/dev/null 2>&1); then
    echo "     [skip] Already applied"
  else
    echo "ERROR: Patch failed to apply cleanly: ${pfile}" >&2
    (cd "${KERNEL_DIR}" && patch --dry-run -p1 -N < "${pfile}") || true
    exit 1
  fi
}

for pdir in "${PATCH_DIRS[@]}"; do
  full_pdir="${REPO_ROOT}/${pdir}"
  if [[ -d "${full_pdir}" ]]; then
    shopt -s nullglob
    for pfile in "${full_pdir}"/*.patch; do
      apply_patch_file "${pfile}"
    done
    shopt -u nullglob
  fi
done

if [[ "${ENABLE_USERNS_GUARD}" -eq 1 ]]; then
  apply_patch_file "${REPO_ROOT}/patches/optional/001-guard-user-ns-for-non-root.patch"
fi

if [[ "${DRY_RUN_PATCHES}" -eq 1 ]]; then
  echo "[done] Patch dry-run verification succeeded."
  exit 0
fi

# 3. Optional KernelSU-Next integration (clean, NO SuSFS)
if [[ "${VARIANT}" == "ksun" ]]; then
  echo "[3/7] Integrating clean KernelSU-Next (NO SuSFS)..."
  if [[ ! -d "${KERNEL_DIR}/KernelSU-Next" && ! -L "${KERNEL_DIR}/drivers/kernelsu" ]]; then
    (cd "${KERNEL_DIR}" && curl -LSs "https://raw.githubusercontent.com/KernelSU-Next/KernelSU-Next/next/kernel/setup.sh" | bash -s next)
  else
    echo "  -> KernelSU-Next already present in kernel tree"
  fi
else
  echo "[3/7] Clean variant selected — skipping KernelSU-Next."
fi

# 4. Prepare Android Clang r416183b toolchain (required for CFI compatibility)
if [[ ! -x "${TOOLCHAIN_DIR}/bin/clang" ]]; then
  echo "[4/7] Downloading ${CLANG_VERSION} from Android GoogleSource..."
  mkdir -p "${TOOLCHAIN_DIR}"
  curl -fLSs "${CLANG_URL}" | tar -xz -C "${TOOLCHAIN_DIR}"
else
  echo "[4/7] Using cached toolchain at ${TOOLCHAIN_DIR}"
fi

export PATH="${TOOLCHAIN_DIR}/bin:${PATH}"
export ARCH=arm64
export SUBARCH=arm64
export LLVM=1
export LLVM_IAS=1

CC_CMD="clang"
if command -v ccache >/dev/null 2>&1; then
  CC_CMD="ccache clang"
fi

MAKE_COMMON_ARGS=(
  "O=${KBUILD_OUT}"
  "ARCH=arm64"
  "CC=${CC_CMD}"
  "LD=ld.lld"
  "AR=llvm-ar"
  "NM=llvm-nm"
  "OBJCOPY=llvm-objcopy"
  "OBJDUMP=llvm-objdump"
  "STRIP=llvm-strip"
  "LLVM=1"
  "LLVM_IAS=1"
  "CROSS_COMPILE=${CROSS_COMPILE_64}"
  "CROSS_COMPILE_COMPAT=${CROSS_COMPILE_32}"
)

# 5. Merge defconfig chain + Droidspaces fragment (+ ksun fragment)
echo "[5/7] Merging Kconfig fragments and enforcing ThinLTO + deterministic LOCALVERSION..."
mkdir -p "${KBUILD_OUT}"

# Neutralize .scmversion so git dirty suffix does not alter LOCALVERSION
: > "${KERNEL_DIR}/.scmversion"

# Capture baseline stock merged config for config_diff.txt
STOCK_CFG="${KBUILD_OUT}/.config.stock"
(
  cd "${KERNEL_DIR}"
  KCONFIG_CONFIG="${STOCK_CFG}" ./scripts/kconfig/merge_config.sh -m -r "${DEFCONFIG_CHAIN[@]}" >/dev/null
)

FRAGMENTS=("${REPO_ROOT}/configs/droidspaces.fragment")
if [[ "${VARIANT}" == "ksun" ]]; then
  FRAGMENTS+=("${REPO_ROOT}/configs/ksun.fragment")
fi

(
  cd "${KERNEL_DIR}"
  KCONFIG_CONFIG="${KBUILD_OUT}/.config" ./scripts/kconfig/merge_config.sh -m -r \
    "${DEFCONFIG_CHAIN[@]}" \
    "${FRAGMENTS[@]}"

  # Explicitly pin LOCALVERSION & ThinLTO (matches LineageOS build.config.lto_thin)
  ./scripts/config --file "${KBUILD_OUT}/.config" \
    --set-str LOCALVERSION "${LOCALVERSION_STR}" \
    -d LOCALVERSION_AUTO \
    -d LTO_CLANG_FULL \
    -e LTO_CLANG_THIN

  make "${MAKE_COMMON_ARGS[@]}" olddefconfig
)

# 6. Pre-build Kconfig safety gate
echo "[6/7] Running Kconfig safety & kABI gate (scripts/verify_config.py)..."
python3 "${REPO_ROOT}/scripts/verify_config.py" \
  --config "${KBUILD_OUT}/.config" \
  --targets-json "${REPO_ROOT}/configs/targets.json" \
  --target "${TARGET}" \
  --variant "${VARIANT}"

if [[ "${SKIP_BUILD}" -eq 1 ]]; then
  echo "[done] --skip-build set; configuration verified successfully."
  exit 0
fi

# 7. Compile Image.gz
echo "[7/7] Compiling Image.gz with ${JOBS} jobs..."
(
  cd "${KERNEL_DIR}"
  make -j"${JOBS}" "${MAKE_COMMON_ARGS[@]}" \
    KCFLAGS="${KCFLAGS_EXTRA}" \
    Image.gz
)

# Collect outputs
mkdir -p "${OUT_DIR}"
cp "${KBUILD_OUT}/arch/arm64/boot/Image.gz" "${OUT_DIR}/Image.gz"
cp "${KBUILD_OUT}/.config" "${OUT_DIR}/kernel.config"
diff -u "${STOCK_CFG}" "${KBUILD_OUT}/.config" > "${OUT_DIR}/config_diff.txt" || true

if [[ -f "${KBUILD_OUT}/vmlinux.symvers" ]]; then
  cp "${KBUILD_OUT}/vmlinux.symvers" "${OUT_DIR}/vmlinux.symvers"
fi

# 8. Post-build binary kABI CRC gate against ALL stock vendor_ramdisk/vendor_dlkm .ko modules
if [[ "${SKIP_KABI_CRC}" -eq 0 && -n "${STOCK_PREBUILT_REPO}" ]]; then
  echo "[8/8] Running binary kABI CRC verification against stock .ko modules..."
  if [[ ! -f "${KBUILD_OUT}/vmlinux.symvers" ]]; then
    echo "ERROR: ${KBUILD_OUT}/vmlinux.symvers missing; cannot verify kABI CRCs!" >&2
    exit 1
  fi
  if [[ ! -d "${STOCK_PREBUILT_DIR}/modules" ]]; then
    echo "  -> Cloning stock prebuilt modules (${STOCK_PREBUILT_REPO} @ ${STOCK_PREBUILT_BRANCH})..."
    git clone --depth=1 --branch "${STOCK_PREBUILT_BRANCH}" "${STOCK_PREBUILT_REPO}" "${STOCK_PREBUILT_DIR}"
  fi
  python3 "${REPO_ROOT}/scripts/verify_kabi_crc.py" \
    --symvers "${KBUILD_OUT}/vmlinux.symvers" \
    --modules-dir "${STOCK_PREBUILT_DIR}/modules" \
    --report "${OUT_DIR}/kabi_crc_report.txt"
fi

echo "================================================================="
echo " Build SUCCESS!"
echo "  Image.gz       : ${OUT_DIR}/Image.gz ($(du -h "${OUT_DIR}/Image.gz" | awk '{print $1}'))"
echo "  Final .config  : ${OUT_DIR}/kernel.config"
echo "  Config Diff    : ${OUT_DIR}/config_diff.txt"
if [[ -f "${OUT_DIR}/kabi_crc_report.txt" ]]; then
  echo "  kABI CRC Report: ${OUT_DIR}/kabi_crc_report.txt"
fi
echo "================================================================="
