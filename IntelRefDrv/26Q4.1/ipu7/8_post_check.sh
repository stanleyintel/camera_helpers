#!/usr/bin/env bash
set -euo pipefail

# Run from the same working directory used by scripts 1-4.
REF_ROOT="${REF_ROOT:-$(pwd)}"
ENV_FILE="/etc/profile.d/ipu7-camera.sh"
ENV_LINES=(
  'export LIBVA_DRIVERS_PATH=/usr/lib/x86_64-linux-gnu/dri'
  'export LIBVA_DRIVER_NAME=iHD'
  'export LD_LIBRARY_PATH=/usr/lib:/usr/local/lib:/usr/lib64:/usr/lib/x86_64-linux-gnu'
  'export GST_GL_PLATFORM=egl'
  'export GST_GL_API=gles2'
  'export GST_PLUGIN_PATH=/usr/lib/gstreamer-1.0/'
)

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

has_other_rx() {
  local path="$1"
  local perm other
  perm="$(stat -c '%a' "$path")"
  other=$((perm % 10))
  (( (other & 4) != 0 && (other & 1) != 0 ))
}

check_exists() {
  local path="$1"
  local label="$2"
  if [[ -e "$path" ]]; then
    pass "$label exists: $path"
    return 0
  fi
  fail "$label missing: $path"
  return 1
}

is_elf_file() {
  local path="$1"
  file -b "$path" 2>/dev/null | grep -q 'ELF'
}

elf_header_signature() {
  local path="$1"
  readelf -h "$path" 2>/dev/null | awk -F: '
    /Class:/ || /Data:/ || /Machine:/ {
      gsub(/^[ \t]+/, "", $2);
      print $1 ":" $2
    }' | sort
}

elf_needed_signature() {
  local path="$1"
  readelf -d "$path" 2>/dev/null | awk '
    /\(NEEDED\)/ {
      gsub(/\[/, "", $NF);
      gsub(/\]/, "", $NF);
      print $NF
    }' | sort -u
}

elf_soname() {
  local path="$1"
  readelf -d "$path" 2>/dev/null | awk '
    /\(SONAME\)/ {
      gsub(/\[/, "", $NF);
      gsub(/\]/, "", $NF);
      print $NF
      exit
    }'
}

elf_exported_symbols_signature() {
  local path="$1"
  nm -D --defined-only "$path" 2>/dev/null | awk '{print $3}' | sort -u
}

check_same_file_warn() {
  local installed="$1"
  local built="$2"
  local label="$3"
  if [[ ! -f "$built" ]]; then
    warn "$label built reference not found: $built"
    return
  fi
  if [[ ! -f "$installed" ]]; then
    warn "$label installed file not found for compare: $installed"
    return
  fi

  if is_elf_file "$installed" && is_elf_file "$built"; then
    local hdr_i hdr_b need_i need_b soname_i soname_b sym_i sym_b
    hdr_i="$(elf_header_signature "$installed")"
    hdr_b="$(elf_header_signature "$built")"
    need_i="$(elf_needed_signature "$installed")"
    need_b="$(elf_needed_signature "$built")"
    soname_i="$(elf_soname "$installed")"
    soname_b="$(elf_soname "$built")"
    sym_i="$(elf_exported_symbols_signature "$installed")"
    sym_b="$(elf_exported_symbols_signature "$built")"

    if [[ "$hdr_i" == "$hdr_b" && "$need_i" == "$need_b" && "$soname_i" == "$soname_b" && "$sym_i" == "$sym_b" ]]; then
      pass "$label is compatible with built output"
    else
      warn "$label differs from built output ABI/signature: $installed vs $built"
    fi
    return
  fi

  if cmp -s "$installed" "$built"; then
    pass "$label matches built output"
  else
    warn "$label does not match built output: $installed vs $built"
  fi
}

kernel_log() {
  dmesg 2>/dev/null || sudo dmesg 2>/dev/null || journalctl -k -b --no-pager 2>/dev/null || true
}

