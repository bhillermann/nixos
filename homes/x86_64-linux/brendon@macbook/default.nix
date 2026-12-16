{
  lib,
  pkgs,
  inputs,
  config,
  ...
}:

{
  imports = [
    ../brendon/core.nix
  ];

  home.packages = with pkgs; [
    nodejs_24
  ];

  # enable core cli packages and settings
  core.enable = true;

  stylix.targets.starship.enable = false;
  stylix.fonts.monospace = {
    package = pkgs.nerd-fonts.jetbrains-mono;
    name = "JetBrainsMono Nerd Font";
  };

  programs.kitty.enable = true;
  programs.alacritty.enable = true;

  # enable extra dev packages and settings
  dev.enable = true;
  programs.claude-code.enable = true;
  gsd-browser.enable = true;
  # Personal Claude Code settings.
  programs.claude-code.settings = {
    model = "claude-opus-4-6[1m]";
    statusLine = {
      type = "command";
      command = "bash ${config.home.homeDirectory}/.claude/statusline-command.sh";
    };
    tui = "fullscreen";
    enabledPlugins = {
      "statusline@cc-marketplace" = true;
    };
  };

  # enable nixvim
  nixvim.enable = true;

  # Enable vscode-server for this user
  vscode-server.enable = false;

  # This value determines the home Manager release that your
  # configuration is compatible with. This helps avoid breakage
  # when a new home Manager release introduces backwards
  # incompatible changes.
  #
  # You can update home Manager without changing this value. See
  # the home Manager release notes for a list of state version
  # changes in each release.
  home.stateVersion = "26.05";

  # Let home Manager install and manage itself.
  programs.home-manager.enable = true;
}
