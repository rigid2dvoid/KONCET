#!/usr/bin/env bash
# Build the current working tree and replace the local desktop preview install.
# This is a local development convenience only; it does not build release
# artifacts or publish anything.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! command -v flutter >/dev/null 2>&1; then
  if command -v nix >/dev/null 2>&1; then
    exec nix develop -c bash "$0" "$@"
  fi
  echo "local-preview: flutter is required (run inside nix develop)" >&2
  exit 1
fi

cd "$root/apps/desktop"
flutter build linux --debug --dart-define=KONCET_INITIAL_ROUTE=/home

bundle="$root/apps/desktop/build/linux/x64/debug/bundle"
[[ -x "$bundle/koncet" ]] || {
  echo "local-preview: debug bundle was not built" >&2
  exit 1
}

install_dir="$HOME/.local/lib/koncet-preview"
rm -rf "$install_dir"
mkdir -p "$install_dir"
cp -a "$bundle/." "$install_dir/"

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
cat > "$HOME/.local/bin/koncet" <<EOF
#!/bin/sh
exec "$install_dir/koncet" "\$@"
EOF
chmod 0755 "$HOME/.local/bin/koncet"

for size in 16 32 48 64 128 256 512; do
  icon="$root/apps/desktop/packaging/icons/hicolor/${size}x${size}/apps/koncet.png"
  [[ -f "$icon" ]] || continue
  install -Dm644 "$icon" \
    "$HOME/.local/share/icons/hicolor/${size}x${size}/apps/koncet.png"
done

cat > "$HOME/.local/share/applications/koncet.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=KONCET
GenericName=Deployment simulation workbench
Comment=Local preview of the current KONCET working tree
Exec=$HOME/.local/bin/koncet
Icon=koncet
Terminal=false
Categories=Development;
Keywords=simulation;deployment;build;operations;
StartupWMClass=dev.koncet.koncet
EOF
chmod 0644 "$HOME/.local/share/applications/koncet.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true
fi

echo "local-preview: installed current working tree to $install_dir"
echo "local-preview: launcher -> $HOME/.local/bin/koncet"
