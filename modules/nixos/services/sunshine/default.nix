{
  config,
  lib,
  pkgs,
  namespace,
  ...
}:
let
  cfg = config."${namespace}".services.sunshine;
in
{
  options."${namespace}".services.sunshine = with lib; {
    enable = mkEnableOption "sunshine";

    acmeCertName = mkOption {
      type = types.str;
      default = "";
      description = ''
        If set to a non-empty string, forces SSL with the supplied acme
        certificate.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # NOTE: Navigate to localhost:47990 for first time configuration
    services.sunshine = {
      enable = true;
      openFirewall = true;
      # capSysAdmin needed for kms capture;
      capSysAdmin = true;
    };

    # Sunshine gives up at startup (and is not restarted) if it cannot
    # enumerate a display, so wait for Gamescope to be running and for a
    # DRM connector to be enabled before launching. In a Gamescope-only
    # session there is no graphical-session.target, so make the user
    # service start from default.target instead.
    systemd.user.services.sunshine = {
      wantedBy = lib.mkForce (lib.optionals config.services.sunshine.autoStart [ "default.target" ]);
      after = lib.mkForce [ "default.target" ];
      partOf = lib.mkForce [ "default.target" ];
      wants = lib.mkForce [ "default.target" ];
      serviceConfig.ExecStartPre = pkgs.writeShellScript "sunshine-wait-for-display" ''
        connector=$(${pkgs.coreutils}/bin/find /sys/class/drm -maxdepth 1 -name '*HDMI-A-1' | ${pkgs.coreutils}/bin/head -1)
        for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
          if ${pkgs.procps}/bin/pgrep -x gamescope >/dev/null 2>&1 && \
             [ "$("${pkgs.coreutils}/bin/cat" "$connector/enabled" 2>/dev/null)" = "enabled" ]; then
            exit 0
          fi
          ${pkgs.coreutils}/bin/sleep 1
        done
      '';
    };

    # Virtual DualShock/DualSense pads are created via uhid — used whenever a
    # Moonlight client advertises a PlayStation controller. Without access to
    # /dev/uhid, Sunshine logs "Gamepad ds5 is disabled due to Permission
    # denied" and falls back to an Xbox 360 pad (Xbox glyphs everywhere).
    boot.kernelModules = [ "uhid" ];
    services.udev.extraRules = ''
      # Sunshine virtual DualSense gamepad (ds5)
      SUBSYSTEM=="misc", KERNEL=="uhid", MODE="0660", GROUP="input"
    '';

    services.nginx = {
      enable = true;
      virtualHosts."sunshine.kilonull.com" = {
        locations."/" = {
          recommendedProxySettings = true;
          # NOTE: Sunshine is a little weird since it requires multiple
          # ports. You configure it with a base port and the web UI +1 from
          # the base port.
          proxyPass = "https://127.0.0.1:${toString (config.services.sunshine.settings.port + 1)}";
          extraConfig = ''
            proxy_ssl_verify off;
          '';
        };
      }
      // lib.optionalAttrs (cfg.acmeCertName != "") {
        forceSSL = true;
        useACMEHost = cfg.acmeCertName;
      };
    };
  };
}
