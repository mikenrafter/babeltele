{
  description = "BabelTele context compression CLI and NixOS integration";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forEachSystem = nixpkgs.lib.genAttrs systems;
    in {
      nixosModules.default = import ./nix/module.nix;

      packages = forEachSystem (system:
        let
          pkgs = import nixpkgs { inherit system; };
          evaluated = nixpkgs.lib.nixosSystem {
            inherit system;
            modules = [
              self.nixosModules.default
              { v0id.babeltele.enable = true; }
            ];
          };
          babeltele = nixpkgs.lib.findFirst
            (pkg: nixpkgs.lib.hasPrefix "babeltele" (pkg.name or ""))
            (throw "BabelTele package was not found in the module")
            evaluated.config.environment.systemPackages;
        in {
          default = babeltele;
        });
    };
}
