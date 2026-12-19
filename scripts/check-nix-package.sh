#!/usr/bin/env bash
# Gate for the native Nix package: build packages.koncet, audit the installed
# tree, launch it under Xvfb, and confirm the runtime makes no INET/INET6
# syscalls.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

fail() {
  echo "check-nix-package: $*" >&2
  exit 1
}

for tool in nix Xvfb strace patchelf; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool is required"
done

echo "building packages.koncet"
out="$(nix build .#koncet --no-link --print-out-paths)"
[[ -x "$out/bin/koncet" ]] || fail "missing $out/bin/koncet"

echo "checking installed tree"
# The native package links GTK from the Nix store; it must not bundle a second
# copy of the toolkit.
if find "$out/app/koncet/lib" \( -name 'libgtk-3*' -o -name 'libglib-2.0*' \) | grep -q .; then
  fail "native package bundled GTK or GLib libraries"
fi
[[ -f "$out/share/applications/koncet.desktop" ]] ||
  fail "missing $out/share/applications/koncet.desktop"
grep -qx 'Icon=koncet' "$out/share/applications/koncet.desktop" ||
  fail "desktop entry does not reference the koncet icon"
for size in 16 32 48 64 128 256 512; do
  unit="$out/share/icons/hicolor/${size}x${size}/apps/koncet.png"
  [[ -f "$unit" ]] || fail "missing $unit"
done

# Resolve libraries with the package's own dynamic loader. The host ldd (for
# example Ubuntu's glibc) cannot load libraries built against the newer Nix
# glibc in the closure.
main="$out/app/koncet/koncet"
interp="$(patchelf --print-interpreter "$main" 2>/dev/null || true)"
[[ -n "$interp" ]] || fail "missing dynamic loader in $main"
[[ "$interp" == /nix/store/* ]] || fail "dynamic loader is not from the Nix store: $interp"
[[ -x "$interp" ]] || fail "dynamic loader is not executable: $interp"
for binary in "$main" \
  "$out/app/koncet/lib/libkoncet_ffi.so" "$out/app/koncet/lib/libflutter_linux_gtk.so"; do
  listing="$("$interp" --list "$binary" 2>&1 || true)"
  if grep -qE 'not found|cannot open shared object file|error while loading shared libraries' \
    <<<"$listing"; then
    echo "$listing" >&2
    fail "unresolved shared libraries for $binary"
  fi
done

bad_rpath="$(
  find "$out" -type f \( -name 'koncet' -o -name '*.so' -o -name '*.so.*' \) \
    -exec patchelf --print-rpath {} \; 2>/dev/null |
    tr ':' '\n' |
    grep -E '^/(build|home|tmp|workspace)/' || true
)"
if [[ -n "$bad_rpath" ]]; then
  echo "$bad_rpath" >&2
  fail "build-host paths leaked into RUNPATH"
fi

echo "smoke launching the native package"
# Non-NixOS hosts have no /run/opengl-driver. Point the Nix glvnd/EGL stack at
# Mesa from nixpkgs so GTK can create a GL context under Xvfb.
if [[ ! -e /run/opengl-driver/lib/libEGL_mesa.so.0 ]]; then
  mesa="$(nix build .#koncet-check-mesa --no-link --print-out-paths)"
  export LD_LIBRARY_PATH="$mesa/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export __EGL_VENDOR_LIBRARY_DIRS="$mesa/share/glvnd/egl_vendor.d"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/koncet-nix-check.XXXXXX")"
display=":${KONCET_NIX_CHECK_DISPLAY:-95}"
Xvfb "$display" -screen 0 1280x800x24 >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
trap 'kill "$xvfb_pid" 2>/dev/null || true; rm -rf "$work"' EXIT
sleep 1

set +e
DISPLAY="$display" XDG_DATA_HOME="$work/data" \
  timeout -s KILL 8 "$out/bin/koncet" >"$work/app.log" 2>&1
status=$?
set -e
if [[ "$status" != "0" && "$status" != "124" && "$status" != "137" ]]; then
  tail -40 "$work/app.log" >&2 || true
  fail "native package exited with $status"
fi
if grep -qE 'Failed to load dynamic library|Unhandled Exception|\[ERROR:' "$work/app.log"; then
  tail -40 "$work/app.log" >&2
  fail "native package reported a runtime error"
fi
if [[ ! -f "$work/data/koncet/koncet.db" ]]; then
  tail -40 "$work/app.log" >&2
  fail "native package did not create its database"
fi

echo "checking the native package makes no network syscalls"
KONCET_BUNDLE="$out/bin/koncet" KONCET_RUNTIME_OFFLINE=1 \
  "$root/scripts/check-offline.sh"

echo "native Nix package verified: $out"
