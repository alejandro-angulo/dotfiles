{
  config,
  lib,
  pkgs,
  namespace,
  ...
}:
let
  inherit (lib)
    concatStringsSep
    getExe
    mkEnableOption
    mkIf
    mkOption
    optionals
    types
    ;

  cfg = config.${namespace}.services.signal-cli;
in
{
  options.${namespace}.services.signal-cli = {
    enable = mkEnableOption "signal-cli daemon for Signal messaging";

    account = mkOption {
      type = types.str;
      example = "+1234567890";
      description = ''
        Signal phone number in E.164 format (e.g. +1234567890).

        This account must be linked to signal-cli before the daemon will start
        successfully. Run `signal-cli-link` as root to generate a QR code, then
        scan it with Signal → Settings → Linked Devices.
      '';
    };

    httpHost = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = "Host address for the signal-cli HTTP daemon to bind to.";
    };

    httpPort = mkOption {
      type = types.port;
      default = 8080;
      description = "Port for the signal-cli HTTP daemon to listen on.";
    };

    dataDir = mkOption {
      type = types.path;
      default = "/var/lib/signal-cli";
      description = "Directory where signal-cli stores its account data.";
    };

    package = mkOption {
      type = types.package;
      default = pkgs.signal-cli;
      description = "signal-cli package to use.";
    };

    qrencodePackage = mkOption {
      type = types.package;
      default = pkgs.qrencode;
      description = "qrencode package used to render the provisioning QR code.";
    };

    openFirewall = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to open the firewall for the signal-cli HTTP port.

        Leave this false unless you need to reach signal-cli from another host;
        Hermes connects over localhost by default.
      '';
    };
  };

  config = mkIf cfg.enable {
    users.users.signal-cli = {
      isSystemUser = true;
      group = "signal-cli";
      home = cfg.dataDir;
      createHome = true;
    };

    users.groups.signal-cli = { };

    systemd.tmpfiles.rules = [
      "d ${cfg.dataDir} 0750 signal-cli signal-cli - -"
    ];

    systemd.services.signal-cli-daemon = {
      description = "signal-cli HTTP daemon";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];

      serviceConfig = {
        Type = "simple";
        User = "signal-cli";
        Group = "signal-cli";
        ExecStart = concatStringsSep " " [
          (lib.escapeShellArg (getExe cfg.package))
          "--account"
          (lib.escapeShellArg cfg.account)
          "--config"
          (lib.escapeShellArg cfg.dataDir)
          "daemon"
          "--http"
          "${cfg.httpHost}:${toString cfg.httpPort}"
        ];
        Restart = "always";
        RestartSec = 5;
      };
    };

    environment.systemPackages = [
      (pkgs.writeShellScriptBin "signal-cli-link" ''
        set -euo pipefail

        tmpfile=$(mktemp)
        trap 'rm -f "$tmpfile"' EXIT

        echo "Starting signal-cli provisioning (this may take a few seconds)..."
        echo

        # Run signal-cli's link command as the signal-cli user in the
        # background so we can print a qrencode-generated QR code. signal-cli's
        # own terminal QR code is unreliable on headless servers (GraalVM
        # native-image encoding issues), and a qrencode ANSI QR scans reliably
        # over SSH.
        ${pkgs.sudo}/bin/sudo -u signal-cli ${lib.escapeShellArg (getExe cfg.package)} \
          --config ${lib.escapeShellArg cfg.dataDir} link -n "HermesAgent" > "$tmpfile" 2>&1 &
        pid=$!

        # Wait up to 30 seconds for the provisioning URI to appear.
        for _ in $(seq 1 30); do
          if grep -qE '^(sgnl://linkdevice|tsdevice:/)' "$tmpfile" 2>/dev/null; then
            break
          fi
          sleep 1
        done

        uri=$(grep -oE '^(sgnl://linkdevice[^[:space:]]*|tsdevice:/[^[:space:]]*)' "$tmpfile" | head -n1 || true)

        if [ -z "$uri" ]; then
          echo "ERROR: signal-cli did not produce a provisioning URI." >&2
          echo "Output so far:" >&2
          cat "$tmpfile" >&2
          wait "$pid" || true
          exit 1
        fi

        echo "Scan this QR code with Signal → Settings → Linked Devices:"
        echo "$uri" | ${lib.escapeShellArg (getExe cfg.qrencodePackage)} -t ANSI256UTF8
        echo
        echo "If scanning fails, manually enter this URI:"
        echo "$uri"
        echo
        echo "Waiting for linking to complete. Do not interrupt this process..."
        wait "$pid"
        echo "Linking complete."
      '')
    ];

    networking.firewall.allowedTCPPorts = optionals cfg.openFirewall [ cfg.httpPort ];
  };
}
