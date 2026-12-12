{ config, pkgs, inputs, lib, unstable-pkgs, ... }:

{
  # Add packages you want in your shell
  nixpkgs.config.allowUnfree = true;
  home.packages = with pkgs; [
    codex
    unstable-pkgs.claude-code
    unstable-pkgs.antigravity-cli

    # Stable, not unstable, and deliberately so: this is the package that was
    # wedging every `home-manager switch` on this host.
    #
    # unstable pins opencode 2.2.5, which Hydra has not built -- cache.nixos.org
    # 404s on both it and its `opencode-node_modules` FOD. So every switch had
    # to run its `bun install` of 1338 packages locally: ~10 minutes when it
    # worked, and before `build-dir = /var/tmp` it simply died of ENOSPC on the
    # 2.9G /tmp tmpfs, taking home-manager-path and the whole generation with
    # it (see NixArch/CLIPBOARD.md).
    #
    # nixpkgs 26.11 has opencode 2.3.0 -- *newer* than unstable's -- and it is
    # in the binary cache. Download instead of build, and a more recent version
    # for the trouble. Only move this back to unstable if stable falls behind,
    # and check `cache.nixos.org/<hash>.narinfo` before you do.
    opencode
  ];

  home.file."opencode.config" = {
    source = "${config.home.homeDirectory}/.dotfiles/opencode/.config/opencode/opencode.jsonc";
    target = "${config.home.homeDirectory}/.config/opencode/opencode.jsonc";
  };
  home.file."opencode.tui" = {
    source = "${config.home.homeDirectory}/.dotfiles/opencode/.config/opencode/tui.json";
    target = "${config.home.homeDirectory}/.config/opencode/tui.json";
  };
}