echo "=== IPU detection (dmesg) ==="
KLOG="$(kernel_log)"
IPU_VER=""
FW_FILE=""
FW_COMMITS=""
PCI_ID="$(sed -nE 's/.*intel-ipu[0-9]+ [0-9a-f:.]+: Device (0x[0-9a-f]+).*/\1/p' <<<"$KLOG" | tail -1)"
if [[ -z "$PCI_ID" ]]; then
  fail "IPU device not found in kernel log (intel-ipu* 'Device 0x....' line missing)"
else
  # Same PCI ID -> plugin mapping as ipu7-camera-hal src/hal/hal_adaptor/HalAdaptor.cpp
  case "$PCI_ID" in
    0x645d) IPU_VER="ipu7x" ;;
    0xb05d) IPU_VER="ipu75xa" ;;
    0xd719) IPU_VER="ipu8" ;;
  esac
  if [[ -n "$IPU_VER" ]]; then
    pass "IPU device $PCI_ID -> $IPU_VER"
  else
    fail "IPU device $PCI_ID is not an IPU7 device supported by ipu7-camera-hal"
  fi

  FW_FILE="$(sed -nE 's/.*intel-ipu[0-9]+ [0-9a-f:.]+: firmware cpd file: ([^ ]+).*/\1/p' <<<"$KLOG" | tail -1)"
  FW_COMMITS="$(sed -nE 's/.*intel-ipu[0-9]+ [0-9a-f:.]+: Commit: +(commit_id:[0-9a-f]+).*/\1/p' <<<"$KLOG" | sort -u)"
  FW_VERSIONS="$(sed -nE 's/.*intel-ipu[0-9]+ [0-9a-f:.]+: Version: +([^ ]+).*/\1/p' <<<"$KLOG" | sort -u | paste -sd' ')"
  if [[ -n "$FW_FILE" ]]; then
    pass "IPU firmware loaded: $FW_FILE (version: ${FW_VERSIONS:-unknown})"
  else
    fail "IPU firmware load not found in kernel log"
  fi

  if grep -q 'IPU psys probe done' <<<"$KLOG"; then
    pass "IPU psys probe done"
  else
    fail "IPU psys probe not done"
  fi
fi

echo "=== 2_do_install_camera_bins.sh check ==="
BINS_REF="$REF_ROOT/ipu7-camera-bins"
if [[ ! -d "$BINS_REF" ]]; then
  fail "Reference tree missing: $BINS_REF"
