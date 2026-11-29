{ inputs, config, pkgs, lib, ghostty, unstable-pkgs, ... }:
let
  tmuxDir = ../../../tmux;
  tmuxScriptEntries =
    let
      files = builtins.readDir tmuxDir;
      isScript = name: type:
        type == "regular" &&
        (lib.hasSuffix ".tmux.sh" name || name == "tmoxpen.sh");
    in
      lib.mapAttrs' (name: _:
        lib.nameValuePair ".tmux/${name}" {
          source = "${tmuxDir}/${name}";
          executable = true;
        }
      ) (lib.filterAttrs isScript files);
in
{
  imports = [
    ./modules/shell.nix
    ./modules/neovim.nix
    ./modules/dns_resolver.nix
    ./modules/tmux.nix
    ./modules/syncthing.nix
    #./modules/docs-sync.nix
    ./modules/theming.nix
    ./modules/git.nix
    ./modules/window_manager.nix
    ./modules/document_viewer.nix
    ./modules/ai-support.nix
    ./modules/obs.nix
    # ./modules/cura.nix
    # ./modules/ghostty.nix
  ];
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "cris";
  home.homeDirectory = "/home/cris";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "25.05"; # Please read the comment before changing.

  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = with pkgs; [
    # # Adds the 'hello' command to your environment. It prints a friendly
    # # "Hello, world!" when run.
    #pkgs.hello
    #nixvim
    ripgrep
    ffmpeg
    yt-dlp
    nodePackages_latest.nodejs
    scrcpy
    telegram-desktop

    android-udev-rules

    libreoffice
    # # It is sometimes useful to fine-tune packages, for example, by applying
    # # overrides. You can do that directly here, just don't forget the
    # # parentheses. Maybe you want to install Nerd Fonts with a limited number of
    # # fonts?

    # # You can also create simple shell scripts directly inside your
    # # configuration. For example, this adds a command 'my-hello' to your
    # # environment:
    # (pkgs.writeShellScriptBin "my-hello" ''
    #   echo "Hello, ${config.home.username}!"
    # '')

     # ghostty.${system}.default
     ghostty.packages.x86_64-linux.default

     helix

     yazi
  ];

  # Home Manager is pretty good at managing dotfiles. The primary way to manage
  # plain files is through 'home.file'.
  home.file = {
    # # Building this configuration will create a copy of 'dotfiles/screenrc' in
    # # the Nix store. Activating the configuration will then make '~/.screenrc' a
    # # symlink to the Nix store copy.
    # ".screenrc".source = dotfiles/screenrc;

    # # You can also set the file content immediately.
    # ".gradle/gradle.properties".text = ''
    #   org.gradle.console=verbose
    #   org.gradle.daemon.idletimeout=3600000
    # '';

    "Cargo.toml" = {
      source = "${config.home.homeDirectory}/.dotfiles/Rust/Cargo.toml";
      target = "${config.home.homeDirectory}/Cargo.toml";
    };
    "i3" = {
      source = "${config.home.homeDirectory}/.dotfiles/i3/.config/i3/config";
      target = "${config.home.homeDirectory}/.config/i3/config";
    };
    "scripts" = {
      source = "${config.home.homeDirectory}/.dotfiles/Scripts/scripts";
      target = "${config.home.homeDirectory}/scripts";
    };
  } // tmuxScriptEntries;


  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  /etc/profiles/per-user/cris/etc/profile.d/hm-session-vars.sh
  #

  # Let Home Manager install and manage itself.
  programs.home-manager.enable = true;

  nix.package = pkgs.nix;
  nix.settings = {
    substituters = [
      "https://cache.nixos.org"
      "https://ghostty.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "ghostty.cachix.org-1:f/lsUmPhTI9HqRKtaHBY/mI177ORCxH0mZp88YtoJ6k="
    ];
  };
}
