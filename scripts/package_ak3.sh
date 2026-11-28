#!/usr/bin/env bash
# =============================================================================
# Package ARM64-only AnyKernel3 Flashable ZIP (and optional repacked boot.img)
#
# Critical MT6983 LineageOS Recovery fixes:
# - Uses WildKernels/AnyKernel3 (gki-2.0 branch) whose tools/magiskboot and
#   tools/busybox are 64-bit ARM64 (aarch64) static ELFs! Standard osm0sis
#   AnyKernel3 ships 32-bit ARM binaries which fail with "inaccessible or not
#   found" on 64-bit-only Android 15/16 MT6983 Recoveries.
# - Strictly verifies 64-bit aarch64 ELF architecture before packaging.
# - Only bundles Image.gz; strictly forbids dtbo / dtb / vendor_boot inclusion.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

IMAGE_GZ=""
TARGET="los-22.2"
VARIANT="clean"
DIST_DIR="${REPO_ROOT}/dist"
STOCK_BOOT=""
AK3_REPO="https://github.com/WildKernels/AnyKernel3.git"
AK3_BRANCH="gki-2.0"
BUILD_DATE="$(date -u +%Y%m%d)"

usage() {
  cat << 'EOF'
Usage: scripts/package_ak3.sh --image <path/to/Image.gz> [options]

Options:
  --image <path>         Path to compiled Image.gz (required)
  --target <name>        Target name (default: los-22.2)
  --variant <clean|ksun> Variant name (default: clean)
  --dist-dir <path>      Output directory (default: ./dist)
  --stock-boot <path>    Optional: repack LineageOS stock boot.img via magiskboot
  --date <YYYYMMDD>      Override date stamp (default: UTC today)
  -h, --help             Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) IMAGE_GZ="$2"; shift 2 ;;
    --target) TARGET="$2"; shift 2 ;;
    --variant) VARIANT="$2"; shift 2 ;;
    --dist-dir) DIST_DIR="$2"; shift 2 ;;
    --stock-boot) STOCK_BOOT="$2"; shift 2 ;;
    --date) BUILD_DATE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "ERROR: Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "${IMAGE_GZ}" || ! -f "${IMAGE_GZ}" ]]; then
  echo "ERROR: --image <Image.gz> is required and must exist." >&2
  exit 1
fi

mkdir -p "${DIST_DIR}"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

echo "[1/4] Preparing 64-bit ARM64 AnyKernel3 staging tree (${AK3_REPO} @ ${AK3_BRANCH})..."
git clone --depth=1 --branch "${AK3_BRANCH}" "${AK3_REPO}" "${STAGE_DIR}/ak3"
rm -rf "${STAGE_DIR}/ak3/.git" "${STAGE_DIR}/ak3/.github" "${STAGE_DIR}/ak3/README.md" \
       "${STAGE_DIR}/ak3/modules" "${STAGE_DIR}/ak3/patch" "${STAGE_DIR}/ak3/ramdisk" \
       "${STAGE_DIR}/ak3/Image"* "${STAGE_DIR}/ak3/dtb"* "${STAGE_DIR}/ak3/dtbo"*

echo "[2/4] Verifying tools/magiskboot & tools/busybox are 64-bit ARM64 ELFs..."
for bin in magiskboot busybox; do
  bpath="${STAGE_DIR}/ak3/tools/${bin}"
  if [[ ! -f "${bpath}" ]]; then
    echo "FATAL: Missing tools/${bin} in AnyKernel3!" >&2
    exit 1
  fi
  if command -v file >/dev/null 2>&1; then
    info="$(file -b "${bpath}")"
    echo "  -> tools/${bin}: ${info}"
    if [[ "${info}" != *"64-bit"* || "${info}" != *"aarch64"* ]]; then
      echo "FATAL: tools/${bin} is NOT 64-bit ARM64! Will fail on MT6983 64-bit-only Recovery." >&2
      exit 1
    fi
  fi
done

cp "${REPO_ROOT}/anykernel3/anykernel.sh" "${STAGE_DIR}/ak3/anykernel.sh"
cp "${IMAGE_GZ}" "${STAGE_DIR}/ak3/Image.gz"
sed -i "s/^kernel\.string=.*/kernel.string=Ace2V-${TARGET}-Droidspaces-${VARIANT}-${BUILD_DATE}/" "${STAGE_DIR}/ak3/anykernel.sh"

# Hard safety check: refuse to pack any dtbo or raw dtb
if [[ -e "${STAGE_DIR}/ak3/dtbo" || -e "${STAGE_DIR}/ak3/dtbo.img" || -e "${STAGE_DIR}/ak3/dtb" ]]; then
  echo "FATAL: Refusing to package dtbo/dtb into MT6983 AnyKernel3 archive!" >&2
  exit 1
fi

ZIP_NAME="AK3_OnePlus_Ace2V_${TARGET}_Droidspaces_${VARIANT}_${BUILD_DATE}.zip"
ZIP_PATH="${DIST_DIR}/${ZIP_NAME}"

echo "[3/4] Creating ${ZIP_NAME}..."
(cd "${STAGE_DIR}/ak3" && zip -r9 "${ZIP_PATH}" .)

# Optional boot.img repack if user provided stock boot.img and magiskboot is available
if [[ -n "${STOCK_BOOT}" ]]; then
  if [[ ! -f "${STOCK_BOOT}" ]]; then
    echo "ERROR: --stock-boot file not found: ${STOCK_BOOT}" >&2
    exit 1
  fi
  if ! command -v magiskboot >/dev/null 2>&1; then
    echo "ERROR: magiskboot not found on PATH; cannot repack boot.img" >&2
    exit 1
  fi
  echo "[3b/4] Repacking boot.img using magiskboot (preserving LineageOS ramdisk & dtb)..."
  mkdir -p "${STAGE_DIR}/boot"
  cp "${STOCK_BOOT}" "${STAGE_DIR}/boot/stock_boot.img"
  (
    cd "${STAGE_DIR}/boot"
    magiskboot unpack -h stock_boot.img
    cp "${IMAGE_GZ}" kernel
    magiskboot repack stock_boot.img new-boot.img
  )
  BOOT_NAME="boot_OnePlus_Ace2V_${TARGET}_Droidspaces_${VARIANT}_${BUILD_DATE}.img"
  cp "${STAGE_DIR}/boot/new-boot.img" "${DIST_DIR}/${BOOT_NAME}"
fi

echo "[4/4] Generating SHA256SUMS.txt..."
(
  cd "${DIST_DIR}"
  sha256sum *.zip *.img 2>/dev/null > SHA256SUMS.txt || sha256sum "${ZIP_NAME}" > SHA256SUMS.txt
)

echo "================================================================="
echo " Packaging complete (ARM64-verified):"
ls -lh "${DIST_DIR}"
echo "================================================================="