else
  missing_bins=0

  while IFS= read -r src; do
    dst="/usr/lib/$(basename "$src")"
    if [[ ! -e "$dst" ]]; then
      fail "Missing runtime lib from camera-bins: $dst"
      missing_bins=1
    fi
  done < <(find "$BINS_REF"/lib "$BINS_REF"/lib/* -maxdepth 1 -type f -name 'lib*' 2>/dev/null | grep -Ev '/pkgconfig/|/firmware/' | sort -u || true)

  while IFS= read -r src; do
    dst="/lib/firmware/intel/ipu/$(basename "$src")"
    if [[ ! -e "$dst" ]]; then
      fail "Missing firmware from camera-bins: $dst"
      missing_bins=1
    elif ! cmp -s "$src" "$dst"; then
      fail "Installed firmware differs from camera-bins: $dst"
      missing_bins=1
    fi
  done < <(find "$BINS_REF"/lib/firmware/intel "$BINS_REF"/lib/firmware/intel/ipu -maxdepth 1 -type f -name '*.bin' 2>/dev/null | sort -u || true)

  while IFS= read -r src; do
    dst="/usr/lib/pkgconfig/$(basename "$src")"
    if [[ ! -e "$dst" ]]; then
      fail "Missing pkgconfig from camera-bins: $dst"
      missing_bins=1
    fi
  done < <(find "$BINS_REF"/lib/pkgconfig "$BINS_REF"/lib/*/pkgconfig -maxdepth 1 -type f 2>/dev/null | sort -u || true)

  while IFS= read -r src; do
    rel="${src#"$BINS_REF"/include/}"
    dst="/usr/include/$rel"
    if [[ ! -e "$dst" ]]; then
      fail "Missing header from camera-bins: $dst"
      missing_bins=1
    fi
  done < <(find "$BINS_REF"/include -type f 2>/dev/null | sort || true)

  if [[ "$missing_bins" -eq 0 ]]; then
    pass "camera-bins files look installed"
  fi

  # The kernel may also pick a distro .bin.zst; make sure the running FW is the camera-bins one.
  if [[ -n "$FW_FILE" ]]; then
    FW_REF="$BINS_REF/lib/firmware/$FW_FILE"
    if [[ ! -f "$FW_REF" ]]; then
      fail "Loaded firmware $FW_FILE is not provided by camera-bins"
    elif [[ -z "$FW_COMMITS" ]]; then
      warn "No firmware commit_id in kernel log, cannot verify running firmware"
    else
      fw_match=1
      while IFS= read -r commit; do
        if ! grep -aqF "$commit" "$FW_REF"; then
          fw_match=0
        fi
      done <<<"$FW_COMMITS"
      if [[ "$fw_match" -eq 1 ]]; then
        pass "Running firmware ($(paste -sd' ' <<<"$FW_COMMITS")) matches camera-bins $FW_FILE"
      else
        fail "Running firmware ($(paste -sd' ' <<<"$FW_COMMITS")) does not match camera-bins $FW_FILE (reboot needed?)"
      fi
    fi
  fi
fi

echo "=== 3_do_build_camera_hal.sh check ==="
HAL_REF="$REF_ROOT/ipu7-camera-hal"
if [[ ! -d "$HAL_REF" ]]; then
  warn "Reference tree not found (cannot compare built outputs): $HAL_REF"
fi

check_exists "/usr/lib/libcamhal.so" "Installed camera HAL"

if [[ -z "$IPU_VER" ]]; then
  fail "IPU version unknown, skip camera HAL plugin/config checks"
else
  check_exists "/usr/lib/libcamhal/plugins/$IPU_VER.so" "Installed camera HAL plugin" || true
  check_exists "/etc/camera/$IPU_VER/libcamhal_configs.json" "Installed camera HAL config" || true
fi

if [[ -d "$HAL_REF" ]]; then
  check_same_file_warn "/usr/lib/libcamhal.so" "$HAL_REF/build/src/hal/hal_adaptor/libcamhal.so.0.0.0" "libcamhal.so"
  if [[ -n "$IPU_VER" ]]; then
    check_same_file_warn "/usr/lib/libcamhal/plugins/$IPU_VER.so" "$HAL_REF/build/$IPU_VER.so" "$IPU_VER.so"
    check_same_file_warn "/etc/camera/$IPU_VER/libcamhal_configs.json" "$HAL_REF/config/linux/$IPU_VER/libcamhal_configs.json" "libcamhal_configs.json"
  fi
fi

if [[ -n "$IPU_VER" && -e "/usr/lib/libcamhal/plugins/$IPU_VER.so" ]]; then
  missing_deps="$(ldd "/usr/lib/libcamhal/plugins/$IPU_VER.so" 2>/dev/null | awk '/not found/ {print $1}' | paste -sd' ')"
  if [[ -z "$missing_deps" ]]; then
    pass "$IPU_VER.so has no missing shared library dependencies"
  else
    fail "$IPU_VER.so missing shared libraries: $missing_deps"
  fi
fi

echo "=== 4_do_build_icamerasrc.sh check ==="
ICAM_REF="$REF_ROOT/icamerasrc"
if [[ ! -d "$ICAM_REF" ]]; then
  warn "Reference tree not found (cannot compare built outputs): $ICAM_REF"
fi

check_exists "/usr/lib/gstreamer-1.0/libgsticamerasrc.so" "Installed icamerasrc plugin" || true

