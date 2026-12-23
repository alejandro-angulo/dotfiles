{
  lib,
  pkgs,
  ...
}:
{
  # Session user for the headless Sunshine streaming box greetd auto-logs this
  # user in; the whole desktop exists to serve Sunshine + Steam Big Picture
  # on a virtual display, so keep the profile lean (no browser/dev GUI
  # defaults, unlike alejandro's homes).
  aa.installDefaults = false;

  aa.windowManagers.hyprland = {
    enable = true;

    # Console box: no gaps, so Big Picture fills the display edge-to-edge.
    gapsIn = 0;
    gapsOut = 0;

    monitor = [
      {
        output = "HDMI-A-1";
        mode = "2560x1440@120";
        position = "0x0";
        scale = 1;
        bitdepth = 10;
        supports_hdr = 1;
        cm = "hdr";

        # The values below came from reading the EDID from my dummy plug
        # (AviWrapA17HDR).
        sdr_max_luminance = 80;
        sdr_min_luminance = 0.0;
        max_luminance = 1600;
        max_avg_luminance = 1600;
        min_luminance = 0.0;
      }
    ];

    # Console-like experience: straight into Steam Big Picture, nested
    # inside Gamescope. Gamescope owns the single Wayland/XWayland window
    # seen by Hyprland; games run inside gamescope's own WSI layer, so
    # they can detect and output HDR without per-game launch options.
    #
    # Maximizing the Gamescope window (rather than fullscreen) avoids the
    # single-fullscreen-window behavior of Hyprland, which would otherwise
    # reshuffle focus when popups or game windows appear.
    startupCommands = [
      "DXVK_HDR=1 ${pkgs.gamescope}/bin/gamescope -W 2560 -H 1440 -r 120 -e --xwayland-count 2 --hdr-enabled --hdr-itm-enabled -- ${pkgs.steam}/bin/steam -tenfoot"
    ];
    windowRules = [
      {
        match.class = "gamescope";
        maximize = true;
        border_size = 0;
        rounding = 0;
      }
    ];
  };

  # Nothing should blank, lock, or color-shift the display between streams
  # (hypridle would lock, gammastep would tint the stream at night).
  aa.services.hypridle.enable = lib.mkForce false;
  aa.services.gammastep.enable = lib.mkForce false;
  aa.programs.waybar.enable = lib.mkForce false;
}
