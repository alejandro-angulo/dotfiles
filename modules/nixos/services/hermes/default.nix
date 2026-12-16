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
    mkDefault
    mkEnableOption
    mkIf
    mkOption
    optionalAttrs
    types
    ;

  cfg = config.${namespace}.services.hermes;
in
{
  options.${namespace}.services.hermes = {
    enable = mkEnableOption "Hermes AI agent with OpenRouter and Signal";

    openrouter = {
      model = mkOption {
        type = types.str;
        default = "anthropic/claude-sonnet-4";
        description = "Default model identifier passed to OpenRouter.";
      };
    };

    signal = {
      enable = mkEnableOption "Signal messaging platform" // {
        default = true;
      };

      account = mkOption {
        type = types.str;
        example = "+1234567890";
        description = ''
          Signal phone number in E.164 format. This is the bot account and,
          unless `allowedUsers` is set, the account you will message from.
        '';
      };

      allowedUsers = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "+1234567890" ];
        description = ''
          List of Signal phone numbers or UUIDs allowed to interact with the
          bot. Leave empty to require DM pairing via `hermes pairing approve`.
        '';
      };

      enableGroups = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether the bot may respond in Signal groups it is a member of.
          Defaults to false for safety.
        '';
      };

      httpHost = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "Host where the signal-cli daemon is listening.";
      };

      httpPort = mkOption {
        type = types.port;
        default = 8080;
        description = "Port where the signal-cli daemon is listening.";
      };
    };

    environmentFile = mkOption {
      type = types.path;
      description = ''
        Path to a secrets file (agenix or sops) containing at least
        `OPENROUTER_API_KEY`. Other sensitive Signal or Hermes variables may
        also be placed here and will be merged into the agent's `.env`.
      '';
    };

    addToSystemPackages = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Add the `hermes` CLI to `environment.systemPackages` and export
        `HERMES_HOME` system-wide so interactive shells share state with the
        gateway service.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.signal.enable || cfg.signal.account != "";
        message = "${namespace}.services.hermes.signal.account must be set to a valid E.164 phone number.";
      }
      {
        assertion = cfg.environmentFile != "";
        message = "${namespace}.services.hermes.environmentFile must be set to a secrets file containing OPENROUTER_API_KEY.";
      }
    ];

    ${namespace}.services.signal-cli = mkIf cfg.signal.enable {
      enable = true;
      inherit (cfg.signal) account httpHost httpPort;
    };

    services.hermes-agent = {
      enable = true;
      inherit (cfg) addToSystemPackages;

      settings = {
        model = {
          base_url = "https://openrouter.ai/api/v1";
          default = cfg.openrouter.model;
        };
      };

      environment = {
        SIGNAL_HTTP_URL = "http://${cfg.signal.httpHost}:${toString cfg.signal.httpPort}";
        SIGNAL_ACCOUNT = cfg.signal.account;
      }
      // optionalAttrs (cfg.signal.allowedUsers != [ ]) {
        SIGNAL_ALLOWED_USERS = concatStringsSep "," cfg.signal.allowedUsers;
      }
      // optionalAttrs cfg.signal.enableGroups {
        SIGNAL_GROUP_ALLOWED_USERS = "*";
      };

      environmentFiles = [ cfg.environmentFile ];
      extraPackages = [ pkgs.signal-cli ];
    };
  };
}
