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
    inputs.noctalia.homeModules.default
    inputs.umbriel.homeModules.default
  ];

  home.packages = with pkgs; [
    nodejs_24
    fuzzel
    playerctl
    brightnessctl
    stremio-linux-shell
    darktable
    rapidraw
    vlc
    mpv
    thunar
    ristretto
    calibre
    wtype
  ];

  # enable core cli packages and settings
  core.enable = true;

  programs.kitty.enable = true;
  programs.alacritty.enable = true;

  # enable extra dev packages and settings
  dev.enable = true;
  programs.claude-code.enable = true;
  gsd-browser.enable = true;
  gsd-core.claude-code.enable = true;

  # Personal Claude Code settings.
  programs.claude-code.settings = {
    model = "opus";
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

  home.pointerCursor = {
    name = "Adwaita";
    package = pkgs.adwaita-icon-theme;
    size = 32;
    gtk.enable = true;
  };

  stylix.targets.starship.enable = false;
  stylix.fonts.monospace = {
    package = pkgs.nerd-fonts.jetbrains-mono;
    name = "JetBrainsMono Nerd Font";
  };



  # Umbriel compositor configuration.
  # Keybinds mirror the komorebi + AHK setup from Windows:
  #   Alt         = focus, workspaces, layouts
  #   Alt+Shift   = move / send-to
  #   Ctrl+Alt    = global extras (monitors, apps)
  #   Super       = launcher (tap), lock, overview
  programs.umbriel = {
    enable = true;
    settings = {
      general = {
        autostart = [ "noctalia" ];
        show_cheatsheet = false;
      };

      input = {
        keyboard.layout = "au";
        touchpad = {
          natural_scroll = true;
          tap = true;
          disable_while_typing = true;
        };
      };

      layout = {
        gap = 8;
        scrolling = {
          center_focused = "always";
          default_extent_fraction = 0.9;
        };
      };

      output."eDP-1" = {
        mode = "2560x1600@60";
        scale = 1.5;
      };

      screenshot = {
        path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";
      };

      keybinds = {
        # --- Global extras (Ctrl+Alt) ---
        "Mod" = "spawn noctalia msg panel-toggle launcher";
        "Mod+Return" = "spawn kitty";
        "Alt+I" = "cheatsheet-toggle";
        "Ctrl+Alt+Shift+R" = "config-reload";

        # Ctrl+Alt monitor cycling
        "Ctrl+Alt+H" = "output-focus-previous";
        "Ctrl+Alt+L" = "output-focus-next";

        # Ctrl+Alt app focus
        "Ctrl+Alt+F" = "spawn firefox";
        "Ctrl+Alt+E" = "spawn thunar";

        # --- Windows (Alt) ---
        "Alt+Q" = "window-close";
        "Alt+M" = "window-minimize";

        # Focus (Alt + vim)
        "Alt+H" = "window-focus-left";
        "Alt+J" = "window-focus-down";
        "Alt+K" = "window-focus-up";
        "Alt+L" = "window-focus-right";
        "Alt+Shift+bracketleft" = "window-focus-previous";
        "Alt+Shift+bracketright" = "window-focus-next";

        # Move (Alt+Shift + vim)
        "Alt+Shift+H" = "window-move-left";
        "Alt+Shift+J" = "window-move-down";
        "Alt+Shift+K" = "window-move-up";
        "Alt+Shift+L" = "window-move-right";
        "Alt+Shift+Return" = "window-swap-next";

        # Tabs / stacking (Alt + arrows)
        "Alt+Left" = "window-consume-left";
        "Alt+Right" = "window-consume-right";
        "Alt+Down" = "window-consume-or-expel-left";
        "Alt+Up" = "window-consume-or-expel-right";
        "Alt+bracketleft" = "column-focus-tab-previous";
        "Alt+bracketright" = "column-focus-tab-next";
        "Alt+semicolon" = "column-toggle-tabbed";

        # Resize (Alt + =/-)
        "Alt+equal" = "window-modify-primary-extent 0.05";
        "Alt+minus" = "window-modify-primary-extent -0.05";
        "Alt+Shift+equal" = "window-modify-secondary-extent 0.05";
        "Alt+Shift+minus" = "window-modify-secondary-extent -0.05";

        # Window state
        "Alt+T" = "window-toggle-floating";
        "Alt+Shift+F" = "window-toggle-maximize";
        "Alt+Shift+R" = "spawn umbriel msg config-reload";
        "Alt+P" = { action = "shortcuts-inhibit-toggle"; allow_when_inhibited = true; repeat = false; };
        "Alt+X" = "layout-toggle-split";

        # Overview
        "Alt+Tab" = { action = "window-switcher-hold all"; repeat = false; };
        "Super+Tab" = "overview-toggle";

        # --- Workspaces (Alt + number) ---
        "Alt+1" = "workspace-switch --index 1";
        "Alt+2" = "workspace-switch --index 2";
        "Alt+3" = "workspace-switch --index 3";
        "Alt+4" = "workspace-switch --index 4";
        "Alt+5" = "workspace-switch --index 5";
        "Alt+6" = "workspace-switch --index 6";
        "Alt+7" = "workspace-switch --index 7";
        "Alt+8" = "workspace-switch --index 8";
        "Alt+Shift+1" = "window-move-to-workspace --index 1";
        "Alt+Shift+2" = "window-move-to-workspace --index 2";
        "Alt+Shift+3" = "window-move-to-workspace --index 3";
        "Alt+Shift+4" = "window-move-to-workspace --index 4";
        "Alt+Shift+5" = "window-move-to-workspace --index 5";
        "Alt+Shift+6" = "window-move-to-workspace --index 6";
        "Alt+Shift+7" = "window-move-to-workspace --index 7";
        "Alt+Shift+8" = "window-move-to-workspace --index 8";

        # --- Session ---
        "Super+L" = "session-lock";
        "Super+Shift+E" = { action = "session-quit"; repeat = false; };

        # --- Screenshots ---
        "Print" = "screenshot-region";
        "Super+Print" = "screenshot-output";
        "Super+Shift+S" = "screenshot-region --copy-to-clipboard";

        # --- Media keys ---
        "XF86AudioRaiseVolume" = "spawn noctalia msg volume-up";
        "XF86AudioLowerVolume" = "spawn noctalia msg volume-down";
        "XF86AudioMute" = "spawn noctalia msg volume-mute";
        "XF86AudioPlay" = "spawn playerctl play-pause";
        "XF86AudioNext" = "spawn playerctl next";
        "XF86AudioPrev" = "spawn playerctl previous";
        "XF86MonBrightnessUp" = "spawn noctalia msg brightness-up";
        "XF86MonBrightnessDown" = "spawn noctalia msg brightness-down";
        "XF86KbdBrightnessUp" = "spawn brightnessctl -d smc::kbd_backlight set 10%+";
        "XF86KbdBrightnessDown" = "spawn brightnessctl -d smc::kbd_backlight set 10%-";

        # --- Media key swap: = and + ---
        "Ctrl+Alt+Tab" = "spawn wtype =";
        "Shift+Ctrl+Alt+Tab" = "spawn wtype +";
      };
    };
  };

  # Noctalia v5 desktop shell.
  programs.noctalia = {
    enable = true;
    settings = {
      theme = {
        mode = "dark";
        source = lib.mkForce "builtin";
        builtin = "Noctalia";
      };
      shell = {
        polkit_agent = true;
        clipboard_enabled = true;
      };
      bar.main = {
        position = "top";
        thickness = 34;
        start = [ "launcher" "workspaces" ];
        center = [ "clock" ];
        end = [
          "tray"
          "volume"
          "battery"
          "network"
          "notifications"
          "control-center"
        ];
      };
      notification.daemon = true;
      lockscreen.enabled = true;
      idle = {
        behavior_order = [ "lock" "screen-off" "suspend" ];
        behavior = {
          # Locking restarts the other idle timers, so locked_timeout counts from the lock instead.
          lock = { timeout = 300; action = "lock"; enabled = true; };
          "screen-off" = { timeout = 330; locked_timeout = 30; action = "screen_off"; enabled = true; };
          # Native suspend action runs plain `systemctl suspend`; go through the lid path instead.
          # No idle sleep on the charger.
          suspend = { timeout = 600; locked_timeout = 300; action = "command"; command = "systemd-ac-power || systemctl suspend-then-hibernate"; };
        };
      };
      # Follow the charger; overrides a hand-picked profile on each plug/unplug.
      hooks = {
        battery_charging = "noctalia msg power-set balanced";
        battery_plugged = "noctalia msg power-set balanced";
        battery_discharging = "noctalia msg power-set power-saver";
      };
      plugins = {
        enabled = [ "kenn/keybind-cheatsheet" ];
        auto_update = "all";
      };
      plugin_settings."kenn/keybind-cheatsheet" = {
        compositor = "umbriel";
        columns = 3;
        show_undescribed = true;
      };
    };
  };

  # Stremio 1.3+ bundles the streaming server in the main binary; no separate service needed.

  services.udiskie = {
    enable = true;
    automount = true;
  };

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
