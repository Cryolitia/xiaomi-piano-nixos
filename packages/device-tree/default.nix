{
  lib,
  runCommand,
  kernel,
  deviceTreeName,
}:

# Keep the standalone flake output for callers that need just the board DTB.
# Boot entries use the matching kernel's dtbs directory directly.
runCommand "piano-device-tree-${kernel.version}"
  {
    meta = {
      description = "Xiaomi Pad 8 Pro device tree built with the Piano kernel";
      license = with lib.licenses; [
        gpl2Only
        bsd2
      ];
      platforms = [ "aarch64-linux" ];
    };
  }
  ''
    install -Dm644 ${kernel}/dtbs/${deviceTreeName} "$out/piano.dtb"
    digest=$(sha256sum "$out/piano.dtb")
    cat > "$out/manifest.json" <<EOF
    {
      "source": "Linux ${kernel.version} Kbuild, ${deviceTreeName}",
      "sha256": "''${digest%% *}",
      "device_write_performed": false
    }
    EOF
  ''
