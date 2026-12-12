{
  config,
  lib,
  pkgs,
  ...
}:
let

  clamshell_script = pkgs.writeShellScriptBin "clamshell" ''
    if ${pkgs.hyprland}/bin/hyprctl monitors | ${pkgs.ripgrep}/bin/rg -q '\sDP-'; then
      if ${pkgs.ripgrep}/bin/rg -q "closed" /proc/acpi/button/lid/LID*/state 2>/dev/null; then
        ${pkgs.hyprland}/bin/hyprctl eval 'hl.monitor({ output = "eDP-1", disabled = true })'
      else
        ${pkgs.hyprland}/bin/hyprctl eval 'hl.monitor({ output = "eDP-1", disabled = false, mode = "preferred", position = "auto", scale = 2 })'
      fi
    fi
  '';
in
{
  aa.isHeadless = false;
  aa.programs.opencode.enable = true;
  aa.windowManagers.hyprland = {
    enable = true;
    monitor = [
      {
        output = "eDP-1";
        mode = "preferred";
        position = "auto";
        scale = 2;
      }
      {
        output = "desc:Dell Inc. DELL U4025QW BH2F734";
        mode = "5120x2160@120";
        position = "auto";
        scale = 1.6;
      }
      {
        output = "";
        mode = "preferred";
        position = "auto";
        scale = 1;
      }
    ];

    # Re-apply clamshell state when Hyprland starts. This handles the case
    # where Home Manager restarts Hyprland during a rebuild while the laptop
    # is docked with the lid already closed.
    startupCommands = [ "${clamshell_script}/bin/clamshell" ];
  };
  aa.services.hypridle.suspendInhibitWhenPluggedIn = true;
  aa.windowManagers.sway.enable = lib.mkForce false;

  wayland.windowManager.hyprland.settings.bind = [
    {
      _args = [
        "switch:off:Lid Switch"
        (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("${clamshell_script}/bin/clamshell")'')
        { locked = true; }
      ];
    }
    {
      _args = [
        "switch:on:Lid Switch"
        (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("${clamshell_script}/bin/clamshell")'')
        { locked = true; }
      ];
    }
  ];

  aa.programs.spicetify.enable = true;

  # Quickshell provides the battery charge-limit popup, opened via IPC.
  programs.quickshell = {
    enable = true;
    configs.battery = ./quickshell;
    activeConfig = "battery";
    systemd.enable = true;
  };

  # The Home Manager Quickshell module doesn't declare its config as a
  # restart trigger, so sd-switch would otherwise leave the old QML running.
  systemd.user.services.quickshell.Unit.X-Restart-Triggers = [
    "${config.xdg.configFile."quickshell/battery".source}"
  ];

  # Searchable from fuzzel as "battery", "charge", or "limit".
  # Written directly because this Home Manager revision's xdg.desktopEntries
  # is incompatible with the pinned nixpkgs makeDesktopItem.
  xdg.dataFile."applications/battery-charge-limit.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Battery Charge Limit
    GenericName=Battery charge threshold
    Comment=Open the battery charge limit popup
    Exec=${lib.getExe pkgs.quickshell} -c battery ipc call battery toggle
    Icon=battery
    Categories=System;Settings;
    Keywords=battery;charge;limit;threshold;
    Terminal=false
  '';

  catppuccin.zathura.enable = true;
  programs.zathura.enable = true;
}
