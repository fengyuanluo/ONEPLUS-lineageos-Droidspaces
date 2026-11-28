#!/usr/bin/env bash
# =============================================================================
# OnePlus Ace 2V (PHP110 / MT6983) Real-Device Acceptance Verification Script
# Collects objective evidence for Phase 2 DoD & Droidspaces official PR review.
# Run from a Linux/macOS host connected to the phone via USB ADB.
# =============================================================================
set -euo pipefail

OUT_FILE="${1:-device_validation_report.md}"

if ! command -v adb >/dev/null 2>&1; then
  echo "ERROR: adb not found on PATH." >&2
  exit 1
fi

adb get-state >/dev/null 2>&1 || { echo "ERROR: No ADB device connected." >&2; exit 1; }

run_su() {
  local escaped="${1//\'/\'\\\'\'}"
  adb shell "su -c '${escaped}'" 2>&1 || true
}

echo "Collecting OnePlus Ace 2V LineageOS + Droidspaces validation telemetry..."

UNAME_R="$(adb shell uname -r | tr -d '\r')"
MODEL="$(adb shell getprop ro.product.model | tr -d '\r')"
DEVICE="$(adb shell getprop ro.product.device | tr -d '\r')"
PRJNAME="$(adb shell getprop ro.boot.prjname | tr -d '\r')"
LINEAGE_VER="$(adb shell getprop ro.lineage.version | tr -d '\r')"
BUILD_ID="$(adb shell getprop ro.build.display.id | tr -d '\r')"
SELINUX="$(adb shell getenforce | tr -d '\r')"
SLOT="$(adb shell getprop ro.boot.slot_suffix | tr -d '\r')"
PHANTOM="$(adb shell device_config get activity_manager max_phantom_processes | tr -d '\r')"

LSMOD_OUT="$(run_su "lsmod" | tr -d '\r')"
MOD_COUNT="$(printf '%s\n' "${LSMOD_OUT}" | tail -n +2 | grep -c . || true)"
KEY_MODS="$(printf '%s\n' "${LSMOD_OUT}" | grep -E 'mali_kbase|wlan_drv_gen4m|bt_drv|conninfra|oplus_chg|tfa98xx' || echo '(none matched)')"

DMESG_OUT="$(run_su "dmesg" | tr -d '\r')"
DMESG_LINES="$(printf '%s\n' "${DMESG_OUT}" | grep -c . || true)"
if [[ "${DMESG_LINES}" -lt 10 ]]; then
  CRC_ERRORS="ERROR: failed to read dmesg via su (lines=${DMESG_LINES}): $(printf '%s\n' "${DMESG_OUT}" | head -n 3)"
  CRC_STATUS="FAIL (unable to read dmesg)"
else
  CRC_ERRORS="$(printf '%s\n' "${DMESG_OUT}" | grep -iE 'disagrees about version|Unknown symbol|CRC mismatch|CFI failure|tfa98xx.*failed' | head -n 40 || true)"
  if [[ -z "${CRC_ERRORS}" ]]; then
    CRC_STATUS="PASS (0 CRC/symbol/CFI errors)"
  else
    CRC_STATUS="FAIL (errors detected!)"
  fi
fi

CMDLINE="$(adb shell cat /proc/cmdline 2>/dev/null | tr -d '\r' || true)"
AUDIT_LIMIT="$(printf '%s\n' "${CMDLINE}" | grep -oE 'audit_backlog_limit=[0-9]+' | head -n 1 || true)"
if [[ -z "${AUDIT_LIMIT}" ]]; then
  AUDIT_LIMIT="$(run_su "cat /proc/sys/kernel/audit_backlog_limit 2>/dev/null" | tr -d '\r')"
fi
AUDIT_LIMIT="${AUDIT_LIMIT:-default (kernel cmdline unset)}"
DS_CHECK="$(run_su "if [ -x /data/local/Droidspaces/bin/droidspaces ]; then /data/local/Droidspaces/bin/droidspaces check; else droidspaces check; fi" | tr -d '\r')"

cat > "${OUT_FILE}" << EOF
# OnePlus Ace 2V (LineageOS) Droidspaces Real-Device Validation Report

- **Date (UTC)**: $(date -u '+%Y-%m-%d %H:%M:%S UTC')
- **Model / Device / ProjectID**: \`${MODEL}\` / \`${DEVICE}\` / \`${PRJNAME}\`
- **LineageOS Build**: \`${LINEAGE_VER}\` (\`${BUILD_ID}\`)
- **Kernel (\`uname -r\`)**: \`${UNAME_R}\`
- **Active Slot / SELinux**: \`${SLOT}\` / \`${SELINUX}\`
- **Loaded Kernel Modules**: ${MOD_COUNT}
- **CRC / Symbol / CFI Gate**: **${CRC_STATUS}**
- **Phantom Process Limit / Audit Backlog**: \`${PHANTOM}\` / \`${AUDIT_LIMIT}\`

## 1. Key MT6983 Hardware Modules Loaded (\`lsmod\`)

\`\`\`text
${KEY_MODS}
\`\`\`

## 2. Kernel Module CRC / Symbol / CFI Errors (\`dmesg\`)

\`\`\`text
${CRC_ERRORS:-<none>}
\`\`\`

## 3. \`droidspaces check\` Live Probe Output

\`\`\`text
${DS_CHECK}
\`\`\`

## 4. Manual Acceptance Checklist (fill before submitting upstream PR)

- [ ] Wi-Fi 6 / Bluetooth / 5G Mobile Data / VoLTE working
- [ ] OV64B Main Camera / Ultrawide / Front Camera & Flashlight working
- [ ] Under-display Optical Fingerprint (UDFPS) & 80W SuperVOOC charging working
- [ ] Speaker audio & Type-C audio working
- [ ] Debian/Ubuntu ext4 sparse container (\`rootfs.img\`) boots \`systemd\` PID 1 with 0 failed units
- [ ] Container NAT networking, DNS resolution, and \`docker run hello-world\` (overlay2) succeed
- [ ] Exiting Droidspaces app terminal repeatedly does NOT trigger watchdog reboot (Issue #390)
EOF

echo "Saved validation report to: ${OUT_FILE}"
echo "CRC / Symbol / CFI Gate: ${CRC_STATUS}"
