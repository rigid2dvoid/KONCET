#!/usr/bin/env bash
# Render the application icon PNGs from apps/desktop/packaging/koncet.svg.
# Requires resvg (available in the dev shell or via `nix shell nixpkgs#resvg`).
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
master="$root/apps/desktop/packaging/koncet.svg"
icons="$root/apps/desktop/packaging/icons/hicolor"
sizes=(16 32 48 64 128 256 512)

if command -v resvg >/dev/null 2>&1; then
  render() { resvg "$@"; }
elif command -v nix >/dev/null 2>&1; then
  render() { nix shell nixpkgs#resvg -c resvg "$@"; }
else
  echo "render-icons: resvg is required (or use the Nix dev shell)" >&2
  exit 1
fi

for size in "${sizes[@]}"; do
  out="$icons/${size}x${size}/apps/koncet.png"
  mkdir -p "$(dirname "$out")"
  render --width "$size" --height "$size" "$master" "$out"
done

# Convenience copy used at the top level of the portable bundle.
cp "$icons/256x256/apps/koncet.png" "$root/apps/desktop/packaging/koncet.png"
echo "render-icons: wrote ${#sizes[@]} sizes to $icons"
