#!/usr/bin/env bash
# Verify packaged artifacts: checksums, resolution, permissions, and a smoke
# launch. Fails on a missing shared library or an accidental dev artifact.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dist="$root/dist"
version="$(tr -d '[:space:]' < "$root/VERSION")"
name="KONCET-$version-linux-x86_64"

fail() {
  echo "verify-artifacts: $*" >&2
  exit 1
}

[[ -d "$dist" ]] || fail "dist/ does not exist; run just package first"
(
  cd "$dist"
  sha256sum -c SHA256SUMS
)

work="$(mktemp -d "${TMPDIR:-/tmp}/koncet-verify.XXXXXX")"
trap 'rm -rf "$work"' EXIT

audit_tree() {
  local tree="$1"
  local binary="$tree/koncet"
  [[ -x "$binary" ]] || fail "missing executable in $tree"
  if [[ -d "$tree/lib" ]]; then
    export LD_LIBRARY_PATH="$tree/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  fi
  if ldd "$binary" 2>&1 | grep -q 'not found'; then
    ldd "$binary" >&2 || true
    fail "unresolved shared libraries in $tree"
  fi
  if find "$tree" -type f -perm -0002 | grep -q .; then
    fail "world-writable file in $tree"
  fi
  if find "$tree" \( -name 'koncet.db' -o -name '*.sqlite' -o -name '*.dart_tool' \) | grep -q .; then
    fail "development data leaked into $tree"
  fi
  local bad
  bad="$(
    cd "$tree" &&
      find . -type f \( -name 'koncet' -o -name '*.so' -o -name '*.so.*' \) -print0 |
      while IFS= read -r -d '' file; do
        rpath="$(patchelf --print-rpath "$file" 2>/dev/null || true)"
        if [[ -n "$rpath" && ! "$rpath" =~ ^\$ORIGIN(/|$) ]]; then
          printf '%s :: %s\n' "${file#./}" "$rpath"
        fi
      done | head -n 5
  )"
  if [[ -n "$bad" ]]; then
    echo "$bad" >&2
    fail "non-relocatable RUNPATH in $tree (expected paths relative to \$ORIGIN)"
  fi
}

echo "verifying tar.gz"
mkdir -p "$work/tar"
tar -C "$work/tar" -xzf "$dist/$name.tar.gz"
audit_tree "$work/tar/$name"

echo "verifying AppImage"
if [[ "${KONCET_SKIP_APPIMAGE_EXTRACT:-0}" == "1" || -e /etc/NIXOS ]]; then
  echo "skipping AppImage extraction on this host (appimage-run intercepts execution)"
else
  mkdir -p "$work/appimage"
  (
    cd "$work/appimage"
    "$dist/$name.AppImage" --appimage-extract >/dev/null
  )
  audit_tree "$work/appimage/squashfs-root/usr/bin"
  for size in 16 32 48 64 128 256 512; do
    icon="$work/appimage/squashfs-root/usr/share/icons/hicolor/${size}x${size}/apps/koncet.png"
    [[ -f "$icon" ]] || fail "missing ${size}x${size} icon in AppImage"
  done
fi

smoke() {
  local binary="$1"
  shift
  local log="$work/smoke.log"
  set +e
  if command -v Xvfb >/dev/null 2>&1 && [[ -z "${DISPLAY:-}" ]]; then
    Xvfb :96 -screen 0 1280x800x24 >/dev/null 2>&1 &
    local xvfb=$!
    export DISPLAY=:96
    sleep 1
    timeout -s KILL 6 "$binary" "$@" >"$log" 2>&1
    local status=$?
    kill "$xvfb" 2>/dev/null || true
  else
    timeout -s KILL 6 "$binary" "$@" >"$log" 2>&1
    local status=$?
  fi
  set -e
  if [[ "$status" != "0" && "$status" != "124" && "$status" != "137" ]]; then
    tail -30 "$log" >&2 || true
    fail "smoke launch failed with $status"
  fi
  if grep -qE 'error while loading shared libraries|GLib-GIO-ERROR|cannot open display' "$log"; then
    cat "$log" >&2
    fail "smoke launch reported a runtime error"
  fi
}

echo "smoke launching the tar bundle"
mkdir -p "$work/data"
XDG_DATA_HOME="$work/data" smoke "$work/tar/$name/koncet"

echo "artifacts verified: $name"
