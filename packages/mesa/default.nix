{
  mesa,
  sunuefiSrc,
}:

let
  patchDirectory = sunuefiSrc + "/patches/mesa";
  series = builtins.fromJSON (builtins.readFile (patchDirectory + "/series.json"));
  sharedPatches = map (
    entry:
    let
      path = patchDirectory + "/${entry.file}";
    in
    assert builtins.hashFile "sha256" path == entry.sha256;
    builtins.path {
      inherit path;
      name = builtins.baseNameOf entry.file;
    }
  ) series.patches;
in
mesa.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ sharedPatches;
})
