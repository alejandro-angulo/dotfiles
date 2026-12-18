{
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./zfs.nix
  ];

  # Pin to the last known-working kernel version for this hardware.
  # Newer kernels (6.18.58+, 6.6.165, 6.12.122, 7.3.9) hang after EFI initrd
  # handoff on node's ASUS B450M-A II board. This builds 6.18.57 from source.
  boot.kernelPackages = pkgs.linuxPackagesFor (
    pkgs.linux_6_18.override {
      argsOverride = {
        version = "6.18.57";
        src = pkgs.fetchurl {
          url = "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.57.tar.xz";
          hash = "sha256-W9ms3ILsXvw3kK6EDlqqQN/efv/yYc9t3pAtxXCs+Yw=";
        };
      };
    }
  );

  age.secrets = {
    cf_dns_kilonull.file = ../../../secrets/cf_dns_kilonull.age;
    teslamate_db.file = ../../../secrets/teslamate_db.age;
    grafana = {
      file = ../../../secrets/grafana.age;
      owner = "grafana";
    };
  };

  aa = {
    nix.enable = true;
    nix.useSelfhostedCache = true;

    services.tailscale = {
      enable = true;
      configureClientRouting = true;
      configureServerRouting = true;
    };
    services.openssh = {
      enable = true;
      allowCD = true;
    };
    services.nextcloud = {
      enable = true;
      acmeCertName = "kilonull.com";
    };
    services.immich = {
      enable = true;
      acmeCertName = "kilonull.com";
      # Machine learning is offloaded to gospel (see the immich-ml service
      # enabled there).
      machineLearningUrl = "http://192.168.113.69:3003";
    };
    services.grafana = {
      enable = true;
      acmeCertName = "kilonull.com";
      secretKeyPath = config.age.secrets.grafana.path;
    };
    services.prometheus = {
      enable = true;
      enableServer = true;
    };
    services.postgresql.upgradeScript = {
      enable = false;
      newVersion = pkgs.postgresql_17;
    };
    services.loki.enable = true;
    services.grafana-alloy.enable = true;
    services.teslamate = {
      enable = true;
      database = {
        createDatabase = true;
        passwordFile = config.age.secrets.teslamate_db.path;
      };
      acmeCertName = "kilonull.com";
    };

    services.homeassistant = {
      enable = true;
      acmeCertName = "kilonull.com";
    };

    services.zigbee2mqtt = {
      enable = true;
      acmeCertName = "kilonull.com";
    };

    security.acme = {
      enable = true;
      domainName = "kilonull.com";
      dnsCredentialsFile = config.age.secrets.cf_dns_kilonull.path;
    };

    system.zfs.enable = true;
    system.monitoring.enable = true;

    suites.utils.enable = true;

    apps.yubikey.enable = true;
  };

  services.avahi = {
    enable = true;
    nssmdns4 = true;
  };

  security.pam.sshAgentAuth.enable = true;
  security.pam.services.${config.aa.user.name}.sshAgentAuth = true;

  boot.loader.systemd-boot.enable = true;

  # Keep the /boot partition from filling up (it is only 500M).
  boot.loader.systemd-boot.configurationLimit = 3;

  security.sudo = {
    wheelNeedsPassword = false;
    execWheelOnly = true;
  };

  networking = {
    hostName = "node";
    useDHCP = false;
    defaultGateway = "192.168.113.1";
    nameservers = [
      "192.168.113.1"
      "1.1.1.1"
    ];
    interfaces.enp7s0.ipv4.addresses = [
      {
        address = "192.168.113.13";
        prefixLength = 24;
      }
    ];
  };

  services.postgresql.package = pkgs.postgresql_17;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
    wget
  ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.11"; # Did you read the comment?
}
