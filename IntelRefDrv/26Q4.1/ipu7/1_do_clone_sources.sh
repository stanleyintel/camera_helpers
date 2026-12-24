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
RELEASE_BRANCH="release/26Q4.1"

clone_or_checkout() {
  local repo_url="$1"
  local repo_dir="$2"
  local commit_id="$3"
  local extra_ref="${4:-}"
  local repo_path="$WORK_DIR/$repo_dir"

  if [[ -d "$repo_path/.git" ]]; then
    run git -C "$repo_path" fetch --all --tags --prune
  elif [[ -e "$repo_path" ]]; then
    echo "Path already exists and is not a git repo: $repo_path" >&2
    exit 1
  else
    run git clone "$repo_url" "$repo_path"
  fi

  if [[ -n "$extra_ref" ]]; then
    run git -C "$repo_path" fetch origin "$extra_ref"
  fi

  run git -C "$repo_path" checkout -B "$RELEASE_BRANCH" "$commit_id"
  run git -C "$repo_path" submodule update --init --recursive
}

# Commit IDs from IPU75XA row of release/26Q4.1 README in
# https://github.com/intel/Intel-MIPI-CSI-Camera-Reference-Driver
clone_or_checkout https://github.com/intel/ipu7-camera-bins.git ipu7-camera-bins 0525cdfb501b56dcffbacd4e46a13c63ab0f2866
# a78ca0ee is only reachable through PR #83 of ipu7-camera-hal
clone_or_checkout https://github.com/intel/ipu7-camera-hal.git ipu7-camera-hal a78ca0eee0adacc92914176099910966ec84561c refs/pull/83/head
clone_or_checkout https://github.com/intel/icamerasrc.git icamerasrc 7517af78f49a18dde6de86042055aa14ebe6d184
