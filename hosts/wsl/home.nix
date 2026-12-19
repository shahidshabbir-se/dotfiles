#  ███╗   ██╗██╗██╗  ██╗    ██╗    ██╗███████╗██╗
#  ████╗  ██║██║╚██╗██╔╝    ██║    ██║██╔════╝██║
#  ██╔██╗ ██║██║ ╚███╔╝     ██║ █╗ ██║███████╗██║
#  ██║╚██╗██║██║ ██╔██╗     ██║███╗██║╚════██║██║
#  ██║ ╚████║██║██╔╝ ██╗    ╚███╔███╔╝███████║███████╗
#  ╚═╝  ╚═══╝╚═╝╚═╝  ╚═╝     ╚══╝╚══╝ ╚══════╝╚══════╝
#  https://github.com/shahidshabbir-se/dotfiles

{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  username = "shahid";
  homeDirectory = "/home/${username}";
  dotfilesDirectory = "${homeDirectory}/dotfiles";

  userGmail = "shahidshabbirse@gmail.com";
  userGithub = "shahidshabbir-se";

  inherit (config.lib.file) mkOutOfStoreSymlink;

  commonPackages = import ../../modules/pkgs/common.nix { inherit pkgs; };
  npmGlobal = "${homeDirectory}/.npm-global";

  initCLIProxyAPI = pkgs.writeShellScript "init-cliproxyapi" ''
    set -eu
    export PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.openssl ]}
    umask 077

    dir="$HOME/.config/cliproxyapi"
    cfg="$dir/config.yaml"
    if [ -e "$cfg" ] || [ -L "$cfg" ]; then
      exit 0
    fi

    mkdir -p -- "$dir/auth"
    key=$(openssl rand -hex 32)
    tmp=$(mktemp "$dir/.config.XXXXXX")
    trap 'rm -f -- "$tmp"' EXIT
    cat > "$tmp" <<EOF
    host: "127.0.0.1"
    port: 8317
    auth-dir: "$dir/auth"
    api-keys:
      - "$key"
    remote-management:
      allow-remote: false
      secret-key: ""
    EOF
    ln -T -- "$tmp" "$cfg" || test -f "$cfg"
  '';
in
{
  imports = [
    ../../modules/cliproxyapi.nix
    ../../modules/session-paths.nix
  ];

  systemd.user.services.cliproxyapi.Service = {
    ExecStartPre = "${initCLIProxyAPI}";
    UMask = "0077";
  };

  nixpkgs.config.allowUnfree = true;

  home = {
    inherit username homeDirectory;
    stateVersion = "24.05";

    packages =
      commonPackages
      ++ [ inputs.home-manager.packages.${pkgs.stdenv.hostPlatform.system}.home-manager ]
      ++ (with pkgs; [
        bun
        chromium
        superfile
        neovim
        nodejs_24
        unzip
        zip
      ]);

    file = {
      ".p10k.zsh".source = ../../config/p10k.zsh;
      ".npmrc".text = ''
        prefix=${npmGlobal}
      '';
      "${npmGlobal}/.keep".text = "";
    };
  };

  xdg = {
    enable = true;
    configFile.nvim.source = mkOutOfStoreSymlink "${dotfilesDirectory}/config/nvim";
  };

  programs = {
    git = import ../../modules/git.nix {
      inherit
        config
        pkgs
        homeDirectory
        userGmail
        userGithub
        ;
    };
    delta = import ../../modules/delta.nix { inherit pkgs; };
    zsh =
      import ../../modules/zsh.nix {
        inherit config pkgs lib;
        browser = "xdg-open";
      }
      // {
        dotDir = config.home.homeDirectory;
        shellAliases =
          (import ../../modules/zsh.nix {
            inherit config pkgs lib;
            browser = "xdg-open";
          }).shellAliases
          // {
            hms = "~/dotfiles/scripts/bootstrap-wsl.sh --linux";
          };
      };
    tmux = import ../../modules/tmux.nix { inherit config pkgs lib; };
    bat = import ../../modules/bat.nix { inherit pkgs lib; };
    fzf = (import ../../modules/fzf.nix { inherit pkgs; }) // {
      # Atuin owns Ctrl+R in Zsh.
      historyWidget.zsh.command = "";
    };
    zoxide = import ../../modules/zoxide.nix;
    atuin = import ../../modules/atuin.nix { inherit pkgs; };
  };
}
