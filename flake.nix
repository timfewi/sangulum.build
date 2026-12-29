{
  description = "Sangulum Build development shell for change analysis, build planning and testing in Blood";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c4761e97a7a1219b83355ea42658cecc5f6d9b40";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          version = "0.0.26";
          release =
            {
              x86_64-linux = {
                arch = "x86_64";
                biomeArch = "x64";
                biomeHash = "sha256-0o8cRnZVseHdCpDjRZ1vlUxQqen0Y4OAQv2C3bLe5AA=";
                hash = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
              };
              aarch64-linux = {
                arch = "arm64";
                biomeArch = "arm64";
                biomeHash = "sha256-L6joUECIdM3AEwL0nVlRJzvgdlIeTV4IcqyNRVv5xwM=";
                hash = "sha256-Xft1E8lRuAaqMsr2wr/t79B+UJVxY0Yk9fJwYq0hmHA=";
              };
            }
            .${system} or (throw "No Blood ${version} release configured for ${system}");
          biome = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
            pname = "biome";
            version = "2.6.12";
            src = pkgs.fetchurl {
              url = "https://github.com/biomejs/biome/releases/download/%40biomejs/biome%40${finalAttrs.version}/biome-linux-${release.biomeArch}";
              hash = release.biomeHash;
            };
            dontUnpack = true;
            nativeBuildInputs = [ pkgs.autoPatchelfHook ];
            buildInputs = [ pkgs.stdenv.cc.cc.lib ];
            installPhase = ''install -Dm755 "$src" "$out/bin/biome"'';
          });
          blood = pkgs.stdenvNoCC.mkDerivation {
            pname = "blood";
            inherit version;
            src = pkgs.fetchurl {
              url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-linux-${release.arch}.tar.gz";
              inherit (release) hash;
            };
            sourceRoot = ".";
            nativeBuildInputs = [ pkgs.autoPatchelfHook ];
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
        in
        {
          default = pkgs.mkShell {
            packages = [
              blood
              pkgs.clang
              pkgs.bashInteractive
              pkgs.coreutils
              pkgs.git
              pkgs.nixVersions.latest
              pkgs.just
              pkgs.python3
              pkgs.gnutar
              pkgs.findutils
              pkgs.diffutils
              biome
            ];
            BLOOD_CC = "${pkgs.clang}/bin/clang";
            BLOOD_STD_STORE = "${blood}/libexec/blood/std-store";
            BLOOD_TOOLCHAIN_AUTO = "0";
            SANGULUM_BLOOD_V1_PATH = pkgs.lib.makeBinPath [
              blood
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
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
