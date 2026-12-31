{
  description = "Sangulum Build development shell for change analysis, build planning and testing in Blood";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/c4761e97a7a1219b83355ea42658cecc5f6d9b40";
    sangulum-engine = {
      url = "github:timfewi/sangulum.engine/5b3a1c8dd42a226b630e325b92e9c785b19dc81c";
      flake = false;
    };
  };

  outputs =
    { nixpkgs, sangulum-engine, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system} releases.${system});

      # The published binaries for each system. The Engine pins a Blood release of its own.
      releases = {
        x86_64-linux = {
          arch = "x86_64";
          blood = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
          engineBlood = "sha256-DF6Qh37aKhdFANvgLzezWwxedxp+YJGbPrQstRf9foQ=";
          biomeArch = "x64";
          biome = "sha256-0o8cRnZVseHdCpDjRZ1vlUxQqen0Y4OAQv2C3bLe5AA=";
        };
        aarch64-linux = {
          arch = "arm64";
          blood = "sha256-Xft1E8lRuAaqMsr2wr/t79B+UJVxY0Yk9fJwYq0hmHA=";
          engineBlood = "sha256-aKDdCfQ4buijnEEghX4BX8lK+hgwypg0G7eg+ylLIkk=";
          biomeArch = "arm64";
          biome = "sha256-L6joUECIdM3AEwL0nVlRJzvgdlIeTV4IcqyNRVv5xwM=";
        };
      };

      mkBlood =
        pkgs: release: version: hash:
        pkgs.stdenvNoCC.mkDerivation {
          pname = "blood";
          inherit version;
          src = pkgs.fetchurl {
            url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-linux-${release.arch}.tar.gz";
            inherit hash;
          };
          sourceRoot = ".";
          nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          buildInputs = [ pkgs.stdenv.cc.cc.lib ];
          dontStrip = true;
          dontAutoPatchelf = true;
          installPhase = ''
            mkdir -p "$out/bin" "$out/libexec/blood"
            cp -r blood std-store share LICENSE THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt "$out/libexec/blood/"
            ln -s "$out/libexec/blood/blood" "$out/bin/blood"
          '';
          postFixup = ''
            autoPatchelf "$out/libexec/blood/blood"
          '';
        };

      mkBiome =
        pkgs: release:
        pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
          pname = "biome";
          version = "2.6.12";
          src = pkgs.fetchurl {
            url = "https://github.com/biomejs/biome/releases/download/%40biomejs/biome%40${finalAttrs.version}/biome-linux-${release.biomeArch}";
            hash = release.biome;
          };
          dontUnpack = true;
          nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          buildInputs = [ pkgs.stdenv.cc.cc.lib ];
          installPhase = ''install -Dm755 "$src" "$out/bin/biome"'';
        });

      mkEngine =
        pkgs: release:
        let
          blood = mkBlood pkgs release "0.0.25" release.engineBlood;
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "sangulum-engine";
          version = builtins.substring 0 7 sangulum-engine.rev;
          src = sangulum-engine;
          nativeBuildInputs = [
            blood
            pkgs.clang
          ];
          env = {
            BLOOD_CC = "${pkgs.clang}/bin/clang";
            BLOOD_STD_STORE = "${blood}/libexec/blood/std-store";
            BLOOD_TOOLCHAIN_AUTO = "0";
          };
          buildPhase = ''
            runHook preBuild
            HOME=$TMPDIR blood --frozen build -o sangulum
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 sangulum "$out/bin/sangulum"
            runHook postInstall
          '';
          meta.mainProgram = "sangulum";
        };

      # Blood takes the newest versioned linker that it finds, also one of the host in /usr/bin. Clang from
      # Nix cannot use that one, so the matching version has to come first.
      mkLinker =
        pkgs:
        pkgs.runCommand "lld-versioned-${pkgs.lld.version}" { } ''
          mkdir -p "$out/bin"
          ln -s "${pkgs.lld}/bin/ld.lld" "$out/bin/ld.lld-${pkgs.lib.versions.major pkgs.lld.version}"
        '';

      mkShell =
        pkgs: release: proof:
        let
          blood = mkBlood pkgs release "0.0.26" release.blood;
          linker = mkLinker pkgs;
          # Go's linker probes CC by its first word alone. Present the same
          # compiler to feature probes, C compilation and the final link.
          cachedCC = pkgs.writeShellScriptBin "sangulum-cc" ''
            exec ${pkgs.ccache}/bin/ccache "$SANGULUM_CC" "$@"
          '';
          cachedCXX = pkgs.writeShellScriptBin "sangulum-cxx" ''
            exec ${pkgs.ccache}/bin/ccache "$SANGULUM_CXX" "$@"
          '';
        in
        pkgs.mkShell {
          packages = [
            blood
            linker
            pkgs.clang
            pkgs.bashInteractive
            pkgs.coreutils
            pkgs.git
            pkgs.go
            pkgs.ccache
            pkgs.nixVersions.latest
            pkgs.just
            pkgs.python3
            pkgs.gnutar
            pkgs.findutils
            pkgs.diffutils
            (mkBiome pkgs release)
          ]
          ++ pkgs.lib.optional proof pkgs.lean4;
          BLOOD_CC = "${pkgs.clang}/bin/clang";
          BLOOD_STD_STORE = "${blood}/libexec/blood/std-store";
          BLOOD_TOOLCHAIN_AUTO = "0";
          # The Engine has the same executable name. Only Build belongs on PATH.
          SANGULUM_ENGINE = pkgs.lib.getExe (mkEngine pkgs release);
          shellHook = ''
            export PATH="$PWD/build:$PATH"
          '';
          SANGULUM_GO_V1_PATH = pkgs.lib.makeBinPath [
            pkgs.go
            pkgs.coreutils
          ];
          SANGULUM_C_V1_PATH = pkgs.lib.makeBinPath [
            cachedCC
            cachedCXX
            pkgs.clang
            pkgs.bash
            pkgs.coreutils
            pkgs.util-linux
          ];
          SANGULUM_CC = "${pkgs.clang}/bin/clang";
          SANGULUM_CXX = "${pkgs.clang}/bin/clang++";
          SANGULUM_SQLITE3_INCLUDE = "${pkgs.sqlite.dev}/include";
          SANGULUM_SQLITE3_LIB = "${pkgs.lib.getLib pkgs.sqlite}/lib";
          SANGULUM_BLOOD_V1_PATH = pkgs.lib.makeBinPath [
            blood
            linker
            pkgs.clang
            pkgs.bash
            pkgs.coreutils
            pkgs.findutils
            pkgs.git
            pkgs.gnugrep
            pkgs.gnused
            pkgs.gawk
            pkgs.gnutar
          ];
        };
    in
    {
      packages = forAllSystems (pkgs: release: { engine = mkEngine pkgs release; });

      devShells = forAllSystems (
        pkgs: release: {
          default = mkShell pkgs release false;
          proof = mkShell pkgs release true;
        }
      );

      formatter = forAllSystems (pkgs: _: pkgs.nixfmt-tree);
    };
}
