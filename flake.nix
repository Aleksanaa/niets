{
  description = "Niets: Nix 2.36.0 with embedded iets 0.4.1 Rust evaluator";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    crane.url = "github:ipetkov/crane";
    nix-src = {
      url = "github:NixOS/nix/2.36.0";
      flake = false;
    };
    iets-src = {
      url = "github:numtide/iets/v0.4.1";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      crane,
      nix-src,
      iets-src,
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      ietsPatches = [
        ./patches/iets/0001-build-as-staticlib.patch
        ./patches/iets/0002-instantiate-for-build.patch
        ./patches/iets/0003-c-ffi-and-direct-value-sink.patch
      ];

      nixPatches = [
        ./patches/nix/0001-libexpr-embed-iets.patch
        ./patches/nix/0002-libcmd-installable-flake-iets.patch
        ./patches/nix/0003-cli-version-branding.patch
      ];

      mkNiets =
        pkgs:
        let
          craneLib = crane.mkLib pkgs;
          iets-lib = pkgs.callPackage ./nix/iets-lib.nix {
            inherit craneLib iets-src;
            patches = ietsPatches;
          };
        in
        pkgs.callPackage ./nix/niets.nix {
          inherit nix-src iets-lib;
          patches = nixPatches;
        };

      forAllSystems = lib.genAttrs systems;
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          built = mkNiets pkgs;
        in
        {
          default = built.niets;
          inherit (built)
            niets
            nix-cli
            iets-lib
            niets-checked
            ;
        }
      );

      overlays =
        let
          packageSetNames = [
            "colmena"
            "nil"
            "nix-direnv"
            "nix-du"
            "nix-eval-jobs"
            "nix-fast-build"
            "nix-init"
            "nix-serve-ng"
            "nix-update"
            "nixos-anywhere"
            "nixos-rebuild-ng"
            "nixpkgs-review"
            "nixpkgs-reviewFull"
            "nurl"
          ];

          default =
            final: prev:
            let
              built = mkNiets final;
              niets = built.niets;
              nietsPackageSet = final.lib.makeScope final.newScope (self: {
                inherit niets;
                nix = niets;
                inherit (built)
                  nix-cli
                  nixComponents
                  iets-lib
                  niets-checked
                  ;

                colmena = prev.colmena.override { nix-eval-jobs = self.nix-eval-jobs; };
                nil = prev.nil.override { nix = self.niets; };
                nix-direnv = prev.nix-direnv.override { nix = self.niets; };
                nix-du = prev.nix-du.override { nix = self.niets; };
                nix-eval-jobs = prev.nix-eval-jobs.override { nixComponents = self.nixComponents; };
                nix-fast-build = prev.nix-fast-build.override { nix-eval-jobs = self.nix-eval-jobs; };
                nix-init = prev.nix-init.override { nix = self.niets; };
                nix-serve-ng = prev.nix-serve-ng.override { nix = self.niets; };
                nix-update = prev.nix-update.override {
                  nix = self.niets;
                  nixpkgs-review = self.nixpkgs-review;
                };
                nixos-anywhere = prev.nixos-anywhere.override { nix = self.niets; };
                nixos-rebuild-ng = prev.nixos-rebuild-ng.override { nix = self.niets; };
                nixpkgs-review = prev.nixpkgs-review.override {
                  nix = self.niets;
                  nix-eval-jobs = self.nix-eval-jobs;
                };
                nixpkgs-reviewFull = prev.nixpkgs-reviewFull.override {
                  nixpkgs-review = self.nixpkgs-review;
                };
                nurl = prev.nurl.override { nix = self.niets; };
              });
            in
            {
              inherit niets nietsPackageSet;
              nix = niets;
            };
        in
        {
          inherit default;

          # Replaces Nix and all Nix ecosystem tools in top-level pkgs with nietsPackageSet.
          full =
            final: prev:
            let
              base = default final prev;
            in
            base // lib.getAttrs packageSetNames base.nietsPackageSet;
        };

      nixosModules.default =
        { pkgs, ... }:
        {
          nix.package = self.packages.${pkgs.stdenv.hostPlatform.system}.niets;
        };

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          niets = self.packages.${system}.niets;
        in
        {
          smoke = pkgs.runCommand "niets-smoke-test" {
            nativeBuildInputs = [
              niets
              pkgs.jq
            ];
          } ''
            export HOME="$TMPDIR/home"
            mkdir -p "$HOME"
            export NIX_CONF_DIR="$TMPDIR/etc"
            mkdir -p "$NIX_CONF_DIR"
            echo "experimental-features = nix-command flakes" > "$NIX_CONF_DIR/nix.conf"

            echo "--- Version ---"
            ver=$(nix --version)
            echo "$ver"
            echo "$ver" | grep -q "Niets"
            echo "$ver" | grep -q "iets 0.4.1"
            echo "$ver" | grep -q "2.36.0"

            echo "--- JSON version ---"
            nix version --json | tee version.json
            test "$(jq -r .libraries.iets version.json)" = "0.4.1"

            echo "--- Accelerated eval via iets ---"
            res=$(nix eval --expr '1 + 2')
            test "$res" = "3"

            res=$(nix-instantiate --eval -E '6 * 7')
            test "$res" = "42"

            echo "--- Seamless in-process fallback to official Nix (--apply) ---"
            res=$(nix eval --apply 'x: x + 1' --expr '41')
            test "$res" = "42"

            echo "--- Explicit bypass via NIETS_DISABLE=1 ---"
            res=$(NIETS_DISABLE=1 nix eval --expr '20 + 22')
            test "$res" = "42"

            echo "--- Cyclic values materialized successfully ---"
            mkdir -p "$TMPDIR/cycle-flake"
            cat > "$TMPDIR/cycle-flake/flake.nix" <<'EOF'
            {
              outputs = { self }: {
                cycle = let x = { y = z; }; z = { x = x; }; in x;
              };
            }
            EOF
            res=$(IETS_CACHE=0 nix eval --impure \
              "path:$TMPDIR/cycle-flake#cycle")
            test "$res" = '{ y = { x = «repeated»; }; }'

            echo "--- Trace and evaluation warnings from the iets evaluator ---"
            mkdir -p "$TMPDIR/trace-flake"
            cat > "$TMPDIR/trace-flake/flake.nix" <<'EOF'
            {
              outputs = { self }: {
                x = builtins.trace "flake-trace" (builtins.warn "flake-warn" 42);
                multiline = builtins.trace "trace-line1\ntrace-line2"
                  (builtins.warn "warn-line1\nwarn-line2" 42);
              };
            }
            EOF
            res=$(IETS_CACHE=0 nix eval --impure \
              "path:$TMPDIR/trace-flake#x" 2> "$TMPDIR/trace.err")
            test "$res" = "42"
            cat "$TMPDIR/trace.err"
            grep -q "trace: flake-trace" "$TMPDIR/trace.err"
            grep -q "evaluation warning: flake-warn" "$TMPDIR/trace.err"

            echo "--- Trace and warnings keep Nix's internal-json format ---"
            IETS_CACHE=0 nix eval --log-format internal-json --impure \
              "path:$TMPDIR/trace-flake#x" > /dev/null 2> "$TMPDIR/trace-json.err"
            cat "$TMPDIR/trace-json.err"
            grep -q '"msg":"trace: flake-trace"' "$TMPDIR/trace-json.err"
            grep -q '"raw_msg":"flake-warn"' "$TMPDIR/trace-json.err"

            echo "--- Multi-line trace and evaluation warning formatting ---"
            res=$(IETS_CACHE=0 nix eval --impure \
              "path:$TMPDIR/trace-flake#multiline" 2> "$TMPDIR/multiline.err")
            test "$res" = "42"
            cat "$TMPDIR/multiline.err"
            # A trace prints its continuation lines unindented.
            grep -qx "trace: trace-line1" "$TMPDIR/multiline.err"
            grep -qx "trace-line2" "$TMPDIR/multiline.err"
            # An evaluation warning indents them under "evaluation warning: ".
            grep -qx "evaluation warning: warn-line1" "$TMPDIR/multiline.err"
            grep -qx "                    warn-line2" "$TMPDIR/multiline.err"

            echo "--- Native official Nix commands ---"
            nix-store --version
            nix-daemon --version

            echo "ALL SMOKE TESTS PASSED"
            touch "$out"
          '';
        }
      );
    };
}
