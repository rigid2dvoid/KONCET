#!/usr/bin/env bash
# Bundle the user-space GTK stack next to a Flutter Linux bundle.
#
# The host still provides the glibc loader, GPU/GL/EGL/GBM/DRM drivers, the
# display server, and the D-Bus session. Everything below that line ships with
# the application so a minimal container and NixOS can run it without setting
# LD_LIBRARY_PATH.
set -euo pipefail

target="${1:-}"
if [[ -z "$target" || ! -x "$target/koncet" ]]; then
  echo "usage: $0 BUNDLE_DIR (must contain the koncet executable)" >&2
  exit 2
fi
target="$(cd "$target" && pwd)"
libdir="$target/lib"
mkdir -p "$libdir"

if ! command -v patchelf >/dev/null 2>&1; then
  echo "bundle-gtk: patchelf is required" >&2
  exit 1
fi

# Host-provided pieces. Bundling any of these breaks the host driver stack.
keep_host() {
  case "$1" in
    ld-linux*|libc.so*|libm.so*|libpthread.so*|libdl.so*|librt.so*|libresolv.so*|libutil.so*|libanl.so*|libnss_*)
      return 0 ;;
    libGL.so*|libOpenGL.so*|libEGL.so*|libGLX.so*|libGLdispatch.so*|libgbm.so*|libdrm.so*|libvulkan.so*|libnvidia*|libcuda*)
      return 0 ;;
    # GLVND user API libraries belong to the host graphics stack.
    libGLESv1_CM.so*|libGLESv2.so*)
      return 0 ;;
    # Mesa on newer distros links the host Wayland client library and fails
    # when an older bundled copy (missing newer protocol symbols) shadows it.
    libwayland-client.so*|libwayland-cursor.so*|libwayland-egl.so*|libwayland-server.so*)
      return 0 ;;
    # The host GPU drivers (Mesa/LLVM) are newer than our build host and need
    # the host C++/GCC runtime. Bundling the old ones breaks them on newer
    # distros with GLIBCXX version mismatches.
    libstdc++.so*|libgcc_s.so*)
      return 0 ;;
    *) return 1 ;;
  esac
}

collect() {
  ldd "$@" 2>/dev/null | awk '
    /=> \// { print $3 }
    /^[[:space:]]*\/.*\(0x/ { print $1 }
  '
}

copied=0
bundle_library() {
  local library="$1" base soname name
  [[ -f "$library" ]] || return 0
  # Flutter's own libs already live in the bundle.
  [[ "$library" == "$libdir/"* ]] && return 0
  base="$(basename "$library")"
  keep_host "$base" && return 0
  [[ -e "$libdir/$base" ]] && return 0
  soname="$(readelf -d "$library" 2>/dev/null |
    sed -n 's/.*SONAME.*\[\(.*\)\].*/\1/p' | head -n1)"
  name="${soname:-$base}"
  cp -Lf "$library" "$libdir/$name"
  chmod u+w "$libdir/$name"
  if [[ "$name" != "$base" ]]; then
    ln -sf "$name" "$libdir/$base"
  fi
  copied=$((copied + 1))
}

mapfile -t libraries < <(
  {
    collect "$target/koncet"
    for plugin in "$libdir"/libflutter_linux_gtk.so "$libdir"/libapp.so; do
      [[ -e "$plugin" ]] && collect "$plugin"
    done
  } | sort -u
)
for library in "${libraries[@]}"; do
  bundle_library "$library"
done
# GSettings schemas, if the build host exposes them.
schema_source="${GSETTINGS_SCHEMA_SOURCE:-}"
if [[ -z "$schema_source" ]]; then
  if [[ -d /usr/share/glib-2.0/schemas ]]; then
    schema_source=/usr/share/glib-2.0/schemas
  elif command -v pkg-config >/dev/null 2>&1; then
    glib_prefix="$(pkg-config --variable=prefix glib-2.0 2>/dev/null || true)"
    [[ -n "$glib_prefix" && -d "$glib_prefix/share/glib-2.0/schemas" ]] &&
      schema_source="$glib_prefix/share/glib-2.0/schemas"
  fi
