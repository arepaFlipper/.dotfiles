{ config, pkgs, unstable, nixvim, ... }:
let
  unstable = import <nixos-unstable> { config = { allowUnfree = true; }; };
in
{
  home.packages = with pkgs; [
    neovim-unwrapped
    gcc
    gnumake
    xclip # clipboard provider for bvim (see xdg.configFile below)
  ];

  programs.neovim = {
    enable = true;
    package = pkgs.neovim-unwrapped;
    defaultEditor = true;
    extraPackages = [
      pkgs.gcc
      pkgs.vimPlugins.nvim-treesitter
    ];
  };

  # OS-specific clipboard config, sourced by bvim's lua/config/options.lua.
  # NixArch: without this, no clipboard tool is installed, so Neovim falls back
  # to auto-detection and picks the tmux provider (because $TMUX is set) —
  # which only reaches tmux's paste buffer, not the X clipboard.
  #
  # `env -u LD_LIBRARY_PATH` is load-bearing. Nix dev shells (e.g. the qmk one)
  # prepend their own lib dirs to LD_LIBRARY_PATH, and those override a Nix
  # binary's RPATH. A shell carrying systemd-261.2 (built against glibc-2.42)
  # makes anything from the pinned glibc-2.40 nixpkgs die with
  # "GLIBC_ABI_GNU2_TLS not found" — same class of bug as ghostty, qutebrowser
  # and polybar on this machine. Clearing it lets xclip use its own RPATH.
  xdg.configFile."bvim-local/clipboard.lua".text = ''
    vim.g.clipboard = {
      name = "xclip",
      copy = {
        ["+"] = { "env", "-u", "LD_LIBRARY_PATH", "xclip", "-selection", "clipboard" },
        ["*"] = { "env", "-u", "LD_LIBRARY_PATH", "xclip", "-selection", "primary" },
      },
      paste = {
        ["+"] = { "env", "-u", "LD_LIBRARY_PATH", "xclip", "-selection", "clipboard", "-o" },
        ["*"] = { "env", "-u", "LD_LIBRARY_PATH", "xclip", "-selection", "primary", "-o" },
      },
      cache_enabled = 0,
    }
    vim.opt.clipboard = "unnamedplus"
  '';

  # OS-specific plugin overrides, sourced by bvim's lua/config/lazy.lua.
  # NixArch: use the gruvbox colorscheme instead of LazyVim's tokyonight default.
  xdg.configFile."bvim-local/plugins.lua".text = ''
    return {
      { "ellisonleao/gruvbox.nvim", priority = 1000, lazy = false, opts = {} },
      { "LazyVim/LazyVim", opts = { colorscheme = "gruvbox" } },
    }
  '';

  home.sessionVariables = {
    LUA_PATH = "${pkgs.luarocks-nix}/share/lua/5.1/?.lua;;";
    LUA_CPATH = "${pkgs.luarocks-nix}/lib/lua/5.1/?.so;;";
  };

  home.activation = {
    init = ''
      #luarocks install --local neovim
    '';
  };

}

