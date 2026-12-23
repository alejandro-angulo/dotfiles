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
    };

    # Sunshine gives up at startup (and is not restarted) if it cannot
    # enumerate a display, so wait for the compositor's output before
    # launching. Mirrors the monitor-count check used by the hypridle
    # suspend script.
    systemd.user.services.sunshine.serviceConfig.ExecStartPre =
      pkgs.writeShellScript "sunshine-wait-for-display" ''
        for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
          count=$(${pkgs.hyprland}/bin/hyprctl monitors 2>/dev/null | ${pkgs.gnugrep}/bin/grep -c '^Monitor' || true)
          if [ "$count" -gt 0 ]; then
            exit 0
          fi
          ${pkgs.coreutils}/bin/sleep 1
        done
      '';

    # KMS capture requires CAP_SYS_ADMIN to open DRM card FDs and read
    # connector properties (e.g. HDR_OUTPUT_METADATA). Grant it as an
    # ambient capability so the user-service process can temporarily raise
    # it inside its privileged DRM worker thread.
    systemd.user.services.sunshine.serviceConfig.CapabilityBoundingSet = [ "CAP_SYS_ADMIN" ];
    systemd.user.services.sunshine.serviceConfig.AmbientCapabilities = [ "CAP_SYS_ADMIN" ];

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
