# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, pkgs, lib, inputs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
    ];

  # Bootloader: lanzaboote signs UKIs with the sbctl keys for Secure Boot.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
  };

  # TPM2 unlock of both LUKS volumes (root and swap, for hibernate resume); passphrase stays as fallback.
  boot.initrd.availableKernelModules = [ "tpm_tis" "tpm_crb" ];
  boot.initrd.luks.devices."luks-d2623a8c-8bae-4f5d-9d52-a87a0b6b119c".crypttabExtraOpts = [ "tpm2-device=auto" ];
  boot.initrd.luks.devices."luks-ec7d83b0-dbc5-4e46-acf3-791cccbbc4e9".crypttabExtraOpts = [ "tpm2-device=auto" ];
  security.tpm2.enable = true;

  # Dell UD22 dock: second video output uses a DL-6000 DisplayLink chip that
  # needs the proprietary driver + EVDI virtual-display kernel module.
  services.xserver.videoDrivers = [ "displaylink" "modesetting" ];
  systemd.services.dlm.wantedBy = [ "graphical.target" ];

  boot.initrd.luks.devices."luks-ec7d83b0-dbc5-4e46-acf3-791cccbbc4e9".device = "/dev/disk/by-uuid/ec7d83b0-dbc5-4e46-acf3-791cccbbc4e9";

  systemd.services.greetd.after = [ "plymouth-quit.service" "plymouth-quit-wait.service" ];

  # Enable plymouth
  boot = {
    plymouth.enable = true;
    consoleLogLevel = 0;
    initrd = {
      kernelModules = [ "i915" ];
    };
    kernelParams = [
      "quiet" "splash"
      "loglevel=3"
      "rd.systemd.show_status=false"
      "rd.udev.log_level=3"
      "udev.log_priority=3"
      "vt.global_cursor_default=0""quiet"
      "pcie_aspm.policy=powersupersave"
    ];
  };

  networking.hostName = "lenovo"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  nix.settings = {
    substituters = [
      "https://nix-community.cachix.org"
      # numtide llm-agents.nix cache — prebuilt claude-code, codex (codex-rs),
      # etc. The flake declares this via nixConfig.extra-substituters, but Nix
      # ignores flake-declared substituters for untrusted invocations, so pin it
      # here to avoid compiling codex from source.
      "https://cache.numtide.com"
      # noctalia.cachix.org also serves umbriel packages.
      "https://noctalia.cachix.org"
    ];
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      # niri cache key kept for reference; umbriel uses noctalia.cachix.org.
      "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
    ];
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [ "@wheel" ];
  };

  # Enable nh
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3 --no-gcroots";
    flake = "/home/brendon/.nixos";
  };

  # enable dconf for gtk apps
  programs.dconf.enable = true;
  programs.xfconf.enable = true;
  services.tumbler.enable = true;

  # Unlock the keyring at login so Tether can verify paired devices.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd.enableGnomeKeyring = true;

  # Enable networking
  networking.networkmanager.enable = true;

  # Set your time zone.
  time.timeZone = "Australia/Melbourne";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_AU.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_AU.UTF-8";
    LC_IDENTIFICATION = "en_AU.UTF-8";
    LC_MEASUREMENT = "en_AU.UTF-8";
    LC_MONETARY = "en_AU.UTF-8";
    LC_NAME = "en_AU.UTF-8";
    LC_NUMERIC = "en_AU.UTF-8";
    LC_PAPER = "en_AU.UTF-8";
    LC_TELEPHONE = "en_AU.UTF-8";
    LC_TIME = "en_AU.UTF-8";
  };

  # Enable the X11 windowing system.
  # You can disable this if you're only using the Wayland session.
  services.xserver.enable = false;
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.usbmuxd.enable = true;

  # services.desktopManager.plasma6.enable = true;
  services.displayManager.noctalia-greeter = {
    enable = true;
    settings.cursor.path = pkgs.adwaita-icon-theme;
  };

  # Greeter cursor size: greetd's environment sets XCURSOR_SIZE for the login screen.
  systemd.services.greetd.environment = {
    XCURSOR_THEME = "Adwaita";
    XCURSOR_SIZE = "32";
  };

  # XDG Desktop Portal: required for file-chooser dialogs in browsers on Wayland.
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common.default = [ "gtk" ];
  };

  # Umbriel Wayland compositor (noctalia's companion compositor).
  programs.umbriel.enable = true;

  # Noctalia v5 desktop shell for umbriel.
  programs.noctalia = {
    enable = true;
    recommendedServices.enable = true;
  };

  # Kanata: keyboard remapper — same config as Windows (kanata.kbd).
  #   Caps          tap = Esc, hold = Ctrl
  #   Esc           ` / ~ (that key is failing; use Caps for Esc)
  #   Both Shifts   pressed together = Caps Lock
  #   Space         tap = space, hold = nav layer:
  #                   H J K L  arrows        B / W  word back / forward
  #                   0 / 4    Home / End    U / D  Page Up / Page Down
  #                   X        Delete (Shift+X = Backspace)
  services.kanata = {
    enable = true;
    keyboards.lenovo = {
      extraDefCfg = ''
        process-unmapped-keys yes
        concurrent-tap-hold yes
      '';
      config = ''
        (defvar
          caps-hold 200
          space-hold 500
          typing-idle 150
        )

        (defsrc
          esc caps spc lsft rsft
          h j k l b w 0 4 u d x
        )

        (defalias
          cap (tap-hold-press 200 $caps-hold esc lctl)
          spc (tap-hold-release 200 $space-hold spc (layer-while-held nav)
                (require-prior-idle $typing-idle))
          del (fork del bspc (lsft rsft))
        )

        (defchordsv2
          (lsft rsft) caps 50 first-release ()
        )

        (deflayer base
          grv @cap @spc lsft rsft
          h    j    k    l    b    w    0    4    u    d    x
        )

        (deflayer nav
          _   @cap _    lsft rsft
          left down up   rght C-left C-rght home end pgup pgdn @del
        )
      '';
    };
  };

  # Restarting kanata mid-session can leave a held key stuck; pick up changes on reboot instead.
  systemd.services.kanata-lenovo.restartIfChanged = false;

  # Stylix system-wide theming (catppuccin mocha).
  stylix = {
    enable = true;
    image = ../../../assets/space.png;
    base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";
    polarity = "dark";
    # GTK apps (thunar) fall back to bare hicolor without an icon theme; stylix copies this to home-manager.
    icons = {
      enable = true;
      package = pkgs.papirus-icon-theme;
      dark = "Papirus-Dark";
      light = "Papirus-Light";
    };
  };



  # Enable CUPS to print documents.
  services.printing.enable = true;

  # thermal management
  services.thermald.enable = true;

  # Enable power-profiles-daemon (coordinates with Noctalia & KDE)
  services.power-profiles-daemon.enable = true;

  # S0ix never engages on this firmware (s2idle drains ~0.9 W) and S3 hangs, so hibernate after 2h.
  boot.resumeDevice = "/dev/mapper/luks-ec7d83b0-dbc5-4e46-acf3-791cccbbc4e9";
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
  };
  systemd.sleep.settings.Sleep = {
    HibernateDelaySec = "2h";
    # Stay suspended on the charger; still hibernates if unplugged mid-sleep.
    HibernateOnACPower = "no";
  };

  # After resume, DNS lookups jam all nsncd workers for ~10s and the lockscreen's passwd lookup queues behind them.
  systemd.services.nscd.environment.NSNCD_IGNORE_HOSTS = "true";

  # Hibernate at 5% instead of the HybridSleep default, which drained the battery to death in s2idle.
  services.upower = {
    enable = true;
    criticalPowerAction = "Hibernate";
    percentageLow = 20;
    percentageCritical = 10;
    percentageAction = 5;
  };

  # Sleep diagnostics: journalctl -k | grep -E "lenovo-pm|SLP_S0"
  boot.extraModprobeConfig = ''
    options intel_pmc_core warn_on_s0ix_failures=1
  '';

  systemd.services.pm-debug-instrumentation = {
    description = "Enable kernel PM debug messages";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      echo 1 > /sys/power/pm_debug_messages
      # Set live too, since modprobe.d only applies at module load.
      echo 1 > /sys/module/intel_pmc_core/parameters/warn_on_s0ix_failures || true
    '';
  };

  powerManagement.powerDownCommands = ''
    {
      pmc=/sys/kernel/debug/pmc_core
      slp=$(cat $pmc/slp_s0_residency_usec 2>/dev/null || echo 0)
      energy=$(cat /sys/class/power_supply/BAT0/energy_now 2>/dev/null || echo 0)
      echo "$(date +%s) $energy $slp" > /run/lenovo-pm-presleep
      echo "lenovo-pm: pre-sleep energy_uwh=$energy slp_s0_us=$slp bat=$(cat /sys/class/power_supply/BAT0/status) lid=$(${pkgs.gawk}/bin/awk '{print $2}' /proc/acpi/button/lid/LID0/state)" > /dev/kmsg
      if [ -r $pmc/substate_residencies ]; then
        tail -n +2 $pmc/substate_residencies | while read -r name val; do
          echo "lenovo-pm: pre-sleep $name=$val" > /dev/kmsg
        done
      fi
    } || true
  '';

  powerManagement.resumeCommands = ''
    {
      pmc=/sys/kernel/debug/pmc_core
      slp=$(cat $pmc/slp_s0_residency_usec 2>/dev/null || echo 0)
      energy=$(cat /sys/class/power_supply/BAT0/energy_now 2>/dev/null || echo 0)
      if [ -r /run/lenovo-pm-presleep ]; then
        read t0 e0 s0 < /run/lenovo-pm-presleep
        ${pkgs.gawk}/bin/awk -v t0="$t0" -v t1="$(date +%s)" -v e0="$e0" -v e1="$energy" -v s0="$s0" -v s1="$slp" 'BEGIN {
          dt = t1 - t0; if (dt < 1) dt = 1;
          dwh = (e0 - e1) / 1e6;
          printf "lenovo-pm: post-sleep slept=%dm%02ds used=%.2fWh avg=%.2fW s0ix_residency=%.1f%%\n", dt/60, dt%60, dwh, dwh / (dt/3600), (s1 - s0) / (dt * 1e6) * 100
        }' > /dev/kmsg
      fi
      echo "lenovo-pm: post-sleep energy_uwh=$energy slp_s0_us=$slp bat=$(cat /sys/class/power_supply/BAT0/status)" > /dev/kmsg
      if [ -r $pmc/substate_residencies ]; then
        tail -n +2 $pmc/substate_residencies | while read -r name val; do
          echo "lenovo-pm: post-sleep $name=$val" > /dev/kmsg
        done
      fi
    } || true
  '';

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Bluetooth (required by Tether for iPhone pairing).
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # Tether needs BlueZ's experimental bearer API (LE transport) — must be set before pairing.
  systemd.services.bluetooth.serviceConfig.ExecStart = lib.mkForce [
    ""
    "${pkgs.bluez}/libexec/bluetooth/bluetoothd --experimental"
  ];

  # Avahi mDNS (required by Tether for WiFi discovery).
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # Tether: Apple Continuity features on Linux.
  programs.tether = {
    enable = true;
    bluetooth.enable = true;
    wifi.enable = true;
    wifi.openFirewall = true;
  };

  # Enable ZSH for all users
  programs.zsh.enable = true;
  users.defaultUserShell = pkgs.zsh;

  programs.nix-ld = {
    enable = true;
  };

  # Define a user account. Don't forget to set a password with ‘passwd’.
  # Add user 'brendon'
  users.users.brendon = {
    isNormalUser = true;
    description = "Brendon Hillermann";
    extraGroups = [
      "networkmanager"
      "wheel"
      "podman"
      "onepassword-secrets"
    ];
    packages = with pkgs; [
      kdePackages.kate
    #  thunderbird
    ];
    linger = true;
    uid = 1000;
  };


  # Install firefox.
  programs.firefox.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  # List packages installed in system profile.
  environment.systemPackages = with pkgs; [
    git
    vim
    wget
    sbctl
    libimobiledevice
    ifuse
    ntfs3g
  ];

  # Enable 1Password CLI and GUI
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "brendon" ];
  };

  # Enable OpNix for NixOS
  services.onepassword-secrets = {
    enable = true;
    tokenFile = "/etc/opnix-token";
    secrets = {
      tailscaleAuth = {
        reference = "op://nixos-services/tailscale_lenovo/password";
        mode = "0640";
      };
    };
  };

  # enable polkit
  security.polkit.enable = true;

  home-manager.backupFileExtension = ".bak";

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # Enable tailscale
  services.tailscale = {
    enable = true;
    authKeyFile = "${config.services.onepassword-secrets.secretPaths.tailscaleAuth}";
  };

  # Open ports in the firewall.
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      22
    ];
    trustedInterfaces = [ config.services.tailscale.interfaceName ];
    allowedUDPPorts = [ config.services.tailscale.port ];
  };

  systemd.services.tailscaled.serviceConfig.Environment = [
    "TS_DEBUG_FIREWALL_MODE=nftables"
  ];

 # List services that you want to enable:

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.05"; # Did you read the comment?

}
