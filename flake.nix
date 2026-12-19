# ███╗   ██╗██╗██╗  ██╗    ███████╗██╗      █████╗ ██╗  ██╗███████╗
# ████╗  ██║██║╚██╗██╔╝    ██╔════╝██║     ██╔══██╗██║ ██╔╝██╔════╝
# ██╔██╗ ██║██║ ╚███╔╝     █████╗  ██║     ███████║█████╔╝ █████╗
# ██║╚██╗██║██║ ██╔██╗     ██╔══╝  ██║     ██╔══██║██╔═██╗ ██╔══╝
# ██║ ╚████║██║██╔╝ ██╗    ██║     ███████╗██║  ██║██║  ██╗███████╗
# ╚═╝  ╚═══╝╚═╝╚═╝  ╚═╝    ╚═╝     ╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝
# https://github.com/shahidshabbir-se/dotfiles

{
  description = "My NixOS, macOS, and WSL configurations";

  # ───────────────────────────────────────────────
  # ▶ Inputs
  # ───────────────────────────────────────────────
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hex = {
      url = "github:anomalyco/hex";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    zen-browser.url = "github:0xc000022070/zen-browser-flake";

    qylock = {
      url = "github:Darkkal44/qylock";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    omashell = {
      url = "github:shahidshabbir-se/omashell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # macOS
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";

    herdr.url = "github:herdrdev/herdr";

    llm-agents.url = "github:numtide/llm-agents.nix";

    terminal-browser-qa-walk = {
      url = "github:vedovato/terminal-browser-qa-walk";
      flake = false;
    };
  };

  # ───────────────────────────────────────────────
  # ▶ Outputs
  # ───────────────────────────────────────────────
  outputs =
    inputs@{
      self,
      nixpkgs,
      home-manager,
      spicetify-nix,
      nix-darwin,
      nix-homebrew,
      zen-browser,
      qylock,
      herdr,
      ...
    }:
    let
      inherit (nixpkgs) lib;

      # ───────────────────────────────────────────────
      # ▶ System Constants
      # ───────────────────────────────────────────────
      systems = {
        linux = "x86_64-linux";
        darwin = "aarch64-darwin";
      };

      user = "shahid";
      darwinHost = "mini";

      # ───────────────────────────────────────────────
      # ▶ Device Profiles
      # ───────────────────────────────────────────────
      loadDisplayProfile = path: connector:
        let
          profile = builtins.fromJSON (builtins.readFile path);
          valid = with builtins;
            isAttrs profile
            && (profile.version or null) == 1
            && (profile.connector or null) == connector
            && isInt (profile.width or null) && profile.width > 0
            && isInt (profile.height or null) && profile.height > 0
            && (isInt (profile.refreshRate or null) || isFloat (profile.refreshRate or null))
            && profile.refreshRate > 0
            && (isInt (profile.scale or null) || isFloat (profile.scale or null))
            && profile.scale > 0
            && elem (profile.transform or 0) [ 0 1 2 3 ];
        in
          if valid then builtins.removeAttrs profile [ "version" "exactRule" ]
          else throw "Invalid display profile: ${toString path}";

      devices = {
        thinkpad-e14 = {
          name = "ThinkPad E14";
          type = "laptop";

          power = {
            acProfile = "performance";
            batteryProfile = "power-saver";
            hibernateDelay = "2h";
            resumeDevice = "/dev/disk/by-uuid/7764b75a-54d9-4185-b3aa-afad7c46271e";
            chargeEndThreshold = 80;

            idle = {
              battery = {
                lockAndDisplayOff = 300;
                sleep = 900;
              };
              ac = {
                lockAndDisplayOff = 600;
                sleep = 1800;
              };
            };
          };

          displayProfile = "hosts/nix/comet/display.json";
          display = loadDisplayProfile ./hosts/nix/comet/display.json "eDP-1";

          fontSize = 12.0;
        };

        pc = {
          name = "workstation";
          type = "desktop";
          gpu.vendor = "nvidia";

          power = {
            acProfile = "performance";
            hibernateDelay = "2h";
            resumeDevice = "/dev/disk/by-uuid/a0bafec0-8980-4f08-a450-32c8f13f43d2";

            idle = {
              lock = 600;
              displayOff = 900;
              sleep = 1800;
            };
          };

          displayProfile = "hosts/nix/pulsar/display.json";
          display = loadDisplayProfile ./hosts/nix/pulsar/display.json "DP-4";

          # HDR luminance tuning: https://github.com/hyprwm/Hyprland/discussions/14682
          # Panel-reported values (drm_info | grep -i luminance):
          #   Max display mastering luminance: 417 cd/m²
          #   Min display mastering luminance: 0.0108 cd/m²
          #   Max content light level (MaxCLL): 417 cd/m²
          hdr = {
            cm = "hdredid";
            # Brightness dial — safe to raise; keep sdrMaxLuminance at panel peak.
            sdrBrightness = 0.70;
            sdrSaturation = 1.0;
            sdrMaxLuminance = 417;
            sdrMinLuminance = 0.0108;
            # HDR metadata: match the panel's actual reported capabilities.
            minLuminance = 0.0108;
            maxAvgLuminance = 417;
            maxLuminance = 417;
          };

          fontSize = 14.0;
        };

        mac-mini = {
          name = "Mac Mini M4";
          type = "desktop";

          display = {
            connector = "DP-4";
            width = 3440;
            height = 1440;
            scale = 1.0;
            refreshRate = 250;
          };

          fontSize = 14.0;
        };
      };

      # ───────────────────────────────────────────────
      # ▶ Package Sets
      # ───────────────────────────────────────────────
      pkgsDarwin = import nixpkgs {
        system = systems.darwin;
        config.allowUnfree = true;
      };

      # ───────────────────────────────────────────────
      # ▶ Shared Home Manager Config
      # ───────────────────────────────────────────────
      mkHomeManagerConfig =
        {
          device,
          homeFile,
          extraSharedModules ? [ ],
        }:
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;

            extraSpecialArgs = {
              inherit inputs device;
            };

            sharedModules = [
              inputs.spicetify-nix.homeManagerModules.default
            ]
            ++ extraSharedModules;

            users.${user} = import homeFile;
          };
        };

      # ───────────────────────────────────────────────
      # ▶ NixOS Helper
      # ───────────────────────────────────────────────
      mkNixos =
        {
          hostName,
          device,
          hardwareConfig,
        }:
        lib.nixosSystem {
          system = systems.linux;

          specialArgs = {
            inherit inputs device user;
          };

          modules = [
            hardwareConfig
            ./configuration.nix
            { networking.hostName = hostName; }

            qylock.nixosModules.default
            home-manager.nixosModules.home-manager

            (mkHomeManagerConfig {
              inherit device;
              homeFile = ./hosts/nix/home.nix;
              extraSharedModules = [
                inputs.omashell.homeManagerModules.default
              ];
            })
          ];
        };

      # ───────────────────────────────────────────────
      # ▶ macOS Application Aliases
      # ───────────────────────────────────────────────
      darwinAliasPackages = with pkgsDarwin; [
        mkalias
      ];

      darwinAppAliasEnv = pkgsDarwin.buildEnv {
        name = "system-applications";
        paths = darwinAliasPackages;
        pathsToLink = [ "/Applications" ];
      };

      darwinApplicationAliasesScript = pkgsDarwin.lib.mkForce ''
        echo "setting up /Applications..." >&2

        rm -rf /Applications/Nix\ Apps
        mkdir -p /Applications/Nix\ Apps

        find ${darwinAppAliasEnv}/Applications -maxdepth 1 -type l -exec readlink '{}' + |
        while read -r src; do
          app_name=$(basename "$src")
          echo "copying $src" >&2
          ${pkgsDarwin.mkalias}/bin/mkalias "$src" "/Applications/Nix Apps/$app_name"
        done
      '';

      # ───────────────────────────────────────────────
      # ▶ macOS Helper
      # ───────────────────────────────────────────────
      mkDarwin =
        {
          hostName,
          device,
        }:
        nix-darwin.lib.darwinSystem {
          system = systems.darwin;

          modules = [
            {
              nixpkgs.hostPlatform = systems.darwin;
              nixpkgs.config.allowUnfree = true;

              # ───────────────────────────────────────────────
              # ▶ Core macOS System Config
              # ───────────────────────────────────────────────
              system = {
                primaryUser = user;

                defaults = {
                  dock = {
                    autohide = true;

                    persistent-apps = [
                      "/System/Applications/Apps.app"
                      # "/System/Applications/Launchpad.app"
                      "/System/Applications/System Settings.app"

                      "/Applications/Microsoft Excel.app"
                      "/Applications/Microsoft PowerPoint.app"
                      "/Applications/Microsoft Word.app"
                      "/Applications/WhatsApp.app"
                      "/Applications/Obsidian.app"
                      "/Applications/VLC.app"
                      "/Applications/Docker.app"
                      "/Applications/Xcode.app"
                      "/Applications/Zen.app"

                      "/Users/${user}/Applications/Home Manager Apps/Spotify.app"

                      "${pkgsDarwin.ghostty-bin}/Applications/Ghostty.app"
                    ];
                  };

                  finder.FXPreferredViewStyle = "clmv";

                  loginwindow.GuestEnabled = false;

                  NSGlobalDomain = {
                    AppleICUForce24HourTime = false;
                    AppleInterfaceStyle = "Dark";
                    KeyRepeat = 2;
                  };
                };

                activationScripts.applications.text = darwinApplicationAliasesScript;

                configurationRevision = self.rev or self.dirtyRev or null;

                stateVersion = 6;
              };

              # ───────────────────────────────────────────────
              # ▶ macOS User
              # ───────────────────────────────────────────────
              users.users.${user} = {
                home = "/Users/${user}";
                shell = pkgsDarwin.zsh;
              };

              # ───────────────────────────────────────────────
              # ▶ Fonts
              # ───────────────────────────────────────────────
              fonts.packages = with pkgsDarwin; [
                nerd-fonts.jetbrains-mono
                nerd-fonts.lilex
              ];

              # ───────────────────────────────────────────────
              # ▶ Homebrew
              # ───────────────────────────────────────────────
              homebrew = {
                enable = true;

                taps = [ ];

                brews = [
                  # "cliproxyapi"
                  "libpq"
                ];

                casks = [
                  "qbittorrent"
                  "notunes"
                  "tailscale-app"
                  "betterdisplay"
                  "raycast"
                  "whatsapp"
                  "obsidian"
                  "karabiner-elements"
                  "protonvpn"
                  "zen"
                  "google-chrome"
                  "vlc"
                  "docker-desktop"
                  "camo-studio"
                ];

                masApps = {
                  # Xcode = 497799835;
                };

                onActivation.cleanup = "zap";
              };

              # ───────────────────────────────────────────────
              # ▶ Nix Settings
              # ───────────────────────────────────────────────
              nix.settings.experimental-features = [
                "nix-command"
                "flakes"
              ];
            }

            # Home Manager
            home-manager.darwinModules.home-manager

            (mkHomeManagerConfig {
              inherit device;
              homeFile = ./hosts/mac/home.nix;
            })

            # Nix Homebrew
            nix-homebrew.darwinModules.nix-homebrew

            {
              nix-homebrew = {
                enable = true;
                inherit user;
                autoMigrate = true;
              };
            }
          ];
        };

    in
    {
      # ───────────────────────────────────────────────
      # ▶ Linux: NixOS Hosts
      # ───────────────────────────────────────────────
      nixosConfigurations = {
        laptop = mkNixos {
          hostName = "comet";
          device = devices.thinkpad-e14;
          hardwareConfig = ./hardware-laptop.nix;
        };

        pc = mkNixos {
          hostName = "pulsar";
          device = devices.pc;
          hardwareConfig = ./hardware-pc.nix;
        };
      };

      # ───────────────────────────────────────────────
      # ▶ macOS: Darwin Hosts
      # ───────────────────────────────────────────────
      darwinConfigurations.${darwinHost} = mkDarwin {
        hostName = darwinHost;
        device = devices.mac-mini;
      };

      darwinPackages = self.darwinConfigurations.${darwinHost}.pkgs;

      # ───────────────────────────────────────────────
      # ▶ WSL: Standalone Home Manager
      # ───────────────────────────────────────────────
      homeConfigurations.wsl = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.${systems.linux};
        extraSpecialArgs = { inherit inputs; };
        modules = [ ./hosts/wsl/home.nix ];
      };

      packages.${systems.linux}.home-manager = home-manager.packages.${systems.linux}.home-manager;
    };
}
