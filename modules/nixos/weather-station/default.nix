# Intercept a Weather Underground-only station (Holman WS5070W) on the LAN.
#
#   station ──DNS──▶ dnsmasq (this host): rtupdate.wunderground.com → this host
#   station ──HTTP GET /weatherstation/updateweatherstation.php──▶ wx-receiver :80
#   wx-receiver ──▶ PostgreSQL `weather`.observations (metric + raw)
#               └─▶ relays the original query to the real WU (optional)
#
# dnsmasq forwards every other name upstream, so it is safe to hand out as the
# LAN DNS server. This host must keep a stable LAN IP (DHCP reservation).
#
# Query as admin user: psql weather -c 'select * from observations order by id desc limit 5'
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.weather-station;

  python = pkgs.python3.withPackages (ps: [ ps.psycopg ]);

  receiver = pkgs.writeShellApplication {
    name = "wx-receiver";
    runtimeInputs = [ python ];
    text = ''exec python3 ${./receiver.py} "$@"'';
  };

  readers = cfg.readers ++ lib.optional cfg.dashboard.enable "grafana";

  grafanaData = config.services.grafana.dataDir;
  datasourceUid = "weather-pg";

  dashboardDir = pkgs.writeTextDir "weather.json" (
    builtins.toJSON (
      import ./dashboard.nix {
        inherit datasourceUid;
        inherit (cfg.dashboard) timeZone;
      }
    )
  );
