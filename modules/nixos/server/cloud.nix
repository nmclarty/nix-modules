{ lib, config, ... }:
{
  config = lib.mkIf config.custom.server.cloud.enable {
    hardware.enableRedistributableFirmware = false;

    # virtual disks have no SMART data
    custom.server.alloy.smartctl = false;
    services.beszel.agent.smartmon.enable = false;

    # vms often have no hardware watchdog for systemd's watchdog settings to use
    boot.kernelModules = [ "softdog" ];
  };
}
