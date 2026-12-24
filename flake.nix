{
  description = "Bitey development environment.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      nixpkgs,
      flake-utils,
      ...
    }:
    flake-utils.lib.eachSystem [ "x86_64-linux" ] (
      system:
      let
        pkgs = import nixpkgs { inherit system; };
        llvm = pkgs.llvmPackages_22;

        # The version that the bindings and the shipped libraries are made for.
        wgpu-version = pkgs.lib.fileContents ./tools/libraries/wgpu.txt;
        wgpu-major = pkgs.lib.versions.major wgpu-version;

        # wgpu-native with files of ours, which add ray tracing, mesh shaders, shaders in SPIR-V, color spaces for windows, and pipelines built on threads.
        wgpu-extended = pkgs.wgpu-native.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            vendored=$cargoDepsCopy/source-registry-0
            bash ${./tools/wgpu}/patch . "$(echo "$vendored"/wgpu-core-${wgpu-major}.*)" "$(echo "$vendored"/wgpu-hal-${wgpu-major}.*)"
          '';
          postInstall = (old.postInstall or "") + ''
            install -Dm644 ./ffi/wgpu_bitey.h -t $dev/include/webgpu
          '';
        });

        # wgpu-native loads Vulkan at run time and looks only in its own library folders.
        wgpu-native =
          pkgs.runCommand "wgpu-native-with-vulkan" { nativeBuildInputs = [ pkgs.patchelf ]; }
            ''
              cp -r --no-preserve=mode ${pkgs.lib.getLib wgpu-extended} $out
              cp -r --no-preserve=mode ${pkgs.lib.getDev wgpu-extended}/include $out/
              patchelf --add-rpath ${pkgs.lib.makeLibraryPath [ pkgs.vulkan-loader ]} $out/lib/libwgpu_native.so
            '';

        # SDL3 loads the window, audio, and gamepad libraries it needs by itself.
        libraries = [
          pkgs.sdl3
          wgpu-native
        ];

        # Formats the files Git tracks, and new ones it doesn't ignore; Blood has no formatter yet.
        format = pkgs.writeShellApplication {
          name = "format";
          runtimeInputs = [
            pkgs.gitMinimal
            pkgs.just
            pkgs.nixfmt
            pkgs.oxfmt
          ];
          text = ''
            cd "$(git rev-parse --show-toplevel)"
            files() { git ls-files -z --cached --others --exclude-standard --deduplicate -- "$@"; }
            files '*.nix' | xargs -0r nixfmt
            files '*.md' '*.json' | xargs -0r oxfmt
            just --fmt --unstable
          '';
        };
      in
      {
        packages.wgpu-native = wgpu-native;

        devShells.default = pkgs.mkShell.override { stdenv = llvm.stdenv; } {
          name = "bitey-dev";

          packages = [
            llvm.lld
            format
            pkgs._7zz
            pkgs.gitleaks
            pkgs.glslang
            pkgs.just
            pkgs.patchelf
            pkgs.pkg-config
            pkgs.python3
            pkgs.vulkan-tools
            pkgs.vulkan-validation-layers
          ]
          ++ libraries;

          # Blood finds no C headers when it picks up the wrapped Clang from PATH; a full path works.
          BLOOD_CC = "${llvm.stdenv.cc}/bin/clang";

          # Every binary carries the library folders, so it runs the same way inside and outside this shell.
          NIX_LDFLAGS = "-rpath ${pkgs.lib.makeLibraryPath libraries}";

          VK_LAYER_PATH = "${pkgs.vulkan-validation-layers}/share/vulkan/explicit_layer.d";

          # The scripts that a game uses for live editing, pages, and shipping.
          BITEY_TOOLS = "${
            pkgs.lib.fileset.toSource {
              root = ./.;
              fileset = pkgs.lib.fileset.unions [
                ./tools/shared
                ./tools/game
                ./tools/libraries
                ./tools/ship
                ./tools/web
                ./pkg/web
                ./pkg/host
                (pkgs.lib.fileset.fileFilter (file: file.name == "package.blood") ./pkg)
              ];
            }
          }/tools";

          # The software driver for picture tests; `just software` selects it.
          BITEY_SOFTWARE_VULKAN = "${pkgs.mesa}/share/vulkan/icd.d/lvp_icd.x86_64.json";
        };

        formatter = format;

        apps.format = {
          type = "app";
          program = "${format}/bin/format";
          meta.description = "Format the Nix, Markdown, JSON, and just files";
        };
      }
    );
}
