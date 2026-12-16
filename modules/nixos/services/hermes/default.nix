{
  config,
  lib,
  namespace,
  ...
}:
let
  inherit (lib)
    concatStringsSep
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
    enable = mkEnableOption "Hermes AI agent with OpenRouter and Telegram";

    openrouter = {
      model = mkOption {
        type = types.str;
        default = "deepseek/deepseek-v4.1-flash";
        description = "Default model identifier passed to OpenRouter.";
      };
    };

    telegram = {
      enable = mkEnableOption "Telegram messaging platform" // {
        default = true;
      };

      allowedUsers = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "123456789" ];
        description = ''
          List of numeric Telegram user IDs allowed to interact with the bot.
          Get your ID from @userinfobot.
        '';
      };

      allowedChats = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "-1001234567890" ];
        description = ''
          List of Telegram chat IDs where the bot may respond. Private chats
          use a positive user ID; supergroups/channels use a negative ID
          beginning with -100.
        '';
      };

      groupAllowedChats = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "-1001234567890" ];
        description = ''
          List of Telegram group chat IDs authorized for shared group session
          context. Used together with `observeUnmentionedGroupMessages`.
        '';
      };

      observeUnmentionedGroupMessages = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether the bot observes ordinary group messages in allowlisted
          chats without auto-replying. Requires disabling BotFather privacy
          mode or promoting the bot to group admin.
        '';
      };
    };

    environmentFile = mkOption {
      type = types.path;
      description = ''
        Path to a secrets file (agenix or sops) containing at least
        `OPENROUTER_API_KEY` and `TELEGRAM_BOT_TOKEN`.

        If you prefer to keep Telegram IDs private, you may also place
        `TELEGRAM_ALLOWED_USERS`, `TELEGRAM_ALLOWED_CHATS`, and
        `TELEGRAM_GROUP_ALLOWED_CHATS` here instead of declaring them in
        plain Nix options. Values set in the secret file override or
        complement the options above.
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
        assertion = cfg.environmentFile != "";
        message = "${namespace}.services.hermes.environmentFile must be set to a secrets file containing OPENROUTER_API_KEY and TELEGRAM_BOT_TOKEN.";
      }
      # NOTE: Telegram allowlists may be supplied either through the Nix
      # options below or via the secret environmentFile. We intentionally do
      # not assert their presence here so private IDs can live entirely in
      # the encrypted secret.
    ];

    services.hermes-agent = {
      enable = true;
      inherit (cfg) addToSystemPackages;

      settings = {
        model = {
          base_url = "https://openrouter.ai/api/v1";
          default = cfg.openrouter.model;
        };
      };

      environment = optionalAttrs cfg.telegram.enable (
        { }
        // optionalAttrs (cfg.telegram.allowedUsers != [ ]) {
          TELEGRAM_ALLOWED_USERS = concatStringsSep "," cfg.telegram.allowedUsers;
        }
        // optionalAttrs (cfg.telegram.allowedChats != [ ]) {
          TELEGRAM_ALLOWED_CHATS = concatStringsSep "," cfg.telegram.allowedChats;
        }
        // optionalAttrs (cfg.telegram.groupAllowedChats != [ ]) {
          TELEGRAM_GROUP_ALLOWED_CHATS = concatStringsSep "," cfg.telegram.groupAllowedChats;
        }
        // optionalAttrs cfg.telegram.observeUnmentionedGroupMessages {
          TELEGRAM_OBSERVE_UNMENTIONED_GROUP_MESSAGES = "true";
        }
      );

      environmentFiles = [ cfg.environmentFile ];
    };
  };
}
