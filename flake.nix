{
  description = "My Nix Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    catppuccin.url = "github:catppuccin/nix";

    nixos-generators.url = "github:nix-community/nixos-generators";
    nixos-generators.inputs.nixpkgs.follows = "nixpkgs";

    deploy-rs.url = "github:serokell/deploy-rs";
    deploy-rs.inputs.nixpkgs.follows = "nixpkgs";

    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    nixvim.url = "git+https://git.alejandr0angul0.dev/alejandro-angulo/nixvim-config?ref=main";

    git-hooks.url = "github:cachix/git-hooks.nix";
    git-hooks.inputs.nixpkgs.follows = "nixpkgs";

    hermes-agent.url = "github:NousResearch/hermes-agent";
    # hermes-agent's pm-packages.nix overrides patchelf with the upstream
    # fix 59acc3d, which is written against patchelf 0.19.2. Current nixpkgs
    # ships patchelf 0.15.2 (after NixOS/nixpkgs 61a15beb), so the patch
    # fails to apply and the whole hermes-agent closure fails to build.
    # See NousResearch/hermes-agent#154275. Pin hermes-agent's nixpkgs to a
    # revision that still carries patchelf 0.19.2 until upstream guards the
    # override (PR #152542) and we can restore the `follows`.
    hermes-agent.inputs.nixpkgs.url = "github:NixOS/nixpkgs/f9a75f41be3a74eab55d3a7679d34ad6cc0da977";

    spicetify-nix.url = "github:Gerg-L/spicetify-nix";

    zsh-syntax-highlighting.url = "github:zsh-users/zsh-syntax-highlighting/master";
    zsh-syntax-highlighting.flake = false;

    powerlevel10k.url = "github:romkatv/powerlevel10k/master";
    powerlevel10k.flake = false;

    catppuccin-nix-palette.url = "git+https://git.alejandr0angul0.dev/alejandro-angulo/catppuccin-nix-palette?ref=main";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    let
      lib = inputs.nixpkgs.lib;
      namespace = "aa";
      username = "alejandro";
      homeDirectory = "/home/${username}";

      nixpkgsConfig = {
        android_sdk.accept_license = true;
        allowUnfree = true;
      };

      packageDefinitions = pkgs: {
        catppuccin-swaync = pkgs.callPackage ./packages/catppuccin-swaync { };
        catppuccin-waybar = pkgs.callPackage ./packages/catppuccin-waybar { };
        frigate-ssdlite-openvino = pkgs.callPackage ./packages/frigate-ssdlite-openvino { };
        frigate-yolox-tiny = pkgs.callPackage ./packages/frigate-yolox-tiny { };
        teslamate-grafana-dashboards = pkgs.callPackage ./packages/teslamate-grafana-dashboards { };
      };

      packageOverlay = final: prev: {
        ${namespace} = (prev.${namespace} or { }) // packageDefinitions final;
      };

      neovimOverlay = import ./overlays/neovim { inherit (inputs) nixvim; };
      signalDesktopOverlay = import ./overlays/signal-desktop { };
      kernelModuleSigningOverlay = import ./overlays/kernel-module-signing { };
      defaultOverlay = lib.composeManyExtensions [
        packageOverlay
        neovimOverlay
        signalDesktopOverlay
        kernelModuleSigningOverlay
      ];

      collectDefaultModules =
        root:
        let
          collect =
            prefix: dir:
            let
              entries = builtins.readDir dir;
              thisModule =
                if entries ? "default.nix" && entries."default.nix" == "regular" then
                  {
                    ${lib.concatStringsSep "/" prefix} = dir + "/default.nix";
                  }
                else
                  { };
              childModules = lib.mapAttrsToList (
                name: type: if type == "directory" then collect (prefix ++ [ name ]) (dir + "/${name}") else { }
              ) entries;
            in
            lib.foldl' lib.recursiveUpdate thisModule childModules;
        in
        collect [ ] root;

      localNixosModules = collectDefaultModules ./modules/nixos;
      localHomeModules = collectDefaultModules ./modules/home;

      specialArgs = {
        inherit inputs namespace;
      };

      commonNixosModules =
        builtins.attrValues localNixosModules
        ++ (with inputs; [
          agenix.nixosModules.default
          hermes-agent.nixosModules.default
          home-manager.nixosModules.home-manager
          catppuccin.nixosModules.catppuccin
        ]);

      commonHomeModules =
        builtins.attrValues localHomeModules
        ++ (with inputs; [
          catppuccin.homeModules.catppuccin
          spicetify-nix.homeManagerModules.spicetify
        ]);

      baseNixosModule = {
        nixpkgs.config = nixpkgsConfig;
        nixpkgs.overlays = [ defaultOverlay ];

        home-manager.useGlobalPkgs = true;
        home-manager.sharedModules = commonHomeModules;
      };

      mkHomeModule = homePath: {
        ${namespace}.home.extraOptions = {
          imports = [ homePath ];
          home.username = username;
          home.homeDirectory = homeDirectory;
        };
      };

      # Additional home-manager users beyond the host's primary user
      # (${username}). Unlike `mkHomeModule`, these bypass `aa.home` (whose
      # options are aliased onto the primary user only) and populate
      # `home-manager.users.<name>` directly.
      mkExtraHome =
        {
          user,
          path,
          stateVersion ? "25.11",
        }:
        {
          home-manager.users.${user} = {
            imports = [ path ];
            home.username = user;
            home.homeDirectory = "/home/${user}";
            home.stateVersion = stateVersion;
            xdg.enable = true;
          };
        };

      mkNixosConfiguration =
        {
          system,
          hostPath,
          homePath,
          extraHomes ? [ ],
        }:
        inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = specialArgs // {
            inherit system;
          };
          modules =
            commonNixosModules
            ++ [
              baseNixosModule
              {
                home-manager.extraSpecialArgs = specialArgs // {
                  inherit system;
                };
              }
              (mkHomeModule homePath)
            ]
            ++ map mkExtraHome extraHomes
            ++ [ hostPath ];
        };

      mkHomeConfiguration =
        {
          system,
          homePath,
        }:
        inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = import inputs.nixpkgs {
            inherit system;
            config = nixpkgsConfig;
            overlays = [ defaultOverlay ];
          };
          extraSpecialArgs = specialArgs // {
            inherit system;
          };
          modules = commonHomeModules ++ [
            homePath
            {
              home.username = username;
              home.homeDirectory = homeDirectory;
            }
          ];
        };

      helpers = import ./lib/helpers/default.nix { inherit lib; };
    in
    flake-parts.lib.mkFlake { inherit inputs; } (
      { config, ... }:
      {
        imports = [ inputs.git-hooks.flakeModule ];

        systems = [
          "x86_64-linux"
          "aarch64-linux"
        ];

        perSystem =
          {
            config,
            system,
            pkgs,
            ...
          }:
          {
            _module.args.pkgs = import inputs.nixpkgs {
              inherit system;
              config = nixpkgsConfig;
              overlays = [ defaultOverlay ];
            };

            packages = packageDefinitions pkgs;

            devShells.default = config.pre-commit.devShell;

            pre-commit.settings.hooks = {
              trim-trailing-whitespace.enable = true;
              end-of-file-fixer.enable = true;
              check-yaml.enable = true;
              check-added-large-files = {
                enable = true;
                excludes = [ ".*\\.png$" ];
              };
              nixfmt.enable = true;
            };
          };

        flake = {
          lib = lib // helpers;

          overlays = {
            default = defaultOverlay;
            neovim = neovimOverlay;
            signal-desktop = signalDesktopOverlay;
            "package/catppuccin-swaync" = final: prev: {
              ${namespace} = (prev.${namespace} or { }) // {
                catppuccin-swaync = (packageDefinitions final).catppuccin-swaync;
              };
            };
            "package/catppuccin-waybar" = final: prev: {
              ${namespace} = (prev.${namespace} or { }) // {
                catppuccin-waybar = (packageDefinitions final).catppuccin-waybar;
              };
            };
            "package/teslamate-grafana-dashboards" = final: prev: {
              ${namespace} = (prev.${namespace} or { }) // {
                teslamate-grafana-dashboards = (packageDefinitions final).teslamate-grafana-dashboards;
              };
            };
          };

          nixosModules = localNixosModules;
          homeModules = localHomeModules;

          nixosConfigurations = {
            carbon = mkNixosConfiguration {
              system = "x86_64-linux";
              hostPath = ./systems/x86_64-linux/carbon;
              homePath = ./homes/x86_64-linux + "/alejandro@carbon";
            };
            framework = mkNixosConfiguration {
              system = "x86_64-linux";
              hostPath = ./systems/x86_64-linux/framework;
              homePath = ./homes/x86_64-linux + "/alejandro@framework";
            };
            git = mkNixosConfiguration {
              system = "x86_64-linux";
              hostPath = ./systems/x86_64-linux/git;
              homePath = ./homes/x86_64-linux + "/alejandro@git";
            };
            gospel = mkNixosConfiguration {
              system = "x86_64-linux";
              hostPath = ./systems/x86_64-linux/gospel;
              homePath = ./homes/x86_64-linux + "/alejandro@gospel";
              extraHomes = [
                {
                  user = "stream";
                  path = ./homes/x86_64-linux + "/stream@gospel";
                }
              ];
            };
            node = mkNixosConfiguration {
              system = "x86_64-linux";
              hostPath = ./systems/x86_64-linux/node;
              homePath = ./homes/x86_64-linux + "/alejandro@node";
            };
            pi4 = mkNixosConfiguration {
              system = "aarch64-linux";
              hostPath = ./systems/aarch64-linux/pi4;
              homePath = ./homes/aarch64-linux + "/alejandro@pi4";
            };
          };

          homeConfigurations = {
            "alejandro@carbon" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@carbon";
            };
            "alejandro@framework" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@framework";
            };
            "alejandro@git" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@git";
            };
            "alejandro@gospel" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@gospel";
            };
            "alejandro@minimal" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@minimal";
            };
            "alejandro@node" = mkHomeConfiguration {
              system = "x86_64-linux";
              homePath = ./homes/x86_64-linux + "/alejandro@node";
            };
            "alejandro@pi4" = mkHomeConfiguration {
              system = "aarch64-linux";
              homePath = ./homes/aarch64-linux + "/alejandro@pi4";
            };
          };

          deploy.nodes = {
            node = {
              hostname = "192.168.113.13";
              profiles.system = {
                user = "root";
                sshUser = "alejandro";
                path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos config.flake.nixosConfigurations.node;
                sshOpts = [ "-A" ];
              };
            };

            gospel = {
              hostname = "192.168.113.69";
              profiles.system = {
                user = "root";
                sshUser = "alejandro";
                path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos config.flake.nixosConfigurations.gospel;
                sshOpts = [ "-A" ];
              };
            };

            git = {
              hostname = "git.alejandr0angul0.dev";
              profiles.system = {
                user = "root";
                sshUser = "alejandro";
                path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos config.flake.nixosConfigurations.git;
                sshOpts = [ "-A" ];
              };
            };

            pi4 =
              let
                system = "aarch64-linux";
                pkgs = import inputs.nixpkgs { inherit system; };
                deployPkgs = import inputs.nixpkgs {
                  inherit system;
                  overlays = [
                    inputs.deploy-rs.overlays.default
                    (self: super: {
                      deploy-rs = {
                        inherit (pkgs) deploy-rs;
                        lib = inputs.deploy-rs.lib;
                      };
                    })
                  ];
                };
              in
              {
                hostname = "192.168.113.42";
                profiles.system = {
                  user = "root";
                  sshUser = "alejandro";
                  path = deployPkgs.deploy-rs.lib.aarch64-linux.activate.nixos config.flake.nixosConfigurations.pi4;
                  remoteBuild = true;
                };
              };
          };

          domains = helpers.getDomainsPerHost [
            "gospel"
            "node"
            "pi4"
          ] config.flake.nixosConfigurations;
        };
      }
    );
}
