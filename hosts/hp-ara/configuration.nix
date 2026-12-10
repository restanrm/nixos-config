{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ../../modules/system/common
    ../../modules/system/work
  ];

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Networking
  networking.hostName = "laptop-ara";
  networking.networkmanager.enable = true;

  # Correctif pour xdg.portal + Home Manager
  environment.pathsToLink = ["/share/applications" "/share/xdg-desktop-portal"];

  # Localization
  time.timeZone = "Europe/Paris";
  i18n.defaultLocale = "fr_FR.UTF-8"; # Optionnel: passage en français par défaut

  # Hardware
  hardware.bluetooth.enable = true;
  hardware.graphics.enable = true;
  hardware.graphics.enable32Bit = true;
  console.useXkbConfig = true;

  # Graphical Login Manager with Tuigreet
  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --cmd start-hyprland";
        user = "greeter";
      };
    };
  };

  # Nix Settings
  nix.settings.experimental-features = ["flakes nix-command"];
  nix.settings.download-buffer-size = 536870912; # 512MB
  nix.gc = {
    # Keep recovery generations until the staged migration is accepted.
    automatic = false;
    dates = "weekly";
    options = "--delete-older-than 15d";
  };

  # X11 / Keymap
  services.xserver.xkb.layout = "fr";
  services.xserver.xkb.variant = "bepo";
  services.printing.enable = true;

  # User Configuration
  users.users.nrm = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    shell = pkgs.zsh; # Définit ZSH comme shell par défaut au niveau système
  };

  # System Packages (Minimal)
  environment.systemPackages = with pkgs; [
    neovim # Gardé en système pour les réparations d'urgence
    remmina
    wget
    curl
    git
    inputs.nixpkgs-codex.legacyPackages.${stdenv.hostPlatform.system}.codex
  ];

  programs.zsh.enable = true;
  # Oh My Zsh initializes completion after adding its plugins to fpath.
  programs.zsh.enableGlobalCompInit = false;
  programs.dconf.enable = true;
  # xdg-document-portal needs the fusermount3 security wrapper.
  programs.fuse.enable = true;

  # Security & Management
  nixpkgs.config.allowUnfree = true;
  system.autoUpgrade = {
    # Resume only after both upgrade stages have been accepted.
    enable = false;
    allowReboot = false;
  };

  system.stateVersion = "26.05";
}
