{
  boot.tmp.cleanOnBoot = true;
  boot.kernel.sysctl = {
    "net.ipv4.tcp_congestion_control" = "bbr";
    "vm.overcommit_memory" = 1; # allow overcommit for redis
  };

  services = {
    journald.settings.Journal = {
      Storage = "persistent";
      SystemMaxUse = "256M";
    };
    # clean up lingering apps (gdu)
    logind.settings.Login.KillUserProcesses = true;
  };

  # servers are administered as root
  security.sudo.enable = false;

  systemd = {
    enableEmergencyMode = false;
    sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
    };
    settings.Manager = {
      RuntimeWatchdogSec = "15s";
      RebootWatchdogSec = "30s";
    };
  };
}
