{
  description = "agent-client-protocol: the Agent Client Protocol in Haskell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Take everything from the same package set, so HLS is built against the
      # same GHC that cabal uses. A mismatch makes HLS refuse to load.
      hsFor = pkgs: pkgs.haskellPackages;

      # agent-client-protocol.nix comes from `cabal2nix . > agent-client-protocol.nix`.
      # Rerun it when agent-client-protocol.cabal changes.
      # callCabal2nix would be import-from-derivation, which breaks
      # `nix flake show` and editors that evaluate the flake.
      packageFor = pkgs: (hsFor pkgs).callPackage ./agent-client-protocol.nix { };
    in
    {
      packages = forAllSystems (pkgs: {
        default = packageFor pkgs;
      });

      # Builds the library and runs the test suite.
      checks = forAllSystems (pkgs: {
        tests = packageFor pkgs;
      });

      devShells = forAllSystems (pkgs:
        let hs = hsFor pkgs;
        in
        {
          # shellFor gives a GHC that already has the dependencies (the test
          # libraries too), so cabal builds without fetching from Hackage.
          default = hs.shellFor {
            packages = _: [ (packageFor pkgs) ];
            nativeBuildInputs = [
              hs.cabal-install
              hs.cabal2nix
              hs.haskell-language-server
              hs.fourmolu
              hs.hlint
            ];
          };
        });
    };
}
