{
  lib,
  ...
}:
{
  # Session user for the headless Sunshine streaming box. The session is
  # launched directly into Gamescope from greetd; there is no full desktop
  # environment, so keep the profile lean (no browser/dev GUI defaults,
  # unlike alejandro's homes).
  aa.installDefaults = false;

  # No full compositor means none of the default Hyprland-specific services
  # run. Keep them disabled in case anything imports the Hyprland module.
  aa.services.hypridle.enable = lib.mkForce false;
  aa.services.gammastep.enable = lib.mkForce false;
  aa.programs.waybar.enable = lib.mkForce false;
}
