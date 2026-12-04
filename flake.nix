{
  description = "A Nix-flake-based Bun development environment";

  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1"; # unstable Nixpkgs
    treefmt-nix.url = "github:numtide/treefmt-nix";
    # repo-hooks keeps its own nixpkgs so its hk matches the build on ryoppippi.cachix.org.
    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";
  };

  outputs =
    { self, ... }@inputs:

    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSupportedSystem =
        f:
        inputs.nixpkgs.lib.genAttrs supportedSystems (
          system:
          f rec {
            inherit system;
            pkgs = import inputs.nixpkgs { inherit system; };
            treefmt =
              (inputs.treefmt-nix.lib.evalModule pkgs {
                projectRootFile = "flake.nix";
                programs.nixfmt.enable = true;
                programs.biome.enable = true;
              }).config.build.wrapper;
            repo-hooks = inputs.repo-hooks.lib.mkRepoHooks {
              inherit pkgs;
              # Registering config-based hooks needs Git 2.54+, newer than the git in this flake's nixpkgs.
              git = inputs.repo-hooks.inputs.nixpkgs.legacyPackages.${system}.git;
              hk = inputs.repo-hooks.packages.${system}.hk;
              schema = "${inputs.repo-hooks.inputs.hk}/pkl/Config.pkl";
              checkSrc = ./.;
              settings.hooks.pre-commit = {
                fix = true;
                stash = "git";
                steps.treefmt = {
                  glob = "**/*";
                  check = "${pkgs.lib.getExe treefmt} --fail-on-change --no-cache {{files}}";
                  fix = "${pkgs.lib.getExe treefmt} {{files}}";
                };
              };
            };
          }
        );
    in
    {
      formatter = forEachSupportedSystem ({ treefmt, ... }: treefmt);

      checks = forEachSupportedSystem (
        { repo-hooks, ... }:
        {
          repo-hooks = repo-hooks.check;
        }
      );

      devShells = forEachSupportedSystem (
        { pkgs, repo-hooks, ... }:
        {
          default = pkgs.mkShellNoCC {
            packages = [
              pkgs.bun
              repo-hooks.runner
            ];
            inherit (repo-hooks) shellHook;
          };
        }
      );
    };
}
