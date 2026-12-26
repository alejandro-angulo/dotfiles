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

    web = {
      enable = mkEnableOption "Hermes gateway Webapp (browser UI), served behind nginx";

      domain = mkOption {
        type = types.str;
        default = "hermes.kilonull.com";
        description = "Public hostname the Webapp is served on.";
      };

      port = mkOption {
        type = types.port;
        default = 9120;
        description = ''
          Loopback port the gateway's Webapp listener binds to. The gateway
          serves the Webapp in-process; nginx terminates TLS and proxies to
          this port.
        '';
      };

      acmeCertName = mkOption {
        type = types.str;
        default = "";
        description = ''
          Name of the ACME certificate to use for TLS, matching
          `security.acme.certs.<name>`. When empty, the vhost is served over
          plain HTTP only.
        '';
      };

      auth = {
        username = mkOption {
          type = types.str;
          default = "admin";
          description = ''
            Username the Webapp's bundled username/password sign-in provider
            accepts. The matching password hash and the token-signing secret
            are read from `environmentFile`; they are never stored in the Nix
            store.
          '';
        };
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

        When `web.enable` is set, this file must also provision a Webapp
        sign-in provider. A non-loopback `webapp.public_url` engages the
        gateway's sign-in gate, and the Webapp refuses to start without a
        provider. The current setup uses the bundled username/password
        provider, whose username is `web.auth.username` (set in Nix) and
        whose remaining secrets live here:

          HERMES_DASHBOARD_BASIC_AUTH_PASSWORD_HASH=scrypt$...
          HERMES_DASHBOARD_BASIC_AUTH_SECRET=<32+ random bytes>

        Generate them with the standalone snippet below. It reproduces the
        exact `scrypt$16384$8$1$<salt_b64>$<dk_b64>` format that hermes'
        `plugins.dashboard_auth.basic.hash_password` emits, so it does not need
        hermes' Python environment:

          PW='your-password' python3 - <<'PY'
          import base64, hashlib, os, secrets
          salt = secrets.token_bytes(16)
          dk = hashlib.scrypt(
              os.environ['PW'].encode(), salt=salt, n=2**14, r=8, p=1, dklen=32, maxmem=0)
          print(
              "scrypt$16384$8$1$"
              + base64.b64encode(salt).decode()
              + "$"
              + base64.b64encode(dk).decode()
          )
          PY

          openssl rand -base64 32
      '';
    };

    extraPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = lib.literalExpression "[ pkgs.forgejo-cli ]";
      description = ''
        Extra packages placed on the agent's PATH. The upstream module adds
        them to both the gateway service PATH and the `hermes` user's own
        profile, so the bot can run these tools without them going into
        `environment.systemPackages`.

        Note: all agents multiplexed on this one gateway run as the `hermes`
        user and share this PATH, so this is per-user, not per-agent.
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
      inherit (cfg) addToSystemPackages extraPackages;

      settings = {
        model = {
          base_url = "https://openrouter.ai/api/v1";
          default = cfg.openrouter.model;
        };
      }
      // optionalAttrs cfg.web.enable {
        webapp = {
          enabled = true;
          host = "127.0.0.1";
          port = cfg.web.port;
          public_url = "https://${cfg.web.domain}";
        };
      };

      environment =
        optionalAttrs cfg.telegram.enable (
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
        )
        // optionalAttrs cfg.web.enable {
          HERMES_DASHBOARD_BASIC_AUTH_USERNAME = cfg.web.auth.username;
        };

      environmentFiles = [ cfg.environmentFile ];
    };

    services.nginx = mkIf cfg.web.enable {
      enable = true;
      virtualHosts.${cfg.web.domain} = {
        locations."/" = {
          proxyPass = "http://127.0.0.1:${toString cfg.web.port}";
          # /api/ws and /api/pty are WebSockets.
          proxyWebsockets = true;
          extraConfig = ''
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          '';
        };
      }
      // optionalAttrs (cfg.web.acmeCertName != "") {
        forceSSL = true;
        useACMEHost = cfg.web.acmeCertName;
      };
    };
  };
}
