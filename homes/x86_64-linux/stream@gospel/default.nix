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

    # Console-like experience: straight into Steam Big Picture.
    #
    # Big Picture is maximized (gapless + borderless) rather than fullscreen:
    # Hyprland keeps a single fullscreen window per workspace, so fullscreen
    # games left Big Picture as a plain windowed state once they exited. A
    # maximized window looks identical, survives games launching/exiting,
    # and floating windows can still appear above it. Game/launcher windows
    # (class steam_app_*) take the fullscreen slot themselves.
    startupCommands = [
      "${pkgs.steam}/bin/steam -tenfoot"
    ];
    windowRules = [
      {
        match.class = "steam";
        match.title = "Steam Big Picture Mode";
        maximize = true;
        border_size = 0;
        rounding = 0;
      }
      {
        fullscreen = true;
        match.class = "steam_app_.*";
      }
    ];
  };

  # Nothing should blank, lock, or color-shift the virtual display between
  # streams (hypridle would lock, gammastep would tint the stream at night).
  aa.services.hypridle.enable = lib.mkForce false;
  aa.services.gammastep.enable = lib.mkForce false;
  aa.programs.waybar.enable = lib.mkForce false;
}
