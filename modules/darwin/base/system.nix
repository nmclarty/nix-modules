{
  nix = {
    gc.interval = [
      {
        Hour = 0;
        Minute = 0;
        Day = 1;
      }
    ]; # monthly
    optimise.interval = [
      {
        Hour = 0;
        Minute = 0;
        Weekday = 1;
      }
    ]; # weekly
    settings = {
      allowed-users = [ "@admin" ];
      # uv2nix sets a sandbox profile on darwin (pyproject-nix/uv2nix#258)
      sandbox = "relaxed";
    };
  };
  security.pam.services.sudo_local.touchIdAuth = true;
}
