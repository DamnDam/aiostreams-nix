{
  description = "Nix flake for the AIOStreams desktop app: the AIOStreams addon in a native window, playing through mpv";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    {
      nixpkgs,
      ...
    }:
    let
      versionData = builtins.fromJSON (builtins.readFile ./pkgs/aiostreams/version.json);
      # The flake covers exactly the systems the updater has pinned AppImage
      # hashes for.
      supportedSystems = builtins.attrNames versionData.hashes;
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          aiostreams = pkgs.callPackage ./pkgs/aiostreams { };
        in
        {
          default = aiostreams;
          inherit aiostreams;
        }
      );

      apps = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          aiostreams = pkgs.callPackage ./pkgs/aiostreams { };
        in
        {
          default = {
            type = "app";
            program = "${aiostreams}/bin/aiostreams";
            meta.description = "Run AIOStreams";
          };
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              jq
              nixfmt
              shellcheck
            ];
          };
        }
      );

      overlays.default = final: _prev: {
        aiostreams = final.callPackage ./pkgs/aiostreams { };
      };
    };
}
