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

WORK_DIR="$(pwd)"
DRIVER_DIR="$WORK_DIR/Intel-MIPI-CSI-Camera-Reference-Driver"
RELEASE_BRANCH="release/26Q4.1"
REPO_URL="https://github.com/intel/Intel-MIPI-CSI-Camera-Reference-Driver.git"

if [[ -d "$DRIVER_DIR/.git" ]]; then
  echo "already cloned: $DRIVER_DIR"
  exit 0
fi

if [[ -e "$DRIVER_DIR" ]]; then
  echo "ERROR: path exists and is not a git repo: $DRIVER_DIR" >&2
  exit 1
fi

run git clone "$REPO_URL" -b "$RELEASE_BRANCH" "$DRIVER_DIR"
run git -C "$DRIVER_DIR" submodule update --init --recursive

