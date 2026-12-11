{
  description = "orchard - one JSON-first CLI for Reminders, Calendar, Contacts and Notes on macOS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  nixConfig = {
    extra-substituters = [ "https://oschrenk.cachix.org" ];
    extra-trusted-public-keys = [
      "oschrenk.cachix.org-1:3JOMfkq2vFiLw4UsCVwzu8kWFBkuS/3DD5AojcO9pks="
    ];
  };

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      systems = [ "aarch64-darwin" ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      version = lib.head (
        lib.match ''.*let version = "([^"]+)".*'' (lib.readFile ./Sources/orchard/Version.swift)
      );
    in
    {
      packages = forAllSystems (pkgs: rec {
        orchard = pkgs.swiftPackages.stdenv.mkDerivation {
          pname = "orchard";
          inherit version;
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              ./Package.swift
              ./Sources
              ./Tests
            ];
          };

          nativeBuildInputs = with pkgs.swiftPackages; [
            swift
            swiftpm
          ];

          doCheck = true;

          installPhase = ''
            runHook preInstall
            install -Dm755 "$(swiftpmBinPath)/orchard" $out/bin/orchard
            runHook postInstall
          '';

          meta = {
            description = "One JSON-first CLI for the Apple personal data apps on macOS";
            homepage = "https://github.com/oschrenk/orchard";
            mainProgram = "orchard";
            platforms = systems;
          };
        };
        default = orchard;
      });

      checks = forAllSystems (pkgs: {
        orchard = self.packages.${pkgs.stdenv.hostPlatform.system}.orchard;
      });

      devShells = forAllSystems (pkgs: {
        default = (pkgs.mkShell.override { stdenv = pkgs.swiftPackages.stdenv; }) {
          packages = with pkgs; [
            swiftPackages.swift
            swiftPackages.swiftpm
            swiftformat
            swiftlint
            go-task
            jq
          ];
          # swiftlint loads sourcekitd from Xcode unless dyld finds it here.
          DYLD_FRAMEWORK_PATH = "${pkgs.swiftPackages.swift}/lib";
        };
      });
    };
}