fi
  if [[ -n "$schema_source" && -d "$schema_source" ]]; then
    schema_target="$target/share/glib-2.0/schemas"
    mkdir -p "$schema_target"
    cp -Lf "$schema_source"/*.gschema.xml "$schema_target"/ 2>/dev/null || true
    chmod -R u+w "$schema_target"
  if command -v glib-compile-schemas >/dev/null 2>&1; then
    glib-compile-schemas "$schema_target"
  else
    echo "bundle-gtk: glib-compile-schemas not found; schemas are uncompiled" >&2
  fi
fi

# GIO modules (TLS, proxies, file monitors). Host modules are not assumed.
gio_source="${GIO_MODULE_SOURCE:-}"
if [[ -z "$gio_source" ]] && command -v pkg-config >/dev/null 2>&1; then
  gio_source="$(pkg-config --variable=giomoduledir gio-2.0 2>/dev/null || true)"
fi
if [[ -n "$gio_source" && -d "$gio_source" ]]; then
  mkdir -p "$libdir/gio/modules"
  cp -Lf "$gio_source"/*.so "$libdir/gio/modules"/ 2>/dev/null || true
  chmod -R u+w "$libdir/gio/modules"
fi

# GdkPixbuf loaders and their cache.
pixbuf_source="${GDK_PIXBUF_MODULE_SOURCE:-}"
if [[ -z "$pixbuf_source" ]] && command -v pkg-config >/dev/null 2>&1; then
  pixbuf_source="$(pkg-config --variable=gdk_pixbuf_moduledir gdk-pixbuf-2.0 2>/dev/null || true)"
fi
if [[ -n "$pixbuf_source" && -d "$pixbuf_source" ]]; then
  pixbuf_target="$libdir/gdk-pixbuf-2.0/2.10.0/loaders"
  mkdir -p "$pixbuf_target"
  cp -Lf "$pixbuf_source"/*.so "$pixbuf_target"/ 2>/dev/null || true
  chmod -R u+w "$pixbuf_target"
  if command -v gdk-pixbuf-query-loaders >/dev/null 2>&1; then
    gdk-pixbuf-query-loaders "$pixbuf_target"/*.so > \
      "$libdir/gdk-pixbuf-2.0/2.10.0/loaders.cache"
    sed -i "s#$pixbuf_target/##g" "$libdir/gdk-pixbuf-2.0/2.10.0/loaders.cache"
  else
    echo "bundle-gtk: gdk-pixbuf-query-loaders not found; loaders are uncached" >&2
  fi
fi

# GTK input-method and print modules.
if command -v pkg-config >/dev/null 2>&1; then
  gtk_libdir="$(pkg-config --variable=libdir gtk+-3.0 2>/dev/null || true)"
  for module_dir in "$gtk_libdir/gtk-3.0/3.0.0" "$gtk_libdir/gtk-3.0"; do
    if [[ -d "$module_dir" ]]; then
      mkdir -p "$libdir/gtk-3.0"
      cp -Rf "$module_dir"/. "$libdir/gtk-3.0"/ 2>/dev/null || true
      chmod -R u+w "$libdir/gtk-3.0"
      break
    fi
  done
fi

# Transitive dependencies of the modules above. The first pass walks the
# executable and Flutter plugins; GIO, GdkPixbuf, and GTK modules can pull in
# libraries that do not appear there.
for _pass in 1 2; do
  added=0
  while IFS= read -r library; do
    [[ -n "$library" ]] || continue
    before=$copied
    bundle_library "$library"
    [[ "$copied" -gt "$before" ]] && added=$((added + 1))
  done < <(
    find "$libdir" -type f \( -name '*.so' -o -name '*.so.*' \) -print0 |
      xargs -0 -r ldd 2>/dev/null |
      awk '/=> \// { print $3 } /^[[:space:]]*\/.*\(0x/ { print $1 }' |
      sort -u
  )
  [[ "$added" -eq 0 ]] && break
done

# Rewrite every RUNPATH to a path relative to the bundle. Libraries without a
# RUNPATH must get one too: transitive dependencies of a bundled library are
# not resolved through the executable's RUNPATH. Build hosts also leak store
# or home directories into RUNPATH, so normalize every file unconditionally.
rewrite_rpath() {
  local file="$1" current rel newrp
  current="$(patchelf --print-rpath "$file" 2>/dev/null || true)"
  rel="$(realpath --relative-to="$(dirname "$file")" "$libdir")"
  if [[ "$rel" == "." ]]; then
    newrp='$ORIGIN'
  else
    newrp="\$ORIGIN/$rel"
  fi
  if [[ "$current" != "$newrp" ]]; then
    chmod u+w "$file" 2>/dev/null || true
    patchelf --set-rpath "$newrp" "$file"
  fi
}

rewrite_rpath "$target/koncet"
while IFS= read -r file; do
  rewrite_rpath "$file"
done < <(find "$libdir" -type f \( -name '*.so' -o -name '*.so.*' \))

echo "bundle-gtk: bundled $copied libraries into $libdir"
