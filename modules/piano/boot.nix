{
  lib,
  pianoPackages,
  pianoSunuefiSrc,
  ...
}:

let
  release = builtins.fromJSON (builtins.readFile (pianoSunuefiSrc + "/config/release.json"));
  kfenceParams = lib.filter (lib.hasPrefix "kfence.deferrable=") (
    lib.splitString " " release.kernel.command_line
  );
in
{
  # Root devices, filesystems, desktop and bootloader remain caller policy.
  boot.kernelPackages = lib.mkDefault pianoPackages.kernelPackages;

  hardware.deviceTree = {
    enable = lib.mkDefault true;
    # Use NixOS' default dtbSource so kernel overrides also select their DTB.
    name = lib.mkDefault pianoPackages.deviceTreeName;
  };

  boot.kernelParams = lib.mkMerge [
    (lib.mkBefore kfenceParams)
    [
      "clk_ignore_unused"
      "pd_ignore_unused"
      "iommu.passthrough=1"
    ]
  ];

  # The Adreno SMMU uses GPUCC. The APPS SMMU can probe before initrd coldplug.
  boot.initrd.includeDefaultModules = lib.mkDefault false;
  boot.initrd.availableKernelModules = [
    "gpucc_sm8750"
    "pinctrl_sm8750"
    "phy_qcom_qmp_ufs"
    "qcom_ice"
    "ufs_qcom"
    "sd_mod"
    "ext4"
  ];

  # Bluetooth pen reports use the ordinary HID stack.
  boot.kernelModules = [ "uhid" ];

  # These are driver policies, not a userspace module-loading sequence.
  # DT disables unsupported devices; normal aliases remain enabled on all buses.
  boot.extraModprobeConfig = ''
    options hci_uart piano_retries=0 piano_peri=106
    options piano_mca charge_policy=1 hv_charge=1 charge_current=1 pan_ack=0 mipps_auth=1 cp_charge=1
  '';
}
