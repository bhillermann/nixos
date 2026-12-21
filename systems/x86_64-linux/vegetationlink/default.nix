# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{ inputs, config, pkgs, ... }:

let
  postgresUser = "gisuser";
  postgresSecretPath = "${config.services.onepassword-secrets.secretPaths.postgisPassword}";
  postgresDb = "gisdb";
  postgresHost = "localhost";
  tmp = "/var/tmp/landowner_sync";
  rcloneConfigPath = "/rclone/rclone.conf";
  rcloneRemote = "gis:";

  landowner_script = pkgs.writeShellScript "landowner_script" ''
    #!${pkgs.bash}/bin/bash
    ${pkgs.coreutils}/bin/echo "Hello Landowners!"
    export NVRMAP_DB_PASSWORD=`${pkgs.coreutils}/bin/cat ${postgresSecretPath}`
    mkdir -p ${tmp}
    cd ${tmp}
    ${pkgs.gdal}/bin/ogr2ogr -f "ESRI Shapefile" 'VegLink Landowners.shp' PG:"host=${postgresHost} dbname=${postgresDb} user=${postgresUser} password=$NVRMAP_DB_PASSWORD" "veglink_landowners"
    ${pkgs.rclone}/bin/rclone --config=${rcloneConfigPath} move ${tmp} ${rcloneRemote}
  '';

