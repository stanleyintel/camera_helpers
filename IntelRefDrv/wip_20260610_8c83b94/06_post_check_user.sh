#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CURRENT_DIR="$(pwd)"
DRIVER_DIR="$CURRENT_DIR/Intel-MIPI-CSI-Camera-Reference-Driver"
REQUIRED_IASL_VERSION="20260408"

ERROR_COUNT=0
WARNING_COUNT=0

pass() {
  echo "[PASS] $1"
}

warn() {
  echo "[WARN] $1"
  WARNING_COUNT=$((WARNING_COUNT + 1))
}

fail() {
  echo "[FAIL] $1"
  ERROR_COUNT=$((ERROR_COUNT + 1))
}

check_exists() {
  local path="$1"
  local label="$2"
  if sudo test -e "$path"; then
    pass "$label exists: $path"
    return 0
  fi
  fail "$label missing: $path"
  return 1
}

echo "=== IPU FW check ==="

check_file_versions_from_strings() {
  local path="$1"
  local label="$2"
  shift 2

  if ! check_exists "$path" "$label"; then
    return
  fi

  local strings_out
  if ! strings_out="$(sudo strings -a "$path" 2>/dev/null)"; then
    fail "Unable to read strings from $label: $path"
    return
  fi

  local ver
  for ver in "$@"; do
    if grep -Fq "$ver" <<<"$strings_out"; then
      pass "$label contains version: $ver"
    else
      fail "$label missing version: $ver"
    fi
  done
}

check_file_versions_from_strings \
  "/usr/lib/firmware/intel/ipu/ipu7ptl_fw.bin" \
  "IPU firmware binary" \
  "1.2.1.260323214446" \
  "1.2.1.260323214441"

echo "=== Other packages check ==="

check_pkg_from_download_01() {
  local pkg="$1"
  if dpkg-query -W -f='${Status}\n' "$pkg" 2>/dev/null | grep -Fxq 'install ok installed'; then
    pass "Package installed: $pkg"
  else
    fail "Package not installed: $pkg"
    return
  fi

  if apt-cache policy "$pkg" | grep -A4 '\*\*\*' | grep -q 'download\.01'; then
    pass "Package source is download.01: $pkg"
  else
    fail "Package source is not download.01: $pkg"
  fi
}

for pkg in libva2 intel-media-va-driver-non-free libigdgmm-dev; do
  check_pkg_from_download_01 "$pkg"
done

echo ""
echo "Validation summary: ${ERROR_COUNT} fail, ${WARNING_COUNT} warning"
if ((ERROR_COUNT > 0)); then
  exit 1
fi
