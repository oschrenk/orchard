{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-darwin;
      version = builtins.head (
        builtins.match ''.*let version = "([^"]+)".*'' (builtins.readFile ./Sources/orchard/Version.swift)
      );
    in
    {
      packages.aarch64-darwin.default = pkgs.swiftPackages.stdenv.mkDerivation {
        pname = "orchard";
        inherit version;
        src = ./.;
        nativeBuildInputs = [
          pkgs.swiftPackages.swift
          pkgs.swiftPackages.swiftpm
          pkgs.pkg-config
        ];
        buildInputs = [ pkgs.sqlite ];
        doCheck = true;
        installPhase = ''
          install -Dm755 "$(swiftpmBinPath)/orchard" $out/bin/orchard
        '';
        meta.mainProgram = "orchard";
      };

      checks.aarch64-darwin.default = self.packages.aarch64-darwin.default;

      devShells.aarch64-darwin.default = (pkgs.mkShell.override { stdenv = pkgs.swiftPackages.stdenv; }) {
        packages = [
          pkgs.swiftPackages.swift
          pkgs.swiftPackages.swiftpm
          pkgs.swiftformat
          pkgs.swiftlint
          pkgs.go-task
          pkgs.pkg-config
          pkgs.sqlite
        ];
        # swiftlint loads sourcekitd from Xcode unless dyld finds it here.
        DYLD_FRAMEWORK_PATH = "${pkgs.swiftPackages.swift}/lib";
      };
    };
}
