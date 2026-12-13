{
  description = "KONCET — offline infrastructure simulator";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        name = "koncet-dev";

        nativeBuildInputs = with pkgs; [
          clang
          cmake
          ninja
          pkg-config
        ];

        buildInputs = with pkgs; [
          gtk3
          gtk3.dev
          libepoxy
          libepoxy.dev
          libx11
          libx11.dev
          libxi
          libxi.dev
        ];

        packages = with pkgs; [
          cargo
          rustc
          rustfmt
          clippy
          cargo-deny
          just
          flutter
          flutter_rust_bridge_codegen
          python3
          curl
          patchelf
          file
          binutils
          git
          unzip
          xz
          xvfb
          xauth
        ];

        shellHook = ''
          # Flutter's native-asset hooks can run with a sanitized environment and
          # a different pkg-config. Force the Nix pkg-config and search path so
          # cnativeapi can find GTK/X11/Xi during `flutter test`.
          pkgconfig_dir="''${TMPDIR:-/tmp}/koncet-devshell-pkgconfig"
          mkdir -p "$pkgconfig_dir"
          {
            printf '#!/bin/sh\n'
            printf 'export PKG_CONFIG_PATH=%s\n' "$PKG_CONFIG_PATH"
            printf 'exec %s "$@"\n' "${pkgs.pkg-config}/bin/pkg-config"
          } > "$pkgconfig_dir/pkg-config"
          chmod +x "$pkgconfig_dir/pkg-config"
          export PATH="$pkgconfig_dir:$PATH"

          echo "KONCET dev shell"
          echo "  Rust:    $(cargo --version)"
          echo "  Flutter: $(flutter --version | head -n1)"
          echo "  GTK:     $(pkg-config --modversion gtk+-3.0 2>/dev/null || echo 'not found')"
          echo "  FRB:     $(flutter_rust_bridge_codegen --version 2>/dev/null | head -n1 || echo 'not found')"
        '';
      };
    };
}
