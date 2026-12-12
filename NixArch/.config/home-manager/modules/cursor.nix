{ config, pkgs, ... }:
{
  gtk.enable = true;

  home.pointerCursor = {
    enable = true;
    name = "catppuccin-frappe-yellow-cursors";
    package = pkgs.catppuccin-cursors;
    size = 40;
  };


}
