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

    # Hyprland does not auto-create a headless output on real GPUs with no
    # connected monitor (the wiki's auto HEADLESS-0 applies to virtual GPU
    # setups), so it is created explicitly via startupCommands below.
    # Headless outputs accept arbitrary modes (no EDID), so adjust freely
    # (e.g. "2560x1440@120").
    monitor = [
      {
        output = "HEADLESS-0";
        mode = "1920x1080@60";
        position = "0x0";
        scale = 1;
      }
    ];

    # Console-like experience: straight into Steam Big Picture, fullscreen.
    # Sunshine cannot capture anything unless an output exists, so the
    # headless display is created before Steam is launched.
    #
    # Fullscreen is scoped by title so game/launcher windows (class
    # steam_app_*) can take over when they appear: they are fullscreened on
    # map and grab focus, putting them above Big Picture. A blanket rule on
    # class "steam" instead buried launchers under fullscreen Big Picture
    # (mapped but invisible: visible: 0, acceptsInput: 0).
    startupCommands = [
      "${pkgs.hyprland}/bin/hyprctl output create headless HEADLESS-0"
      "${pkgs.steam}/bin/steam -tenfoot"
    ];
    windowRules = [
      {
        fullscreen = true;
        match.class = "steam";
        match.title = "Steam Big Picture Mode";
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
}
