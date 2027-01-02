{
  description = "Sangulum Build development shell for change analysis, build planning and testing in Blood";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/c4761e97a7a1219b83355ea42658cecc5f6d9b40";
    sangulum-engine = {
      url = "github:timfewi/sangulum.engine/7214cb32f0c319319dd31c8f5b7d5455c6a6830b";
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

      # The published binaries for each system. Build and the Engine use the same Blood release.
      releases = {
        x86_64-linux = {
          arch = "x86_64";
          blood = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
          biomeArch = "x64";
          biome = "sha256-0o8cRnZVseHdCpDjRZ1vlUxQqen0Y4OAQv2C3bLe5AA=";
        };
        aarch64-linux = {
          arch = "arm64";
          blood = "sha256-23VckSod5UFSuhy3vrzAz3JmNWQW308p5lDfO66Wo4c=";
          biomeArch = "arm64";
          biome = "sha256-L6joUECIdM3AEwL0nVlRJzvgdlIeTV4IcqyNRVv5xwM=";
        };
      };

      # Blood takes the newest versioned linker that it finds, also one of the host in /usr/bin. Clang from
      # Nix cannot use that one, so the matching version stands beside Blood, wherever Blood is on PATH.
      mkBlood =
        pkgs: release:
        pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
          pname = "blood";
          version = "0.0.30";
          src = pkgs.fetchurl {
            url = "https://github.com/anomalyco/blood/releases/download/v${finalAttrs.version}/blood-${finalAttrs.version}-linux-${release.arch}.tar.gz";
            hash = release.blood;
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
            ln -s "${pkgs.lld}/bin/ld.lld" "$out/bin/ld.lld-${pkgs.lib.versions.major pkgs.lld.version}"
          '';
          postFixup = ''
            autoPatchelf "$out/libexec/blood/blood"
          '';
        });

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
          blood = mkBlood pkgs release;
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
            HOME=$TMPDIR blood --frozen build -o sangulum-engine
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 sangulum-engine "$out/bin/sangulum-engine"
            install -Dm644 -t "$out/share/licenses/sangulum-engine" LICENSE
            runHook postInstall
          '';
          meta.mainProgram = "sangulum-engine";
        };

      # What `verify` needs for each language, see docs/cli.md. The installed program and the development shell use the same.
      mkToolchains =
        pkgs: release:
        let
          # Go's linker probes CC by its first word alone. Present the same
          # compiler to feature probes, C compilation and the final link.
          cachedCC = pkgs.writeShellScriptBin "sangulum-cc" ''
            exec ${pkgs.ccache}/bin/ccache "$SANGULUM_CC" "$@"
          '';
          cachedCXX = pkgs.writeShellScriptBin "sangulum-cxx" ''
            exec ${pkgs.ccache}/bin/ccache "$SANGULUM_CXX" "$@"
          '';
        in
        {
          BLOOD_CC = "${pkgs.clang}/bin/clang";
          SANGULUM_NIX_V1_PATH = pkgs.lib.makeBinPath [
            pkgs.nixVersions.latest
            pkgs.coreutils
            pkgs.git
          ];
          SANGULUM_GO_V1_PATH = pkgs.lib.makeBinPath [
            pkgs.go
            pkgs.coreutils
          ];
          SANGULUM_JAVA_V1_PATH = pkgs.lib.makeBinPath [
            pkgs.jdk25_headless
          ];
          SANGULUM_RUST_V1_PATH = pkgs.lib.makeBinPath [
            pkgs.cargo
            pkgs.rustc
            pkgs.findutils
            pkgs.gnugrep
            pkgs.gnused
          ];
          SANGULUM_C_V1_PATH = pkgs.lib.makeBinPath [
            cachedCC
            cachedCXX
            pkgs.clang
            pkgs.bash
            pkgs.coreutils
            pkgs.gnutar
            pkgs.util-linux
          ];
          SANGULUM_CC = "${pkgs.clang}/bin/clang";
          SANGULUM_CXX = "${pkgs.clang}/bin/clang++";
          SANGULUM_SQLITE3_INCLUDE = "${pkgs.sqlite.dev}/include";
          SANGULUM_SQLITE3_LIB = "${pkgs.lib.getLib pkgs.sqlite}/lib";
          SANGULUM_BLOOD_V1_PATH = pkgs.lib.makeBinPath [
            (mkBlood pkgs release)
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

      # All programs in one directory, where they find each other. They take the tools from their environment.
      mkPrograms =
        pkgs: release:
        let
          blood = mkBlood pkgs release;
          engine = mkEngine pkgs release;
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "sangulum-programs";
          version = builtins.head (
            builtins.match ''.*VERSION: str = "([0-9.]+)".*'' (builtins.readFile ./src/cli/help.blood)
          );
          src = pkgs.lib.fileset.toSource {
            root = ./.;
            fileset = pkgs.lib.fileset.unions [
              ./package.blood
              ./package.lock
              ./src
              ./LICENSE
              ./NOTICE
            ];
          };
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
            export HOME=$TMPDIR
            blood --frozen build sangulum_build.main -o sangulum
            blood --frozen build sangulum_build.lang.main -o sangulum-lang
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            install -Dm755 -t "$out/bin" sangulum sangulum-lang ${pkgs.lib.getExe engine}
            install -Dm644 -t "$out/share/licenses/sangulum-build" LICENSE NOTICE
            cp -r ${engine}/share/licenses/sangulum-engine "$out/share/licenses/"
            runHook postInstall
          '';
          meta.mainProgram = "sangulum";
        };

      # The programs with every tool that they need. Each variable is a default that the caller can replace.
      mkSangulum =
        pkgs: release:
        let
          programs = mkPrograms pkgs release;
          toolchains = mkToolchains pkgs release;
          defaults = pkgs.lib.mapAttrsToList (
            name: value: "--set-default ${name} ${pkgs.lib.escapeShellArg value}"
          ) toolchains;
          # The Engine needs the GNU versions of these, so others on PATH, such as those of BusyBox, must not come first.
          gnu = pkgs.lib.makeBinPath [
            pkgs.gnutar
            pkgs.coreutils
            pkgs.findutils
          ];
          # It takes Git and the tools of its recipe for Blood from PATH as well.
          tools = "${toolchains.SANGULUM_BLOOD_V1_PATH}:${pkgs.lib.makeBinPath [ pkgs.bubblewrap ]}";
        in
        pkgs.runCommand "sangulum-${programs.version}"
          {
            nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
            meta.mainProgram = "sangulum";
          }
          ''
            for program in sangulum sangulum-engine; do
              makeWrapper "${programs}/bin/$program" "$out/bin/$program" \
                --prefix PATH : ${gnu} --suffix PATH : ${tools} ${toString defaults}
            done
            ln -s ${programs}/bin/sangulum-lang "$out/bin/"
            ln -s ${programs}/share "$out/share"
          '';

      mkShell =
        pkgs: release: proof:
        let
          blood = mkBlood pkgs release;
          engine = mkEngine pkgs release;
        in
        pkgs.mkShell (
          mkToolchains pkgs release
          // {
            packages = [
              blood
              engine
              pkgs.clang
              pkgs.bashInteractive
              pkgs.coreutils
              pkgs.git
              pkgs.go
              pkgs.cargo
              pkgs.rustc
              pkgs.jdk25_headless
              pkgs.ccache
              pkgs.nixVersions.latest
              pkgs.just
              pkgs.python3
              pkgs.check-jsonschema
              pkgs.jq
              pkgs.gnutar
              pkgs.findutils
              pkgs.diffutils
              (mkBiome pkgs release)
            ]
            ++ pkgs.lib.optional proof pkgs.lean4;
            BLOOD_STD_STORE = "${blood}/libexec/blood/std-store";
            BLOOD_TOOLCHAIN_AUTO = "0";
            # Not only on PATH, so that an Engine beside a program that is under test cannot replace it.
            SANGULUM_ENGINE = pkgs.lib.getExe engine;
            SANGULUM_TEST_RUST_VENDOR = pkgs.runCommand "rust-test-vendor" { } ''
              mkdir -p "$out/original" "$out/changed"
              ln -s ${./fixtures/crates/vendor/greeting} "$out/original/greeting"
              cp -rL "$out/original/greeting" "$out/changed/greeting"
              chmod -R u+w "$out/changed"
              substituteInPlace "$out/changed/greeting/src/lib.rs" --replace-fail 'Hello,' 'Welcome,'
            '';
            shellHook = ''
              export PATH="$PWD/build:$PATH"
            '';
          }
        );
    in
    {
      packages = forAllSystems (
        pkgs: release: {
          default = mkSangulum pkgs release;
          programs = mkPrograms pkgs release;
          engine = mkEngine pkgs release;
        }
      );

      devShells = forAllSystems (
        pkgs: release: {
          default = mkShell pkgs release false;
          proof = mkShell pkgs release true;
        }
      );

      formatter = forAllSystems (pkgs: _: pkgs.nixfmt-tree);
    };
}
