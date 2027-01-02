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
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfreePredicate = package: nixpkgs.lib.getName package == "dlss-sdk";
        };
        llvm = pkgs.llvmPackages_22;

        blood-version = builtins.head (
          builtins.match ".*toolchain: \"([0-9.]+)\".*" (builtins.readFile ./workspace.blood)
        );

        # The release of Blood that the workspace pins; a new version needs a new hash.
        blood = pkgs.stdenvNoCC.mkDerivation {
          pname = "blood";
          version = blood-version;
          src = pkgs.fetchurl {
            url = "https://github.com/anomalyco/blood/releases/download/v${blood-version}/blood-${blood-version}-linux-x86_64.tar.gz";
            sha256 = "634709a5df3dcea0b6922ad6d48c426cfe92987f1457c4a13e678ab4915cf1ab";
          };
          sourceRoot = ".";
          nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          installPhase = "mkdir -p $out/libexec $out/bin; cp -r . $out/libexec/blood; ln -s $out/libexec/blood/blood $out/bin/";
          dontStrip = true;
        };

        # The standard headers, which the source of bgpu leaves out, from its release of the same version.
        wgpu-headers = pkgs.fetchurl {
          url = "https://github.com/Joseluk/bgpu/releases/download/bgpu-native-v0.1.6/bgpu-native-linux-x86_64.zip";
          sha256 = "ce0c9d350eb476587d30a33541d5cddfbc24b946337b5dc3b8d1d755179b916f";
        };

        # bgpu's library with the interface of wgpu-native, and with a package of ours that adds DLSS and shows the frames it generates.
        # It loads Vulkan at run time and looks only in its own library folders.
        wgpu-native = llvm.stdenv.mkDerivation {
          name = "wgpu-native-of-bgpu";
          src = pkgs.fetchFromGitHub {
            owner = "Joseluk";
            repo = "bgpu";
            rev = pkgs.lib.fileContents ./tools/gpu/bgpu.txt;
            hash = "sha256-WoBmmfP8bWZs2iaXBUfwwxy65vv3uftpAgR5iqjIsIM=";
          };
          nativeBuildInputs = [
            blood
            llvm.lld
            pkgs.unzip
          ];
          BLOOD_CC = "${llvm.stdenv.cc}/bin/clang";
          NIX_LDFLAGS = "-rpath ${pkgs.lib.makeLibraryPath [ pkgs.vulkan-loader ]}";
          postPatch = "bash ${./tools/gpu}/add .";
          buildPhase = ''
            HOME=$TMPDIR blood build bitey_native --emit cdylib --release -o libwgpu_native.so
          '';
          installPhase = ''
            install -Dm755 libwgpu_native.so -t $out/lib
            install -Dm644 LICENSE $out/lib/bgpu-LICENSE.txt
            install -Dm644 THIRD-PARTY-NOTICES.md $out/lib/bgpu-NOTICES.md
            unzip -qj ${wgpu-headers} include/webgpu/webgpu.h include/webgpu/wgpu.h -d headers
            install -Dm644 headers/*.h pkg/bgpu-native/bgpu_*.h ${./tools/gpu}/wgpu_bitey.h -t $out/include/webgpu
          '';
          dontPatchELF = true;
        };

        # NVIDIA's SDK for DLSS, which only `nix develop .#dlss` and `nix build .#dlss-sdk` download.
        # Using it means accepting its LICENSE.txt, and none of its files may be committed or published here.
        # Development builds of its libraries draw a watermark, so they stay out.
        dlss-sdk = pkgs.fetchgit {
          name = "dlss-sdk";
          url = "https://github.com/NVIDIA/DLSS.git";
          tag = "v310.9.16";
          sparseCheckout = [
            "/LICENSE.txt"
            "/include/"
            "/lib/Linux_x86_64/libnvsdk_ngx.a"
            "/lib/Linux_x86_64/rel/"
          ];
          nonConeMode = true;
          fetchSubmodules = false;
          hash = "sha256-QRaZW/QTMx4ItifbRYkCAUUsK1wrp7PXSdcAe47wlw4=";
          meta.license = pkgs.lib.licenses.unfree;
        };

        # The loader from that SDK as a library that our wgpu-native opens at run time, next to the release models.
        dlss =
          pkgs.runCommand "bitey-dlss"
            {
              nativeBuildInputs = [
                llvm.clang
                llvm.lld
              ];
            }
            ''
              bash ${./tools/libraries/dlss} ${dlss-sdk} $out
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

        shell = pkgs.mkShell.override { stdenv = llvm.stdenv; } {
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
            pkgs.uv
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
                ./workspace.blood
                ./tools/shared
                ./tools/game
                ./tools/gpu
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
      in
      {
        packages = {
          inherit
            blood
            wgpu-native
            dlss-sdk
            dlss
            ;
        };

        # NGX looks for the driver's own libraries by name, and NixOS keeps them in a folder that nothing searches.
        devShells.dlss = shell.overrideAttrs {
          DLSS_SDK = dlss-sdk;
          BITEY_DLSS = dlss;
          shellHook = ''
            export LD_LIBRARY_PATH=/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
          '';
        };

        devShells.default = shell;

        formatter = format;

        apps.format = {
          type = "app";
          program = "${format}/bin/format";
          meta.description = "Format the Nix, Markdown, JSON, and just files";
        };
      }
    );
}
