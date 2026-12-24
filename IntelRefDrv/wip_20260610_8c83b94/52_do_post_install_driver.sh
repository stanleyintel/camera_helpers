#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
for arg in "$@"; do
  case "$arg" in
    --dry) DRY_RUN=true ;;
    *)
      echo "Unsupported argument: $arg" >&2
      echo "Usage: $0 [--dry]" >&2
      exit 1
      ;;
  esac
done

run() {
  printf ''
  printf '%q ' "$@"
  printf '\n'
  if ! $DRY_RUN; then
    "$@"
  fi
}

if [ ! -f /etc/udev/rules.d/99-ipu-psys.rules ]; then
  run sudo sh -c 'cat > /etc/udev/rules.d/99-ipu-psys.rules << "EOL"
KERNEL=="ipu7-psys0", GROUP="video", MODE="0660"
EOL'
fi


echo ""
echo ""
echo "post install for drivers done"
echo ""
echo "reboot system in 1 min."
echo "ctrl-c if you want to reboot by yourself later"

run sleep 60

run sudo reboot
