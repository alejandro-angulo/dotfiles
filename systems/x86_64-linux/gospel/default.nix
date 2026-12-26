{
  config,
  pkgs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
  ];

  age.secrets.cf_dns_kilonull.file = ../../../secrets/cf_dns_kilonull.age;
  age.secrets.forgejo-runner-gospel.file = ../../../secrets/forgejo-runner-gospel.age;
  age.secrets.hermes-env.file = ../../../secrets/hermes-env.age;

  # Authenticate the agent's `fj` (forgejo-cli) without any `fj auth` step.
  # `fj` reads credentials from $XDG_DATA_HOME/forgejo-cli/keys.json; for the
  # hermes user ($HOME = the state dir) that is the path below. agenix writes
  # the decrypted secret there verbatim and creates the parent directories.
  age.secrets.hermes-forgejo-keys = {
    file = ../../../secrets/hermes-forgejo-keys.age;
    path = "${config.services.hermes-agent.stateDir}/.local/share/forgejo-cli/keys.json";
    owner = config.services.hermes-agent.user;
    group = config.services.hermes-agent.group;
    mode = "0600";
  };

  aa = {
    nix.enable = true;
    nix.remoteBuilder.enable = true;

    archetypes = {
      workstation.enable = true;
    };

    # TODO: How to inform a home manager module about this?
    # desktop.addons.waybar.thermal-zone = 1;

    suites.gaming.enable = true;

    apps.yubikey.enable = true;

    security.acme = {
      enable = true;
      # useStaging = true;
      domainName = "kilonull.com";
      dnsCredentialsFile = config.age.secrets.cf_dns_kilonull.path;
    };

    services.atticd = {
      enable = true;
      acmeCertName = "kilonull.com";
    };
    services.openssh.enable = true;
    services.printing.enable = true;
    services.tailscale = {
      enable = true;
      configureClientRouting = true;
      configureServerRouting = true;
    };
    services.prometheus.enable = true;
    services.grafana-alloy.enable = true;
    services.immich-ml = {
      enable = true;
      host = "192.168.113.69";
      interface = "eno1";
      workers = 4;
    };
    services.sunshine = {
      enable = true;
      acmeCertName = "kilonull.com";
    };
    services.frigate = {
      enable = true;
      acmeCertName = "kilonull.com";
    };
    services.hermes = {
      enable = true;
      environmentFile = config.age.secrets.hermes-env.path;
      web = {
        enable = true;
        acmeCertName = "kilonull.com";
      };
      extraPackages = [ pkgs.forgejo-cli ];
    };

    hardware.audio.enable = true;
    hardware.bluetooth.enable = true;

    system.monitoring.enable = true;

    user.extraGroups = [
      "dialout"
      "libvirtd"
    ];
  };

  # Dedicated, unprivileged user for the headless Sunshine streaming session.
  # Deliberately not configured via aa.user, which is the admin account
  # (wheel + secrets + dev tooling); the streamed session only needs GPU
  # access and uinput. `input` is required for Sunshine's controller/pointer
  # injection (/dev/uinput is 0660 root:input).
  users.users.stream = {
    isNormalUser = true;
    extraGroups = [
      "input"
      "video"
    ];
  };

  # Boot straight into the streaming session (Hyprland auto-creates a headless
  # output when no monitor is attached, and Sunshine autostarts with the
  # graphical session).
  aa.system.greetd.autoLogin = {
    user = "stream";
    command = "Hyprland";
  };

  # Offload video decoding to the AMD GPU (detection runs on the CPU
  # via OpenVINO, see modules/nixos/services/frigate).
  services.frigate.vaapiDriver = "radeonsi";

  # Dummy HDMI monitor: pin the KMS capture backend. A real DRM connector is
  # required for KMS, and only KMS can read HDR_OUTPUT_METADATA if/when we
  # enable HDR output on the dummy display. The upstream module only hands
  # Sunshine its config file when more than one setting is present, hence
  # the sunshine_name entry. Tradeoff: the web UI's Settings page can no
  # longer persist; credentials and client pairing still work (they live
  # in state files), and apps can be declared via
  # services.sunshine.applications.
  services.sunshine.settings = {
    capture = "kms";
    # Advertise HEVC Main10 so Moonlight can request an HDR stream once the
    # display is configured for HDR. Disable if the encoder/GPU can't handle
    # HEVC Main10.
    hevc_mode = 3;
    sunshine_name = "gospel";
    csrf_allowed_origins = "https://sunshine.kilonull.com";
  };

  # Gamescope provides a nested compositor for Steam Big Picture with HDR
  # output support. enableWsi installs the Gamescope WSI Vulkan layer so
  # Proton/DXVK games can detect and use HDR without per-game config.
  programs.gamescope = {
    enable = true;
    enableWsi = true;
    capSysNice = false;
  };

  # Pin the postgresql version. Without this, the nixos module picks the
  # package based on system.stateVersion, and 22.05 maps to postgresql_14
  # which was removed from nixpkgs (EOL upstream). The existing data lives
  # in /var/lib/postgresql/14 and must be migrated with pg_upgrade before
  # deploying this change (the old server binary is still in the store on
  # gospel from the previous generation).
  services.postgresql.package = pkgs.postgresql_17;

  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "microbit-udev-rules";
      text = ''
        # CMSIS-DAP for microbit
        ACTION!="add|change", GOTO="microbit_rules_end"
        SUBSYSTEM=="usb", ATTR{idVendor}=="0d28", ATTR{idProduct}=="0204", TAG+="uaccess"
        LABEL="microbit_rules_end"
      '';
      destination = "/etc/udev/rules.d/69-microbit.rules";
    })
  ];

  services.forgejo-runner = {
    instances = {
      gospel = {
        enable = true;
        secrets.server.connections.default.token_url = config.age.secrets.forgejo-runner-gospel.path;
        hostPackages = with pkgs; [
          nix
          attic-client
          bash
          coreutils
          curl
          gawk
          gitMinimal
          gnused
          nodejs
          wget
        ];
        settings = {
          server.connections.default = {
            url = "https://git.alejandr0angul0.dev";
            uuid = "b136b5cc-4270-46fc-9d15-90c14fb95d30";
          };
          runner = {
            labels = [
              "nix-builder:host"

              "ubuntu-latest:docker://node:16-bullseye"
              "ubuntu-22.04:docker://node:16-bullseye"
              "ubuntu-20.04:docker://node:16-bullseye"
              "ubuntu-18.04:docker://node:16-buster"
            ];
            capacity = 8;
          };
          container = {
            options = ''
              -e PATH=:${pkgs.nix}/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
              -e NIX_PATH=nixpkgs=flake:nixpkgs:/nix/var/nix/profiles/per-user/root/channels
              -e NIX_REMOTE=daemon
            '';
            valid_volumes = [ "/nix" ];
          };
        };
      };
    };
  };
  # Allow the runner to talk to nix-daemon when running jobs directly on the
  # host.
  nix.settings.trusted-users = [
    "forgejo-runner-gospel"
  ];
  nix.settings.allowed-users = [
    "forgejo-runner-gospel"
    "stream"
  ];

  virtualisation = {
    libvirtd.enable = true;

    docker = {
      enable = true;
      storageDriver = "overlay2";
      rootless = {
        enable = true;
        setSocketVariable = true;
      };
    };
  };

  programs.virt-manager.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.supportedFilesystems = [ "bcachefs" ];
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.binfmt.emulatedSystems = [
    "aarch64-linux"
    "armv6l-linux"
  ];
  networking = {
    hostName = "gospel";
    defaultGateway = "192.168.113.1";
    networkmanager.enable = true;
    nameservers = [
      "192.168.113.1"
      "1.1.1.1"
    ];
    interfaces.eno1.ipv4.addresses = [
      {
        address = "192.168.113.69"; # nice
        prefixLength = 24;
      }
    ];
    firewall.allowedTCPPorts = [
      80
      443
    ];
  };
  programs.winbox = {
    enable = true;
    openFirewall = true;
  };
  programs.nm-applet.enable = true;

  time.timeZone = "America/Los_Angeles";

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    pavucontrol
    cachix
    nixos-generators
    # config.nur.repos.mic92.yubikey-touch-detector

    cryptsetup
    paperkey

    chromium

    unzip
    p7zip
    nix-index

    vlc
    prusa-slicer
    esptool
    minicom
    signal-desktop
    ncdu

    cntr

    bundler
    bundix
    nix-output-monitor

    iw
    zoom-us

    tridactyl-native
  ];

  # TODO: configure xdg portal with home-manager (it's broken rn)
  # see here: https://github.com/nix-community/home-manager/issues/6770
  #
  xdg.portal = {
    enable = true;
    config = {
      common = {
        default = "wlr";
      };
    };
    wlr.enable = true;
    wlr.settings.screencast = {
      chooser_type = "simple";
      chooser_cmd = "${pkgs.slurp}/bin/slurp -f %o -or";
    };
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk # Makes gtk apps happy
    ];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.05"; # Did you read the comment?
}
