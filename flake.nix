{
  description = "Arke, a file manager that never freezes (from its release tarballs)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # Written by update-nix.sh after each release: per channel, its version, tag and hashes.
      sources = builtins.fromJSON (builtins.readFile ./nix/sources.json);
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      channel = pkgs: name: pkgs.callPackage ./nix/package.nix { source = sources.${name}; };
    in
    {
      packages = forAll (
        pkgs:
        nixpkgs.lib.filterAttrs (_: v: v != null) {
          # Stable once it has Arke for Linux; the release candidates until then.
          arke = channel pkgs (if sources.stable != null then "stable" else "rc");
          arke-rc = if sources.rc != null then channel pkgs "rc" else null;
        }
        // {
          default = self.packages.${pkgs.stdenv.hostPlatform.system}.arke;
        }
      );

      # programs.arke.enable, and programs.arke.searchService for whole-computer search that
      # stays current (Arke's own button can't install the service on NixOS).
      nixosModules.default = import ./nix/module.nix self;
      nixosModules.arke = self.nixosModules.default;
    };
}
