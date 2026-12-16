{
  description = "KONCET — offline infrastructure simulator";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      inherit (pkgs) lib;
      version = lib.strings.removeSuffix "\n" (builtins.readFile ./VERSION);
    in
    {
      packages.${system} = {
        koncet = pkgs.flutter.buildFlutterApplication (finalAttrs: {
          pname = "koncet";
          inherit version;

          # The Flutter app sits in a monorepo and depends on packages/koncet_ui
          # through a relative path, so the whole repository is the source. The
          # store path is named "source" so the unpacked directory matches
          # sourceRoot below.
          src = lib.cleanSourceWith {
            name = "source";
            src = ./.;
            filter = path: _type:
              let base = builtins.baseNameOf path;
              in !(builtins.elem base [
                "target"
                "build"
                "dist"
                ".dart_tool"
                ".git"
                ".opencode"
                "outputs"
                "result"
              ]);
          };
          sourceRoot = "source/apps/desktop";

          pubspecLock = lib.importJSON ./apps/desktop/pubspec.lock.json;

          strictDeps = true;
          __structuredAttrs = true;

          # Flutter drives CMake itself from linux/CMakeLists.txt; the generic
          # CMake configure hook would try to configure the app root.
          dontUseCmakeConfigure = true;

          # Under __structuredAttrs passAsFile leaves pubspecLockFilePath empty;
          # point it at the checked-in conversion of pubspec.lock instead.
          env.pubspecLockFilePath = "./pubspec.lock.json";

          nativeBuildInputs = with pkgs; [
            cargo
            rustc
            rustPlatform.cargoSetupHook
            clang
            cmake
            ninja
            pkg-config
            wrapGAppsHook3
            autoPatchelfHook
            copyDesktopItems
            makeWrapper
          ];

          buildInputs = with pkgs; [
            gtk3
            libepoxy
            libx11
            libxi
            glib
            gdk-pixbuf
            pango
            cairo
            harfbuzz
            fontconfig
            zlib
            sqlite
            libsysprof-capture
          ];

          cargoDeps = pkgs.rustPlatform.importCargoLock {
            lockFile = ./Cargo.lock;
          };
          # The Rust workspace root is the repository root above sourceRoot.
          cargoRoot = "../..";

          # libapp.so is a Dart AOT snapshot, not an ordinary shared library.
          dontStrip = true;

          # Flutter loads libkoncet_ffi.so by name at runtime; the wrapper adds
          # the bundle's lib directory so dlopen finds it.
          extraWrapProgramArgs = ''
            --prefix LD_LIBRARY_PATH : $out/app/koncet/lib
          '';

          # Dart native-asset hooks run with a sanitized environment, so the
          # inherited PKG_CONFIG_PATH is lost and cnativeapi cannot find GTK,
          # X11, or Xi. Provide a pkg-config shim that restores the search path.
          preBuild = ''
            pkgconfig_dir="$TMPDIR/koncet-pkgconfig"
            mkdir -p "$pkgconfig_dir"
            {
              printf '#!/bin/sh\n'
              printf 'export PKG_CONFIG_PATH=%s\n' "$PKG_CONFIG_PATH"
              printf 'exec %s "$@"\n' ${pkgs.pkg-config}/bin/pkg-config
            } > "$pkgconfig_dir/pkg-config"
            chmod +x "$pkgconfig_dir/pkg-config"
            export PATH="$pkgconfig_dir:$PATH"
          '';

          desktopItems = [
            (pkgs.makeDesktopItem {
              name = "koncet";
              desktopName = "KONCET";
              comment = "Offline infrastructure simulator";
              exec = "koncet %U";
              icon = "koncet";
              terminal = false;
              type = "Application";
              categories = [ "Development" "Education" ];
              startupWMClass = "dev.koncet.koncet";
            })
          ];

          postInstall = ''
            install -Dm644 ${./apps/desktop/packaging/koncet.png} \
              $out/share/icons/hicolor/256x256/apps/koncet.png
          '';

          meta = with lib; {
            description = "Offline infrastructure simulator (L1 — L3)";
            homepage = "https://github.com/rigid2dvoid/KONCET";
            license = licenses.gpl3Plus;
            platforms = [ "x86_64-linux" ];
            mainProgram = "koncet";
          };
        });

        default = self.packages.${system}.koncet;
      };

      apps.${system} = {
        koncet = {
          type = "app";
          program = "${self.packages.${system}.koncet}/bin/koncet";
        };
        default = self.apps.${system}.koncet;
      };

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
