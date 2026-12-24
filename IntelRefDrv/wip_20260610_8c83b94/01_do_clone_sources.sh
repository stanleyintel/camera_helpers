#!/usr/bin/env bash
set -euo pipefail

DRY_RUN=false
POSITIONAL_ARGS=()

usage() {
  echo "Usage: $0 <release> <platform> [--dry]" >&2
  echo "  <release>: 26Q1.2 | 26Q2.1" >&2
  echo "  <platform>: arl | ptl" >&2
}

for arg in "$@"; do
  case "$arg" in
    --dry) DRY_RUN=true ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unsupported argument: $arg" >&2
      usage
      exit 1
      ;;
    *)
      POSITIONAL_ARGS+=("$arg")
      ;;
  esac
done

if [[ ${#POSITIONAL_ARGS[@]} -ne 2 ]]; then
  usage
  exit 1
fi

RELEASE="${POSITIONAL_ARGS[0]}"
PLATFORM="${POSITIONAL_ARGS[1]}"

run() {
  printf ''
  printf '%q ' "$@"
  printf '\n'
  if ! $DRY_RUN; then
    "$@"
  fi
}

WORK_DIR="$(pwd)"
RELEASE_BRANCH="release/$RELEASE"

case "$RELEASE:$PLATFORM" in
  26Q1.2:arl)
    BINS_COMMIT_ID="0b102acf2d95f86ec85f0299e0dc779af5fdfb81"
    HAL_COMMIT_ID="a647a0a0c660c1e43b00ae9e06c0a74428120f3a"
    ICAMERASRC_COMMIT_ID="4fb31db76b618aae72184c59314b839dedb42689"
    ;;
  26Q1.2:ptl)
    BINS_COMMIT_ID="2ef0857570b2dde3c2072fdacf22fdfff1a89bf2"
    HAL_COMMIT_ID="3b9388ecdb682b6e7e9f57a4192b4612bfb43410"
    ICAMERASRC_COMMIT_ID="4fb31db76b618aae72184c59314b839dedb42689"
    ;;
  26Q2.1:arl)
    BINS_COMMIT_ID="d9421fef539f24fc80c27002d5da753e193b0670"
    HAL_COMMIT_ID="f93eec544a5234bf0b610b3f76d64c8fa711c364"
    ICAMERASRC_COMMIT_ID="867c5b6ab7925c9b69b8374873a832266d97d7e5"
    ;;
  26Q2.1:ptl)
    BINS_COMMIT_ID="d235697c3bb41d56402d4805a7b82fdc938c077a"
    HAL_COMMIT_ID="ea085c325e7a67a811a0baa5ce2d1b8f5641ea02"
    ICAMERASRC_COMMIT_ID="867c5b6ab7925c9b69b8374873a832266d97d7e5"
    ;;
  *)
    echo "Unsupported release/platform combination: $RELEASE $PLATFORM" >&2
    usage
    exit 1
    ;;
esac

clone_or_checkout() {
  local repo_url="$1"
  local repo_dir="$2"
  local commit_id="$3"
  local repo_path="$WORK_DIR/$repo_dir"

  if [[ -d "$repo_path/.git" ]]; then
    run git -C "$repo_path" fetch --all --tags --prune
  elif [[ -e "$repo_path" ]]; then
    echo "Path already exists and is not a git repo: $repo_path" >&2
    exit 1
  else
    run git clone "$repo_url" "$repo_path"
  fi

  run git -C "$repo_path" checkout -B "$RELEASE_BRANCH" "$commit_id"
  run git -C "$repo_path" submodule update --init --recursive
}

clone_or_checkout https://github.com/intel/ipu7-camera-bins.git ipu7-camera-bins "$BINS_COMMIT_ID"
clone_or_checkout https://github.com/intel/ipu7-camera-hal.git ipu7-camera-hal "$HAL_COMMIT_ID"
clone_or_checkout https://github.com/intel/icamerasrc.git icamerasrc "$ICAMERASRC_COMMIT_ID"
