{
  lib,
  config,
  pkgs,
  namespace,
  ...
}:
let
  inherit (lib) mkEnableOption;
  inherit (pkgs) tmuxPlugins;

  cfg = config.${namespace}.apps.tmux;

  # List git worktrees for the repo containing the given directory and connect
  # to the selected one via sesh.
  seshWorktreePicker = pkgs.writeShellScriptBin "sesh-worktree-picker" ''
    set -e
    cd "$1" || exit 1
    worktrees=$(${pkgs.git}/bin/git worktree list 2>/dev/null | ${pkgs.gawk}/bin/awk '{print $1}') || true
    [ -z "$worktrees" ] && exit 0
    selected=$(echo "$worktrees" | ${pkgs.fzf}/bin/fzf-tmux -p 80%,60%) || true
    [ -n "$selected" ] && ${pkgs.sesh}/bin/sesh connect "$selected"
  '';
in
{
  options.${namespace}.apps.tmux = {
    enable = mkEnableOption "tmux";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ seshWorktreePicker ];

    programs.sesh = {
      enable = true;
      settings = {
        default_session = {
          preview_command = "${pkgs.eza}/bin/eza --all --git --icons --color=always {}";
        };
        picker = {
          show_icons = true;
          preview = true;
        };
        sort_order = [
          "running"
          "config"
          "zoxide"
        ];
      };
    };

    catppuccin.tmux = {
      enable = true;
      extraConfig = ''
        set -g @catppuccin_window_status_style "rounded"

        set -g status-right-length 100
        set -g status-left-length 100
        set -g status-left ""
        set -g status-right "#{E:@catppuccin_status_application}"
        set -ag status-right "#{E:@catppuccin_status_session}"
        set -ag status-right "#{E:@catppuccin_status_host}"
      '';
    };

    programs.tmux = {
      enable = true;

      baseIndex = 1;
      keyMode = "vi";
      newSession = true;
      sensibleOnTop = true;
      terminal = "tmux-256color";

      plugins = [
        tmuxPlugins.open
        tmuxPlugins.pain-control
        tmuxPlugins.tmux-fzf
        tmuxPlugins.vim-tmux-navigator
      ];

      extraConfig = ''
        # Enable extended keys so modified Enter keys work correctly in apps
        # like pi
        set -g extended-keys on
        set -g extended-keys-format csi-u

        # Scrolling with mouse wheel scrolls output instead of previous commands
        setw -g mouse on

        # Open panes in the same directory
        bind c new-window -c "#{pane_current_path}"
        bind '"' split-window -c "#{pane_current_path}"
        bind % split-window -h -c "#{pane_current_path}"

        # Jump between git worktrees of the current repo
        bind C-o run-shell "${seshWorktreePicker}/bin/sesh-worktree-picker '#{pane_current_path}'"

      ''
      + lib.strings.optionalString config.programs.lazygit.enable ''
        # Open lazygit in a popup
        # Spins up a new session with a '-lg' suffix (hitting the shortcut
        # toggles between attaching and detaching)
        bind C-g if-shell "[[ $(tmux display-message -p '#S') == *-lg ]]" {
          detach-client
        } {
          display-popup -h 90% -w 90% -d "#{pane_current_path}" -E "tmux new-session -A -s $(tmux display-message -p '#S')-lg -c '#{pane_current_path}' ${pkgs.lazygit}/bin/lazygit"
        }
      ''
      + lib.strings.optionalString config.programs.btop.enable ''
        # Open btop in a popup
        # Spins up a new session named `btop` (hitting the shortcut
        # toggles between attaching and detaching)
        # NOTE: This overrides the default C-t shortcut (shows time by default)
        bind C-t if-shell "[[ $(tmux display-message -p '#S') == btop ]]" {
          detach-client
        } {
          display-popup -h 90% -w 90% -E "tmux new-session -A -s btop ${pkgs.btop}/bin/btop"
        }
      ''
      + lib.strings.optionalString config.programs.yazi.enable ''
        # Open yazi in a popup
        # Spins up a new session with a '-yazi' suffix (hitting the shortcut
        # toggles between attaching and detaching)
        bind C-y if-shell "[[ $(tmux display-message -p '#S') == *-yazi ]]" {
          detach-client
        } {
          display-popup -h 90% -w 90% -E "tmux new-session -A -s $(tmux display-message -p '#S')-yazi ${pkgs.yazi}/bin/yazi"
        }
      '';
    };

  };
}
