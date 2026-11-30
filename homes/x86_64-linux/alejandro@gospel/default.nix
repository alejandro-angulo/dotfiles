{ lib, ... }:
{
  aa.isHeadless = false;
  aa.programs.opencode.enable = true;
  services.spotifyd = {
    enable = true;
    settings.global.bitrate = 320;
  };
  # gospel is headless and streams via the dedicated `stream` user (see
  # homes/x86_64-linux/stream@gospel). When actually logged in here, rely on
  # Hyprland's default monitor handling (preferred mode, auto position).
  aa.windowManagers.hyprland.enable = true;
  aa.windowManagers.sway.enable = lib.mkForce false;
  aa.services.hypridle.suspendEnable = false;
}
