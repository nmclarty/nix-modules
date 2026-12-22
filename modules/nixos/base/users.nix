{ config, ... }:
{
  sops.secrets."root/hashedPassword".neededForUsers = true;
  users = {
    mutableUsers = false;
    users.root.hashedPasswordFile = config.sops.secrets."root/hashedPassword".path;
  };
}
