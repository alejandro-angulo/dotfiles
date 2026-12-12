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

    # Hyprland does not auto-create a headless output on real GPUs with no
    # connected monitor (the wiki's auto HEADLESS-0 applies to virtual GPU
    # setups), so it is created explicitly via startupCommands below.
    # Headless outputs accept arbitrary modes (no EDID), so adjust freely
    # (e.g. "2560x1440@120").
    monitor = [
      {
        output = "HEADLESS-0";
        mode = "2560x1440@120";
        position = "0x0";
        scale = 1;
      }
    ];

    # Console-like experience: straight into Steam Big Picture.
    # Sunshine cannot capture anything unless an output exists, so the
    # headless display is created before Steam is launched.
    #
    # Big Picture is maximized (gapless + borderless) rather than fullscreen:
    # Hyprland keeps a single fullscreen window per workspace, so fullscreen
    # games left Big Picture as a plain windowed state once they exited. A
    # maximized window looks identical, survives games launching/exiting,
    # and floating windows can still appear above it. Game/launcher windows
    # (class steam_app_*) take the fullscreen slot themselves.
    startupCommands = [
      "${pkgs.hyprland}/bin/hyprctl output create headless HEADLESS-0"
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
