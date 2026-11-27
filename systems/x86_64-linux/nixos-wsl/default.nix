{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [ ];

  boot.kernelParams = [
    "cgroup_no_v1=all"
    "systemd.unified_cgroup_hierarchy=1"
  ];

  boot.tmp.cleanOnBoot = true;

  nix.settings = {
    substituters = [
      "https://nix-community.cachix.org"
      # numtide llm-agents.nix cache — prebuilt claude-code, codex (codex-rs),
      # etc. The flake declares this via nixConfig.extra-substituters, but Nix
      # ignores flake-declared substituters for untrusted invocations, so pin it
      # here to avoid compiling codex from source.
      "https://cache.numtide.com"
    ];
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [ "@wheel" ];
  };

  time.timeZone = "Australia/Melbourne";

  environment.systemPackages = with pkgs; [
    git
    wget
    su
  ];

  programs.nix-ld = {
    enable = true;
  };

  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3 --no-gcroots";
    flake = "/home/brendon/.nixos";
  };

  services.wslWinhost.enable = true;

  podman.enable = true;

  postgis.enable = true;

  # enable ai coder agent setup
  services.agent-user = {
    enable = true;
    adminUser = "brendon";
  };

  # Set the default editor to vim
  environment.variables.EDITOR = "nvim";

  # Enable ZSH for all users
  programs.zsh.enable = true;
  users.defaultUserShell = pkgs.zsh;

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
    linger = true;
    uid = 1000;
  };

  # Enable 1password cli
  programs._1password.enable = true;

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
        reference = "op://nixos-services/tailscale_wsl/password";
        mode = "0640";
      };
    };
  };

  wsl.enable = true;
  wsl.defaultUser = "brendon";
  wsl.interop.register = true;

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
      5432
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
  # on your system were taken. It's perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "24.05"; # Did you read the comment?
}
