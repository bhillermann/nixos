{
  description = "My flake-based Nix config";

  inputs = {
    # NixOS official package source, using the nixos-26.05 branch here
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Unstable for a few packages that move faster than the release (see overlays/).
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";

    # 1Password nixos secrets management
    opnix.url = "github:bhillermann/opnix/feat/nixos-cli-systempackages";

    # home-manager, user for managing user configuration
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nixvim: configure neovim in nix
    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # lanzaboote: Secure Boot signing of UKIs (lenovo)
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # snowfall-lib for modularising nix config
    snowfall-lib = {
      url = "github:snowfallorg/lib";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # stylix: system level theming for nix
    stylix = {
      url = "github:danth/stylix/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Coding agents (Claude Code, Codex, ...) from numtide's monorepo.
    # No `follows` on nixpkgs: numtide recommends against it so their binary
    # cache keeps hitting (packages are built against their pinned nixpkgs).
    llm-agents.url = "github:numtide/llm-agents.nix";

    # Niri scrollable tiling Wayland compositor.
    # No `follows` on nixpkgs: niri-flake recommends against it for binary cache hits.
    niri.url = "github:sodiboo/niri-flake";

    # Noctalia v5 desktop shell (bars, launcher, notifications, lock screen).
    # No `follows` on nixpkgs: keeps binary cache hits from noctalia.cachix.org.
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hermes Agent (Nous Research). No `follows`: built against its own pinned nixpkgs.
    hermes-agent.url = "github:NousResearch/hermes-agent";

    # Tether: Apple Continuity features (iMessage, clipboard sync, notifications) on Linux.
    tether.url = "github:zackb/tether";

    ## Vegetation Link Tools
    # db-nvrmap install
    db-nvrmap.url = "github:bhillermann/db-ensym";

    # trade-analysis install
    trade-analysis.url = "github:bhillermann/trade_analysis";

    # title-search cli install
    title-search.url = "github:bhillermann/title-search?ref=refs/tags/v0.9-cli";

    # vicmap-database
    vicmap-database.url = "github:bhillermann/vicmap-database/68492c96f9ba5664c665adc1a12d4f75ea795987";

    # Personal weather station ingest (services.weather-station). Private repo:
    # needs a GitHub token in access-tokens (see /etc/nix/access-tokens.conf).
    pws-sync = {
      url = "github:bhillermann/pws-sync";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };

  outputs =
    inputs:

    inputs.snowfall-lib.mkFlake {
      inherit inputs;
      src = ./.;

      # Add a module to a specific host.
      systems.hosts.nixos-wsl.modules = with inputs; [
        nixos-wsl.nixosModules.default
        opnix.nixosModules.default
      ];

      # macbook is headless (home server): no compositor or desktop shell.
      systems.hosts.macbook.modules = with inputs; [
        opnix.nixosModules.default
        pws-sync.nixosModules.default
        hermes-agent.nixosModules.default
        stylix.nixosModules.stylix
      ];

      systems.hosts.lenovo.modules = with inputs; [
        lanzaboote.nixosModules.lanzaboote
        opnix.nixosModules.default
        niri.nixosModules.niri
        noctalia.nixosModules.default
        noctalia-greeter.nixosModules.default
        stylix.nixosModules.stylix
        tether.nixosModules.default
      ];

      # Add a module to a specific host.
      systems.hosts.vegetationlink.modules = with inputs; [ opnix.nixosModules.default ];

      # Add modules to all homes.
      # niri HM module is auto-injected by niri's NixOS module on lenovo.
      # noctalia HM module is imported in lenovo's home config directly.
      homes.modules = with inputs; [
        inputs.nixvim.homeModules.nixvim
        opnix.homeManagerModules.default
      ];

      channels-config = {
        # Allow unfree packages.
        allowUnfree = true;
      };

      nixpkgs.config.permittedInsecurePackages = [
        "broadcom-sta-6.30.223.271-59-6.12.103"
      ];

    };
}
