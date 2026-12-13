# Niets

Nix 2.36.0 with [iets](https://github.com/numtide/iets) 0.4.1 wired in behind the scenes.

## Replace your Nix

Add to your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    niets = {
      url = "github:<you>/niets";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
```

import the module:

```nix
{ inputs, ... }:
{
  imports = [ inputs.niets.nixosModules.default ];
}
```

Or use the overlay:

```nix
{ pkgs, inputs, ... }:
{
  nixpkgs.overlays = [ inputs.niets.overlays.default ];
  nix.package = pkgs.nietsPackageSet.niets;
}
```

Or make full use of it:

```nix
{ pkgs, inputs, ... }:
{
  nixpkgs.overlays = [ inputs.niets.overlays.full ];
  nix.package = pkgs.nix;
}
```

Then rebuild and watch your system explode.

### Non-NixOS

```sh
nix profile add github:<you>/niets
```

## Knobs

- `NIETS_DISABLE=1`: skip `iets` and run official Nix directly.
- `IETS_WORKERS=N`: override eval worker thread count (default `min(cores, 4)`).

## Benchmark

Evaluating `nixos/modules/installer/cd-dvd/installation-cd-graphical-gnome.nix` (`nix eval --no-eval-cache --raw ...isoImage.drvPath`, median of 3 runs, 4 workers). The numbers below were measured with iets 0.3.0:

| Implementation | Median |
|---|---:|
| Official Nix 2.36.0 (`NIETS_DISABLE=1`) | `6.37s` |
| Niets (`IETS_CACHE=0`) | **`0.82s`** |
| Standalone `iets` 0.3.0 (`IETS_CACHE=0`) | `0.78s` |
| Standalone `iets` 0.3.0 (warm tracing cache) | `0.22s` |

## License

LGPL-2.1-or-later.