in
{
  options.services.weather-station = {
    enable = lib.mkEnableOption "Weather Underground interceptor (dnsmasq + receiver + PostgreSQL)";

    lanInterface = lib.mkOption {
      type = lib.types.str;
      example = "wlp2s0";
      description = "LAN interface the station reaches this host on. DNS and HTTP are only opened here.";
    };

    upstreamDns = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      # Public, not the LAN router: the router may itself forward to this
      # dnsmasq (e.g. Starlink "Custom DNS"), which would loop.
      default = [
        "1.1.1.1"
        "8.8.8.8"
      ];
      description = ''
        Resolvers dnsmasq forwards all other queries to. With pinHostDns this
        host's own lookups use them too.
      '';
    };

    pinHostDns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Make this host resolve via upstreamDns instead of the DNS server DHCP
        hands out. Needed whenever LAN DNS may route back to this dnsmasq:
        otherwise the WU relay resolves rtupdate.wunderground.com to this host
        and never reaches the real WU.
      '';
    };

    interceptHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "rtupdate.wunderground.com"
        "weatherstation.wunderground.com"
      ];
      description = "Names answered with this host's LAN address.";
    };

    relayUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "https://rtupdate.wunderground.com";
      description = "Where uploads are forwarded after storing; null disables the relay.";
    };

    stationId = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "If set, uploads carrying a different WU station ID are rejected.";
    };

    readers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "brendon" ];
      description = "Local users given a PostgreSQL role with read access to the weather database.";
    };

    dashboard = {
      enable = lib.mkEnableOption "Grafana dashboard for the weather data";

      port = lib.mkOption {
        type = lib.types.port;
        default = 3000;
        description = ''
          Grafana HTTP port. Not opened in the firewall: reach it over a
          trusted interface (tailscale0) only.
        '';
      };

      domain = lib.mkOption {
        type = lib.types.str;
        default = config.networking.hostName;
        example = "macbook.example.ts.net";
        description = "Hostname clients use to reach Grafana (sets root_url).";
      };

      tailscaleServe = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Publish Grafana at https://<domain>/ with `tailscale serve`, using a
          tailnet TLS certificate. Needed for MagicDNS names: ts.net is HSTS
          preloaded, so browsers refuse plain http:// to it. Requires HTTPS
          certificates enabled in the Tailscale admin console; domain must be
          this machine's full MagicDNS name.
        '';
      };

      timeZone = lib.mkOption {
        type = lib.types.str;
        default = config.time.timeZone;
        defaultText = lib.literalExpression "config.time.timeZone";
        description = "Time zone that defines a \"day\" for daily rain and high/low.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # ── DNS ───────────────────────────────────────────────────────────────
    services.dnsmasq = {
      enable = true;
      # This host must not resolve via its own dnsmasq, or the WU relay would
      # resolve to itself. See pinHostDns.
      resolveLocalQueries = false;
      settings = {
        no-resolv = true;
        server = cfg.upstreamDns;
        interface = cfg.lanInterface;
        bind-dynamic = true; # wifi/DHCP interfaces come and go
        domain-needed = true;
        bogus-priv = true;
        cache-size = 1000;
        # Answers with whatever IPv4 the interface currently holds, so a
        # DHCP change doesn't silently break interception.
        interface-name = map (h: "${h},${cfg.lanInterface}/4") cfg.interceptHosts;
      };
    };

    # NetworkManager stops publishing the DHCP DNS server to resolvconf; the
    # static nameservers take its place. Tailscale MagicDNS (100.100.100.100)
    # still sits in front and uses these as its upstream for non-tailnet names.
    networking.networkmanager.dns = lib.mkIf cfg.pinHostDns "none";
    networking.nameservers = lib.mkIf cfg.pinHostDns cfg.upstreamDns;

    # ── Storage ───────────────────────────────────────────────────────────
    services.postgresql = {
      enable = true;
      ensureDatabases = [ "weather" ];
      ensureUsers = [
        {
          name = "weather";
          ensureDBOwnership = true;
        }
      ]
      ++ map (name: { inherit name; }) readers;
    };

    systemd.services.wx-db-grants = lib.mkIf (readers != [ ]) {
      description = "Grant read access on the weather database";
      after = [
        "postgresql.service"
        "postgresql-setup.service"
      ];
      requires = [ "postgresql.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "postgres";
      };
      script = lib.concatMapStrings (r: ''
        ${config.services.postgresql.package}/bin/psql -v ON_ERROR_STOP=1 -d weather <<'SQL'
        GRANT CONNECT ON DATABASE weather TO "${r}";
        GRANT USAGE ON SCHEMA public TO "${r}";
        GRANT SELECT ON ALL TABLES IN SCHEMA public TO "${r}";
        ALTER DEFAULT PRIVILEGES FOR ROLE weather IN SCHEMA public GRANT SELECT ON TABLES TO "${r}";
        SQL
      '') readers;
    };

    # ── Receiver ──────────────────────────────────────────────────────────
    users.groups.weather = { };
    users.users.weather = {
      isSystemUser = true;
      group = "weather";
      description = "Weather station receiver";
    };

    systemd.services.wx-receiver = {
      description = "Weather Underground protocol receiver";
      after = [
        "network-online.target"
        "postgresql.service"
        "postgresql-setup.service"
      ];
      wants = [ "network-online.target" ];
      requires = [ "postgresql.service" ];
      wantedBy = [ "multi-user.target" ];
      environment = {
        WX_LISTEN_HOST = "0.0.0.0";
        WX_LISTEN_PORT = "80";
        WX_DSN = "dbname=weather"; # peer auth over the local socket as `weather`
        WX_RELAY_URL = if cfg.relayUrl == null then "" else cfg.relayUrl;
        WX_STATION_ID = if cfg.stationId == null then "" else cfg.stationId;
        PYTHONUNBUFFERED = "1";
      };
      serviceConfig = {
        ExecStart = lib.getExe receiver;
        User = "weather";
        Group = "weather";
        Restart = "always";
        RestartSec = 5;
        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        SystemCallArchitectures = "native";
      };
    };

    # Only the LAN interface; tailscale0 is already trusted.
    networking.firewall.interfaces.${cfg.lanInterface} = {
      allowedTCPPorts = [
        53
        80
      ];
      allowedUDPPorts = [ 53 ];
    };

    # ── Dashboard ─────────────────────────────────────────────────────────
    # Anonymous visitors get read-only access to the dashboard; log in as
    # admin (initial password "admin", changed on first login) to edit.
    services.grafana = lib.mkIf cfg.dashboard.enable {
      enable = true;
      settings = {
        server = {
          http_addr = "0.0.0.0"; # firewall keeps it to tailscale0
          http_port = cfg.dashboard.port;
          # Absolute links/redirects; otherwise Grafana believes it lives at localhost.
          domain = cfg.dashboard.domain;
          root_url =
            if cfg.dashboard.tailscaleServe then
              "https://${cfg.dashboard.domain}/"
            else
              "http://${cfg.dashboard.domain}:${toString cfg.dashboard.port}/";
        };
        security.secret_key = "$__file{${grafanaData}/secret_key}";
        "auth.anonymous" = {
          enabled = true;
          org_role = "Viewer";
        };
        users.default_theme = "dark";
        dashboards.default_home_dashboard_path = "${dashboardDir}/weather.json";
        analytics = {
          reporting_enabled = false;
          check_for_updates = false;
          check_for_plugin_updates = false;
        };
      };
      provision = {
        enable = true;
        datasources.settings = {
          apiVersion = 1;
          datasources = [
            {
              name = "Weather";
              uid = datasourceUid;
              type = "grafana-postgresql-datasource";
              # Unix socket directory → peer auth as the `grafana` OS user, no password.
              url = "/run/postgresql";
              user = "grafana";
              isDefault = true;
              jsonData = {
                database = "weather";
                sslmode = "disable";
                postgresVersion = 1700;
                timescaledb = false;
              };
            }
          ];
        };
        dashboards.settings.providers = [
          {
            name = "weather";
            options.path = dashboardDir;
            # Edits in the UI can't be saved over a Nix-managed dashboard;
            # change dashboard.nix (or "Save as" a copy) instead.
            allowUiUpdates = false;
          }
        ];
      };
    };

    # Grafana 13 has no default secret key: generate one on first start.
    systemd.services.grafana = lib.mkIf cfg.dashboard.enable {
      after = [ "wx-db-grants.service" ];
      wants = [ "wx-db-grants.service" ];
      preStart = lib.mkBefore ''
        if [ ! -s ${grafanaData}/secret_key ]; then
          (umask 077; head -c 32 /dev/urandom | base64 > ${grafanaData}/secret_key)
        fi
      '';
    };

    # tailscaled keeps serve config in its state; this just (re)asserts it.
    systemd.services.grafana-tailscale-serve =
      lib.mkIf (cfg.dashboard.enable && cfg.dashboard.tailscaleServe)
        {
          description = "Publish Grafana over HTTPS on the tailnet";
          after = [
            "tailscaled.service"
            "grafana.service"
          ];
          wants = [ "tailscaled.service" ];
          wantedBy = [ "multi-user.target" ];
          path = [ config.services.tailscale.package ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            Restart = "on-failure";
            RestartSec = 30;
            # `serve` waits indefinitely if HTTPS certs are not enabled yet.
            TimeoutStartSec = "3min";
          };
          script = ''
            # Wait for tailscaled to be logged in.
            for _ in $(seq 60); do
              tailscale status >/dev/null 2>&1 && break
              sleep 2
            done
            tailscale serve --bg --https=443 http://127.0.0.1:${toString cfg.dashboard.port}
          '';
        };
  };
}
