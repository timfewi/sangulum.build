{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c4761e97a7a1219b83355ea42658cecc5f6d9b40";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      message = pkgs.writeText "message" (builtins.readFile ./message.txt);
    in
    {
      packages.${system}.default = message;
      checks.${system}.greeting = pkgs.runCommand "check-greeting" { } ''
        grep -Fxq 'Hello, Sangulum!' ${message}
        touch "$out"
      '';
    };
}
