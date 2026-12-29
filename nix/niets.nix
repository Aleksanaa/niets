{
  lib,
  pkgs,
  applyPatches,
  nix-src,
  iets-lib,
  patches ? [ ],
}:
let
  patchedNixSrc = applyPatches {
    name = "nix-niets-src";
    src = nix-src;
    inherit patches;
  };

  basePackageSets =
    (import "${patchedNixSrc}/packaging/scopes.nix" {
      officialRelease = true;
      inherit lib;
      src = patchedNixSrc;
    }).packageSetsFor
      {
        inherit pkgs;
      };

  nixComponents = basePackageSets.nixComponents.overrideScope (
    final: prev: {
      # Upstream Nix 2.36.x's packaging/dependencies.nix pins pkgs.boost189, which
      # was removed from nixpkgs.
      boost = pkgs.nixDependencies.boost;
      nix-expr = prev.nix-expr.overrideAttrs (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [ iets-lib ];
        mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Diets=enabled" ];
      });
    }
  );

  niets = nixComponents.nix-everything.overrideAttrs (old: {
    # Skip running the full upstream functional test suite during package build;
    # expose the checked derivation separately if needed.
    doCheck = false;
    meta = (old.meta or { }) // {
      description = "Nix ${old.version} with embedded iets ${iets-lib.version} evaluator";
    };
  });
in
{
  inherit
    niets
    nixComponents
    iets-lib
    ;
  nix-cli = nixComponents.nix-cli;
  niets-checked = nixComponents.nix-everything;
}
