{
  description = "agent-client-protocol: the Agent Client Protocol in Haskell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" "x86_64-darwin" "aarch64-linux" "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Take everything from the same package set, so HLS is built against the
      # same GHC that cabal uses. A mismatch makes HLS refuse to load.
      hsFor = pkgs: pkgs.haskellPackages;
    in
    {
      packages = forAllSystems (pkgs: {
        default = (hsFor pkgs).callCabal2nix "agent-client-protocol" ./. { };
      });

      devShells = forAllSystems (pkgs:
        let hs = hsFor pkgs;
        in
        {
          # shellFor gives a GHC that already has the dependencies, so cabal
          # builds without fetching from Hackage.
          default = hs.shellFor {
            packages = _: [ self.packages.${pkgs.stdenv.hostPlatform.system}.default ];
            nativeBuildInputs = [
              hs.cabal-install
              hs.haskell-language-server
              hs.fourmolu
              hs.hlint
            ];
          };
        });
    };
}
