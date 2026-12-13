#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

patterns='std::net|TcpStream|TcpListener|UdpSocket|reqwest|hyper::|ureq::|isahc|HttpClient|WebSocket|Socket\.connect|InternetAddress'

echo "static offline guard: scanning source for network APIs"
if grep -RInE "$patterns" \
  crates/*/src \
  apps/desktop/lib \
  packages/koncet_ui/lib \
  --exclude='frb_generated*' \
  --exclude-dir=rust; then
  echo "offline guard failed: a network API is referenced in application source" >&2
  exit 1
fi
echo "static offline guard passed"

if [[ "${KONCET_RUNTIME_OFFLINE:-0}" != "1" ]]; then
  echo "runtime syscall proof skipped (set KONCET_RUNTIME_OFFLINE=1 with a built bundle)"
  exit 0
fi

bundle="${KONCET_BUNDLE:-$root/apps/desktop/build/linux/x64/release/bundle/koncet}"
if [[ ! -x "$bundle" ]]; then
  echo "runtime offline check needs a release bundle at $bundle" >&2
  exit 1
fi
for tool in strace Xvfb; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "runtime offline check needs $tool" >&2
    exit 1
  }
done

work="$(mktemp -d "${TMPDIR:-/tmp}/koncet-offline.XXXXXX")"
trap 'rm -rf "$work"' EXIT
display=":${KONCET_OFFLINE_DISPLAY:-97}"
Xvfb "$display" -screen 0 1280x800x24 >"$work/xvfb.log" 2>&1 &
xvfb_pid=$!
trap 'kill "$xvfb_pid" 2>/dev/null || true; rm -rf "$work"' EXIT
sleep 1

set +e
DISPLAY="$display" XDG_DATA_HOME="$work/data" \
  timeout -s KILL 8 strace -f -e trace=network -o "$work/network.log" "$bundle" \
  >"$work/app.log" 2>&1
status=$?
set -e
if [[ "$status" != "124" && "$status" != "137" && "$status" != "0" ]]; then
  echo "application exited with $status during the offline check" >&2
  tail -40 "$work/app.log" >&2 || true
  exit 1
fi

# Unix sockets and netlink are local IPC. Any INET/INET6 use fails the gate.
if grep -E 'AF_INET6?|sin_port' "$work/network.log" >"$work/inet.log"; then
  echo "offline guard failed: runtime network syscalls were observed" >&2
  head -40 "$work/inet.log" >&2
  exit 1
fi
echo "runtime offline check passed: no INET/INET6 syscalls in the smoke window"
