{
  lib,
  stdenv,
  applyPatches,
  craneLib,
  gitMinimal,
  iets-src,
  patches ? [ ],
}:
let
  patchedSrc = applyPatches {
    name = "iets-patched-src";
    src = iets-src;
    inherit patches;
  };

  version = lib.trim (builtins.readFile "${iets-src}/VERSION");

  commonArgs = {
    pname = "iets-embed";
    inherit version;
    src = patchedSrc;
    strictDeps = true;
    doCheck = false;
    cargoExtraArgs = "--lib";
    RUSTFLAGS = "-C relocation-model=pic";
    IETS_FALLBACK_PATH = lib.makeBinPath [ gitMinimal ];
  };

  cargoArtifacts = craneLib.buildDepsOnly commonArgs;

  platformLibs =
    if stdenv.hostPlatform.isDarwin then
      "-framework Security -framework CoreFoundation -liconv -lpthread -lm"
    else
      "-lpthread -ldl -lm";
in
craneLib.cargoBuild (
  commonArgs
  // {
    inherit cargoArtifacts;
    doInstallCargoArtifacts = false;

    installPhaseCommand = ''
      mkdir -p "$out/lib/pkgconfig"
      libfile=$(find target -maxdepth 3 -path '*/release/libiets.a' | head -n1)
      if [ -z "$libfile" ]; then
        echo "error: libiets.a not found in target/" >&2
        find target -maxdepth 3 >&2
        exit 1
      fi
      install -Dm644 "$libfile" "$out/lib/libiets.a"

      cat > "$out/lib/pkgconfig/iets-embed.pc" <<EOF
      prefix=$out
      libdir=\''${prefix}/lib

      Name: iets-embed
      Description: Embedded iets Rust evaluator static library for niets
      Version: ${version}
      Libs: -L\''${libdir} -liets ${platformLibs}
      EOF
    '';

    meta = {
      description = "Embedded iets Rust evaluator static library for niets";
      license = lib.licenses.lgpl21Plus;
    };
  }
)