if [[ -d "$ICAM_REF" ]]; then
  check_same_file_warn "/usr/lib/gstreamer-1.0/libgsticamerasrc.so" "$ICAM_REF/src/.libs/libgsticamerasrc.so" "libgsticamerasrc.so"
fi

if ! command -v gst-inspect-1.0 >/dev/null 2>&1; then
  warn "gst-inspect-1.0 not found, cannot check icamerasrc plugin registration"
elif GST_PLUGIN_PATH=/usr/lib/gstreamer-1.0/ gst-inspect-1.0 icamerasrc >/dev/null 2>&1; then
  pass "GStreamer can load icamerasrc"
else
  fail "GStreamer cannot load icamerasrc (gst-inspect-1.0 icamerasrc)"
fi

echo "=== 7_do_post_install.sh check ==="

for path in \
  "/usr/lib/libcamhal" \
  "/usr/lib/libcamhal/plugins"; do
  if check_exists "$path" "Post-install permission target"; then
    if has_other_rx "$path"; then
      pass "others have r+x permission: $path"
    else
      fail "others do not have r+x permission: $path"
    fi
  fi
done

for pattern in \
  "/usr/lib/libgsticamerainterface-1.0.so*" \
  "/usr/lib/gstreamer-1.0/libgsticamerasrc.so*"; do
  shopt -s nullglob
  matches=($pattern)
  shopt -u nullglob

  if ((${#matches[@]} == 0)); then
    fail "Post-install permission target missing: $pattern"
    continue
  fi

  for p in "${matches[@]}"; do
    if has_other_rx "$p"; then
      pass "others have r+x permission: $p"
    else
      fail "others do not have r+x permission: $p"
    fi
  done
done

if check_exists "/etc/camera" "Camera config directory"; then
  if has_other_rx "/etc/camera"; then
    pass "others have r+x permission: /etc/camera"
  else
    fail "others do not have r+x permission: /etc/camera"
  fi
fi

RULE_FILE="/etc/udev/rules.d/99-ipu-psys.rules"
if [[ -f "$RULE_FILE" ]]; then
  if grep -q 'GROUP="video"' "$RULE_FILE" && grep -q 'MODE="0660"' "$RULE_FILE"; then
    pass "Udev rule exists with expected video/mode settings"
  else
    fail "Udev rule exists but expected settings are missing: $RULE_FILE"
  fi
else
  fail "Udev rule missing: $RULE_FILE"
fi

shopt -s nullglob
psys_nodes=(/dev/ipu*-psys0)
shopt -u nullglob
if ((${#psys_nodes[@]} == 0)); then
  fail "IPU psys device node missing: /dev/ipu*-psys0"
else
  for node in "${psys_nodes[@]}"; do
    node_perm="$(stat -c '%G %a' "$node")"
    if [[ "$node_perm" == "video 660" ]]; then
      pass "psys node has group video and mode 0660: $node"
    else
      fail "psys node group/mode is '$node_perm', expected 'video 660': $node"
    fi
  done
fi

CHECK_USER="${SUDO_USER:-$(id -un)}"
if id -nG "$CHECK_USER" | tr ' ' '\n' | grep -qx video; then
  pass "User $CHECK_USER is in group video"
else
  warn "User $CHECK_USER is not in group video (needed to open the psys node)"
fi

if check_exists "$ENV_FILE" "Environment file"; then
  for line in "${ENV_LINES[@]}"; do
    if grep -Fxq "$line" "$ENV_FILE"; then
      pass "$ENV_FILE contains: $line"
    else
      fail "$ENV_FILE missing export: $line"
    fi
  done
fi

for line in "${ENV_LINES[@]}"; do
  if grep -Fxq "$line" /etc/profile 2>/dev/null; then
    warn "Legacy export still in /etc/profile (rerun 7_do_post_install.sh to move it): $line"
  fi
done

echo ""
echo "Validation summary: ${ERROR_COUNT} fail, ${WARNING_COUNT} warning"
if ((ERROR_COUNT > 0)); then
  exit 1
fi
