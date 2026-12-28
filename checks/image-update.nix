{
  pkgs,
  flake,
  inputs,
  ...
}:
pkgs.testers.runNixOSTest (
  { hostPkgs, ... }:
  let
    keyring = import "${inputs.nixpkgs}/nixos/tests/common/gpg-keyring.nix" {
      pkgs = hostPkgs;
    };
    sign =
      update:
      hostPkgs.runCommand "signed-update" { nativeBuildInputs = [ hostPkgs.gnupg ]; } ''
        mkdir $out
        ln -s ${update}/* $out
        export GNUPGHOME=$(mktemp -d)
        cp -R ${keyring}/* $GNUPGHOME
        gpg --batch --detach-sign --output $out/SHA256SUMS.gpg ${update}/SHA256SUMS
      '';
  in
  {
    name = "image-update";
    # the arm runners have no kvm
    meta.platforms = [ "x86_64-linux" ];
    # a host that can't boot keeps rebooting instead of failing
    globalTimeout = 900;

    nodes = {
      server = {
        networking.firewall.enable = false;
        services.nginx = {
          enable = true;
          virtualHosts.server.root = "/srv/update";
        };
      };

      machine =
        { extendModules, lib, ... }:
        let
          mkUpdate =
            version: module:
            (extendModules {
              modules = [
                { system.image.version = lib.mkForce version; }
                module
              ];
            }).config.system.build.imageUpdate;
        in
        {
          imports = [ flake.nixosModules.image ];

          custom.image = {
            storeSize = "3G";
            update = {
              url = "http://server/";
              keyring = "${keyring}/pubkey.gpg";
            };
          };
          system.image.version = "1";
          environment.etc."machine-id".text = "0123456789abcdef0123456789abcdef\n";

          system.build = {
            update2 = mkUpdate "2" { };
            update3 = mkUpdate "3" {
              custom.image.healthUnits = [ "missing.service" ];
              systemd.services.image-health.serviceConfig.TimeoutStartSec = lib.mkForce "10s";
              # so the driver only reconnects once version 2 is back
              testing.backdoor = lib.mkForce false;
            };
          };

          systemd.timers.systemd-sysupdate-update.enable = false;

          virtualisation = {
            memorySize = 1024;
            directBoot.enable = false;
            mountHostNixStore = false;
            useEFIBoot = true;
            fileSystems = lib.mkVMOverride { };
          };
        };
    };

    testScript =
      { nodes, ... }:
      let
        inherit (nodes.machine.system) build;
      in
      ''
        import os
        import subprocess
        import tempfile

        # every vm started after NIX_DISK_IMAGE is set would use it
        server.start()
        server.wait_for_unit("nginx.service")

        disk = tempfile.NamedTemporaryFile()
        subprocess.run([
            "${nodes.machine.virtualisation.qemu.package}/bin/qemu-img", "create",
            "-f", "qcow2", "-F", "raw",
            "-b", "${build.image}/${nodes.machine.image.filePath}",
            disk.name, "12G",
        ], check=True)
        os.environ["NIX_DISK_IMAGE"] = disk.name

        def booted(version):
            machine.wait_for_unit("multi-user.target")
            machine.succeed(f"grep -x 'IMAGE_VERSION=\"\\?{version}\"\\?' /etc/os-release")

        def update(path):
            server.succeed(f"ln -sfn {path} /srv/update")
            machine.succeed("systemctl start --wait systemd-sysupdate-update.service")

        machine.start(allow_reboot=True)

        with subtest("First boot sets up the disk"):
            booted(1)
            print(machine.succeed("lsblk -o NAME,SIZE,PARTLABEL,MOUNTPOINTS"))
            machine.succeed("findmnt --type ext4 /var")
            machine.fail("touch /nix/store/test")
            machine.succeed("echo kept > /var/marker")

        with subtest("Updates to version 2"):
            update("${sign build.update2}")
            machine.succeed("systemctl start --no-block systemd-sysupdate-reboot.service")
            machine.connected = False
            booted(2)
            machine.wait_for_unit("systemd-bless-boot.service")
            machine.succeed("test -e /boot/EFI/Linux/machine_2.efi")
            machine.succeed("grep kept /var/marker")

        with subtest("Falls back from an unhealthy version 3"):
            update("${sign build.update3}")
            machine.succeed("test -e /boot/EFI/Linux/machine_3+3-0.efi")
            machine.reboot()
            booted(2)
            machine.succeed("test -e /boot/EFI/Linux/machine_3+0-3.efi")

        with subtest("Doesn't reboot for the failed version"):
            machine.succeed("systemctl start systemd-sysupdate-reboot.service")
            machine.succeed("journalctl --boot --unit systemd-sysupdate-reboot.service --grep exec-condition")

        with subtest("Refuses an update with a bad signature"):
            server.succeed(
                "rm /srv/update && mkdir /srv/update",
                "cp ${build.update2}/SHA256SUMS /srv/update/",
                "echo invalid > /srv/update/SHA256SUMS.gpg",
            )
            machine.fail("systemctl start --wait systemd-sysupdate-update.service")
      '';
  }
)
