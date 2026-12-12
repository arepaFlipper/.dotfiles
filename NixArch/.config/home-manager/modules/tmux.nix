{ config, lib, pkgs, ... }:

with lib;

let

  defaultKeyMode = "vim";
  defaultResize = 5;
  defaultShortcut = "b";
  defaultTerminal = "screen";
  defaultShell = "zsh";

  boolToStr = value: if value then "on" else "off";

  tmuxConf = ''
    source $HOME/.dotfiles/tmux/.tmux.conf
  '';


in {

  #home.file.".tmux.conf".source = ../../../../tmux/.tmux.conf;
  programs.tmux = {
    enable = true;
    mouse = true;
    keyMode = "vi";
    extraConfig = ''
      # Gruvbox Dark theme: TMUX_CONF_LOCAL only gets set to the framework's
      # default ($TMUX_CONF.local) if it isn't already set, so pointing it at
      # our own file here overrides just the theme. Other machines use their
      # own theme file (e.g. dracula, everforest, catppuccin) the same way.
      set-environment -g TMUX_CONF_LOCAL "$HOME/.dotfiles/tmux/gruvbox.tmux.conf.local"
      source $HOME/.dotfiles/tmux/.tmux.conf

      # Must come after the source above, so the framework cannot override it.
      #
      # tmux's default is `external`, which lets tmux emit OSC 52 for its own
      # copy-mode buffers but *discards* OSC 52 written by an application. That
      # is precisely the asymmetry that made tmux copy work on this host while
      # nvim's yank vanished: nvim is an application. `on` keeps the former and
      # adds the latter. See NixArch/CLIPBOARD.md and modules/neovim.nix --
      # the clipboard provider there depends on this being `on`.
      set -g set-clipboard on
    '';

  };
}
