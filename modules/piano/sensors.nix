{
  config,
  lib,
  pkgs,
  pianoPackages,
  utils,
  ...
}:

let
  sensors = pianoPackages.sensors;
  fastrpcDevice = "${utils.escapeSystemdPath "/dev/fastrpc-adsp-secure"}.device";

  numberedTemps =
    prefix: label: count:
    lib.concatMapStrings (i: ''
      chip "${prefix}${toString i}_thermal-*"
        label temp1 "${label} ${toString i}"
    '') (lib.range 0 (count - 1));

  cpuTemps =
    cluster: firstCpu: count:
    lib.concatMapStrings (
      core: numberedTemps "cpu_${cluster}_${toString core}_" "CPU ${toString (firstCpu + core)} Sensor" 2
    ) (lib.range 0 (count - 1));

  # Thermal hwmon converts the DTS zone names from hyphens to underscores.
  pmicTemps =
    lib.concatMapAttrsStringSep "\n"
      (name: label: ''
        chip "${name}_thermal-*"
          label temp1 "${label} Die Temperature"
      '')
      {
        pm8550 = "PM8550";
        pm8550ve_d = "PM8550VE D";
        pm8550ve_f = "PM8550VE F";
        pm8550ve_g = "PM8550VE G";
        pm8550ve = "PM8550VE I";
        pm8550vs_j = "PM8550VS J";
        pmih0108 = "PMIH0108";
        pmih0108_l = "PMIH0108 Lite";
      };
in
{
  environment.etc."sensors.d/piano.conf".text = ''
    chip "battery-*"
      label in0 "Battery Pack Voltage"
      label temp1 "Battery Pack Temperature"

    chip "bq27z561_0-*"
      label in0 "Cell 0 Voltage"
      label temp1 "Cell 0 Temperature"

    chip "bq27z561_1-*"
      label in0 "Cell 1 Voltage"
      label temp1 "Cell 1 Temperature"

    chip "piano_mca_usb-*"
      label in0 "USB Input Voltage"

    chip "ucsi_source_psy_pmic_glink.ucsi.01-*"
      label in0 "USB-C Negotiated Voltage"

    chip "sc8541-*"
      label in0 "Charge Pump Input Voltage"
      label temp1 "Charge Pump Die Temperature"
  ''
  + cpuTemps "0" 0 6
  + cpuTemps "1" 6 2
  + numberedTemps "cpuss_0_" "CPU Subsystem 0 Sensor" 2
  + numberedTemps "cpuss_1_" "CPU Subsystem 1 Sensor" 2
  + numberedTemps "gpuss" "GPU Sensor" 8
  + numberedTemps "camera" "SoC Camera Block" 2
  + numberedTemps "modem" "Modem Sensor" 4
  + numberedTemps "aoss" "Always-On Subsystem Sensor" 4
  + numberedTemps "nsphvx" "NSP HVX Sensor" 3
  + numberedTemps "nsphmx" "NSP HMX Sensor" 4
  + pmicTemps
  + ''
    chip "video_thermal-*"
      label temp1 "SoC Video Block"

    chip "ddr_thermal-*"
      label temp1 "DDR Subsystem"

    chip "ath12k_hwmon-*"
      label temp1 "Wi-Fi Chip"
  '';

  # SSC is a backend of standard SensorProxy; Mutter remains responsible
  # for the display, touch/pen transforms and genuine tablet-mode policy.
  hardware.sensor.iio = {
    enable = lib.mkDefault true;
    package = lib.mkDefault sensors.sensorProxy;
  };

  # The generic IIO option includes this PC/HID driver in the initrd.
  # Piano's SSC backend uses QRTR/FastRPC and the board kernel omits it.
  boot.initrd.availableKernelModules.hid-sensor-hub = lib.mkForce false;

  services.udev.packages = lib.mkIf config.hardware.sensor.iio.enable [ sensors.runtime ];
  environment.systemPackages = lib.mkIf config.hardware.sensor.iio.enable [ sensors.runtime ];

  systemd.services = lib.mkIf config.hardware.sensor.iio.enable {
    piano-sensors-import = {
      description = "Import this tablet's sensor configuration";
      after = [
        "local-fs.target"
        "systemd-udev-trigger.service"
      ];
      before = [ "adsprpcd-sensorspd.service" ];
      path = [ pkgs.lvm2 ];
      postStop = ''
        # Device-mapper devices outlive mount namespaces if import is killed.
        for mapping in piano-sensors-odm piano-sensors-vendor; do
          dmsetup remove "$mapping" 2>/dev/null || true
        done
      '';
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        TimeoutStartSec = 180;
        ExecStart = "${sensors.runtime}/bin/piano-sensors-import";
        StateDirectory = "piano-sensors";
        RuntimeDirectory = "piano-sensors";
        PrivateMounts = true;
      };
    };

    adsprpcd-sensorspd = {
      description = "Piano ADSP sensor service";
      wantedBy = [ fastrpcDevice ];
      requires = [
        "piano-sensors-import.service"
        fastrpcDevice
      ];
      after = [
        "piano-sensors-import.service"
        fastrpcDevice
      ];
      before = [ "iio-sensor-proxy.service" ];
      # SensorProxy's udev rule tags FastRPC for systemd. The device starts
      # this service once ADSP publishes it; normal aliases load the drivers.
      serviceConfig = {
        Type = "exec";
        ExecStart = "${sensors.fastrpc}/bin/adsprpcd sensorspd";
        ExecStartPost = "${sensors.runtime}/bin/piano-sensors-wait";
        TimeoutStartSec = 180;
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    iio-sensor-proxy = {
      wants = [ "adsprpcd-sensorspd.service" ];
      after = [ "adsprpcd-sensorspd.service" ];
    };
  };
}
