{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkIf
    mkEnableOption
    mkOption
    types
    concatMapStringsSep
    ;

  cfg = config.aa.services.agent-user;

  servicesList = concatMapStringsSep ", " (s: ''"${s}"'') cfg.allowedServices;

  unitCheck =
    if cfg.allowedServices == null then
      ''
        return polkit.Result.YES;
      ''
    else if cfg.allowedServices != [ ] then
      ''
        var unit = action.lookup("unit");
        var allowedServices = [ ${servicesList} ];
        if (allowedServices.indexOf(unit) >= 0) {
          return polkit.Result.YES;
        }
      ''
    else
      ''
        // allowedServices is empty: service management is denied.
      '';
in
{
  options.aa.services.agent-user = {
    enable = mkEnableOption "a dedicated, low-privilege SSH user for agents to troubleshoot";

    name = mkOption {
      type = types.str;
      default = "agent";
      description = "Username for the agent account.";
    };

    authorizedKeys = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "SSH public keys allowed to log in as the agent user.";
    };

    allowedServices = mkOption {
      type = types.nullOr (types.listOf types.str);
      default = null;
      description = ''
        Systemd unit names (e.g. <literal>"nginx.service"</literal>) the agent
        may start, stop, restart, or check the status of. If <literal>null</literal>,
        the agent may manage any system unit. If an empty list, the agent has
        no service management access.
      '';
    };

    restrictSsh = mkOption {
      type = types.bool;
      default = true;
      description = "Disable port, agent, X11, and tunnel forwarding for the agent user.";
    };
  };

  config = mkIf cfg.enable {
    # Dedicated group so polkit rules can target this account precisely.
    users.groups.${cfg.name} = { };

    users.users.${cfg.name} = {
      isNormalUser = true;
      description = "Low-privilege agent/troubleshooting account";
      home = "/home/${cfg.name}";
      group = cfg.name;
      shell = pkgs.bash;
      hashedPassword = "!"; # password logins are disabled; use SSH keys only
      extraGroups = [
        "adm" # traditional /var/log access
        "systemd-journal" # journalctl access for all units
      ];
      openssh.authorizedKeys.keys = cfg.authorizedKeys;
    };

    # Allow the agent to start/stop/restart/view status of systemd units
    # without sudo. This only authorizes the specific verbs below; enabling,
    # disabling, masking, or editing units still requires root.
    security.polkit.enable = true;
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            subject.isInGroup("${cfg.name}")) {
          var verb = action.lookup("verb");
          if (verb == "start" || verb == "stop" || verb == "restart" || verb == "status") {
            ${unitCheck}
          }
        }
      });
    '';

    # Harden the SSH session: the agent gets an interactive shell for
    # diagnostics, but cannot forward ports, agents, X11, or tunnels.
    services.openssh.extraConfig = mkIf cfg.restrictSsh ''
      Match User ${cfg.name}
        AllowTcpForwarding no
        AllowAgentForwarding no
        X11Forwarding no
        PermitTunnel no
      Match all
    '';
  };
}