in
{
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    inputs.vicmap-database.nixosModules.default
  ];

  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;
  # enable compute on igpu
  boot.kernelParams = [ "i915.enable_guc=3" ];

  # Copy/Fail mitigation
  boot.blacklistedKernelModules = [ "algif_aead" ];

  # setup intel graphics drivers
  hardware.graphics.enable = true;
  hardware.graphics.extraPackages = with pkgs; [
    intel-compute-runtime
    intel-media-driver
    level-zero
  ];

  networking.hostName = "vegetationlink"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;

  networking = {
    interfaces.eth0 = {
      ipv4.addresses = [
        {
          address = "192.168.128.99";
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = "192.168.128.1";
    nameservers = [
      "1.1.1.1"
      "8.8.8.8"
    ];
  };

  systemd.tmpfiles.rules = [
    "d /mnt 0755 root root - -"
    "d /mnt/shares 0755 root root - -"
    "d /mnt/shares/Public 0770 brendon samba - -"
    "d /mnt/shares/contact_db 0770 brendon users - -"
  ];

  # Enable Samba
  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        "workgroup" = "WORKGROUP";
        "server string" = "smbnix";
        "netbios name" = "smbnix";
        "security" = "user";
        "hosts allow" = "192.168.128. 127.0.0.1 localhost";
        "hosts deny" = "0.0.0.0/0";
        "guest account" = "nobody";
        "map to guest" = "bad user";
      };
      "public" = {
        "path" = "/mnt/shares/Public";
        "browseable" = "yes";
        "read only" = "no";
        "guest ok" = "yes";
        "create mask" = "0644";
        "directory mask" = "0755";
      };
    };
  };

  services.samba-wsdd = {
    enable = true;
    openFirewall = true;
    extraOptions = [
      "--interface"
      "eth0"
    ];
  };

  services.avahi = {
    publish.enable = true;
    publish.userServices = true;
    # ^^ Needed to allow samba to automatically register mDNS records (without the need for an `extraServiceFile`
    nssmdns4 = true;
    # ^^ Not one hundred percent sure if this is needed- if it aint broke, don't fix it
    enable = true;
    openFirewall = true;
  };

  # Set your time zone.
  time.timeZone = "Australia/Melbourne";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_GB.UTF-8";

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

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # setup nh
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3";
    flake = "/home/brendon/.nixos";
  };

  # Enable nix-ld (vscode-server doesn't work as well)
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    intel-compute-runtime
    level-zero
    stdenv.cc.cc
    glibc
    libz
  ];

  # Enable zsh for all users
  programs.zsh.enable = true;
  users.defaultUserShell = pkgs.zsh;

  # add extra groups
  users.groups.rclone = { };
  users.groups.render = { };
  users.groups.samba = { };
  users.groups.onepassword-secrets = { };

  # Define brendon's user account. Don't forget to set a password with ‘passwd’.
  users.users.brendon = {
    isNormalUser = true;
    description = "Brendon Hillermann";
    extraGroups = [
      "networkmanager"
      "wheel"
      "podman"
      "onepassword-secrets"
      "rclone"
      "render"
      "samba"
    ];
    shell = pkgs.zsh;
    linger = true;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAB3NzaC1lZDI1NTE5AAAAIIIia4jZ/7YW4d4IGAnYX9hWF2bzvR7rReC8KVg6D3Jr your_email@example.com"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ0rUMiJZwSg4YeZxXuPuI5Sur5ZJO21EIw+S4CdSGGl azuread\\brendonhillermann@VL-8VW7284"
    ];
  };

  # Define Lani's account. Don't forget to set a password with ‘passwd’.
  users.users.lani = {
    isNormalUser = true;
    description = "Lani Mott";
    extraGroups = [ "samba" ];
    shell = pkgs.bash;
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Enable flakes
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [ "@wheel" ];
  };

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    vim
    wget
    git
    rclone
    db-nvrmap
    title-search
    trade-analysis
    geodiff
    clinfo
  ];

  environment.variables = {
    # set the default editor to vim
    EDITOR = "vim";
    CONTACTS_DB = "/mnt/shares/contact_db/contacts.db";
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;

  #Enable podman
  podman.enable = true;

  # Enable OpNix for NixOS
  services.onepassword-secrets = {
    enable = true;
    tokenFile = "/etc/opnix-token";
    secrets = {
      postgisPassword = {
        reference = "op://nixos-services/postgis/password";
        owner = "brendon";
        group = "users";
        mode = "0600";
      };
      tailscaleAuth = {
        reference = "op://nixos-services/tailscale_nerdbox/password";
        mode = "0600";
      };
    };
  };

  # rclone setup
  ## NB!! You have to manually run rclone config for new builds. rclone.conf has to be writable for all users that need it. put the rclone.conf in the /rclone folder
  ## to setup ssh to the remote server with port forwarding
  ## $ ssh -L localhost:53682:localhost:53682 brendon@192.168.128.99
  ## $ sudo mkdir /rclone
  ## $ sudo rclone --config=/rclone/rclone.conf config
  ## setup CS Docs folder as 'cs-docs'
  ## setup GIS folder as 'gis'

  # Setup vicmap-database service
  services.vicmap-database = {
    enable = true;
    opnix.enable = true;
    opnix.references = {
      vicmapDatabaseO365AuthId     = "op://nixos-services/vicmap_database_365_credentials/username";
      vicmapDatabaseO365AuthSecret = "op://nixos-services/vicmap_database_365_credentials/password";
      vicmapDatabaseTenantId       = "op://nixos-services/vicmap_database_365_credentials/tenant_id";
    };
    notify = {
      enable = true;
      recipients = [ "bhillermann@vegetationlink.com.au" ];
    };
    operators = [ "brendon" ];
  };

  # sync VegLink Landowner layer from posgis instance to shapefile for others to use
  systemd.timers."landowner_sync" = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 05:00:00";
      Persistent = true;
      Unit = "landowner_sync.service";
    };
    enable = true;
  };

  systemd.services."landowner_sync" = {
    description = "Sync VegLink Landowner layer from posgis instance to shapefile using rclone";
    script = "${landowner_script}";

    serviceConfig = {
      Type = "oneshot";
      User = "brendon";
    };
    enable = true;
  };

  # Enable tailscale
  services.tailscale = {
    enable = true;
    authKeyFile = "${config.services.onepassword-secrets.secretPaths.tailscaleAuth}";
  };

  # Force tailscaled to start after opnix runs
  systemd.services.tailscaled = {
    after = [ "${config.systemd.services.opnix-secrets.name}.service" ];
    # requires = [ "${config.systemd.services.opnix-secrets.name}.service" ];
  };

  # Open ports in the firewall.
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
      allowedTCPPorts = [
        22
        5000
        5432
        8080
        8100
        49374
      ];
    trustedInterfaces = [ config.services.tailscale.interfaceName ];
    allowedUDPPorts = [ config.services.tailscale.port ];
  };
  
  systemd.services.tailscaled.serviceConfig.Environment = [
    "TS_DEBUG_FIREWALL_MODE=nftables"
  ];

 # networking.firewall.allowedUDPPorts = [ ... ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.05"; # Did you read the comment?
}
