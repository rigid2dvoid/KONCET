#!/usr/bin/env bash
# Run the portable artifacts in a fresh distribution container.
# Expects /assets (or $1) with the unpacked release assets and optional
# INSTALL_CMD to install host X11/Mesa runtime packages.
set -euo pipefail

assets="${1:-/assets}"
name="${DISTRO_NAME:-container}"

fail() {
  echo "portable-check[$name]: $*" >&2
  printf '::error title=portable-%s::%s\n' "$name" \
    "$(printf '%s' "$*" | tr '\n' ' ' | cut -c1-500)"
  exit 1
}

if [[ -n "${INSTALL_CMD:-}" ]]; then
  echo "portable-check[$name]: installing runtime packages"
  if ! bash -lc "$INSTALL_CMD" >/tmp/install.log 2>&1; then
    tail -40 /tmp/install.log >&2
    fail "package installation failed"
  fi
fi

tarfile="$(find "$assets" -maxdepth 1 -type f -name 'KONCET-*-linux-x86_64.tar.gz' | head -n1)"
appimage="$(find "$assets" -maxdepth 1 -type f -name 'KONCET-*-linux-x86_64.AppImage' | head -n1)"
[[ -n "$tarfile" ]] || fail "no tar.gz asset in $assets"
[[ -n "$appimage" ]] || fail "no AppImage asset in $assets"

work="$(mktemp -d "${TMPDIR:-/tmp}/koncet-distro-${name}.XXXXXX")"
xvfb_pid=""
cleanup() {
  [[ -n "$xvfb_pid" ]] && kill "$xvfb_pid" 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

display=":91"
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix
Xvfb "$display" -screen 0 1280x800x24 -ac >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
sleep 1
if ! kill -0 "$xvfb_pid" 2>/dev/null; then
  cat "$work/xvfb.log" >&2 || true
  fail "Xvfb failed to start: $(tail -n1 "$work/xvfb.log" 2>/dev/null || true)"
fi

check_log() {
  local label="$1" log="$2" data="$3"
  if [[ ! -f "$data/koncet/koncet.db" ]]; then
    tail -30 "$log" >&2 || true
    fail "$label did not create koncet.db: $(tail -n1 "$log" 2>/dev/null || true)"
  fi
  local fatal
  fatal="$(grep -E 'error while loading shared libraries|Failed to load dynamic library|Unhandled Exception|\[ERROR:|No provider of eglGetPlatformDisplayEXT|cannot open display|Couldn.t open lib(EGL|GLES)' "$log" |
    grep -v 'Impeller validation: Could not determine GL version' |
    grep -v 'Failed to create platform view rendering surface' |
    head -n1 || true)"
  if [[ -n "$fatal" ]]; then
    tail -40 "$log" >&2 || true
    fail "$label: $fatal"
  fi
  if grep -q 'Impeller validation: Could not determine GL version\|Failed to create platform view rendering surface\|Failed to create EGL context' "$log"; then
    echo "portable-check[$name]: $label started without a headless GL context (Xvfb/Mesa limitation)"
  fi
}

run_app() {
  local label="$1" dir="$2" exe="$3" data="$4" log="$5"
  set +e
  (
    cd "$dir"
    env DISPLAY="$display" XDG_DATA_HOME="$data" LIBGL_ALWAYS_SOFTWARE=1 \
      APPIMAGE_EXTRACT_AND_RUN=1 timeout -k 2 8 "$exe"
  ) >"$log" 2>&1
  local status=$?
  set -e
  case "$status" in
    0|124|137) ;;
    *)
      tail -40 "$log" >&2 || true
      local diag
      diag="$(grep -E 'No provider|Couldn.t open|error while loading|undefined symbol|Failed to create|\[ERROR:|Unhandled|Aborted' "$log" | head -n3 | paste -sd '|' - || true)"
      fail "$label exited with $status: ${diag:-$(tail -n1 "$log" 2>/dev/null || true)}"
      ;;
  esac
  check_log "$label" "$log" "$data"
  echo "portable-check[$name]: $label ok (status $status)"
}

echo "portable-check[$name]: testing tar.gz without LD_LIBRARY_PATH"
mkdir -p "$work/tar"
tar -xzf "$tarfile" -C "$work/tar"
bundle="$(find "$work/tar" -mindepth 1 -maxdepth 1 -type d | head -n1)"
[[ -n "$bundle" ]] || fail "tar.gz did not contain a bundle directory"
run_app "tar.gz" "$bundle" "./koncet" "$work/data-tar" "$work/tar.log"

echo "portable-check[$name]: testing AppImage with extract-and-run"
mkdir -p "$work/appimage"
cp "$appimage" "$work/appimage/koncet.AppImage"
chmod +x "$work/appimage/koncet.AppImage"
run_app "AppImage" "$work/appimage" "./koncet.AppImage" "$work/data-appimage" "$work/appimage.log"

echo "portable-check[$name]: all checks passed"
