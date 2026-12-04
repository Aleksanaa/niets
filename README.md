# Niets

Nix 2.36.0 with [iets](https://github.com/numtide/iets) 0.3.0 wired in behind the scenes.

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
- `NIETS_TRACE_FALLBACK=1`: print when a command falls back to official Nix.

## License

LGPL-2.1-or-later.
