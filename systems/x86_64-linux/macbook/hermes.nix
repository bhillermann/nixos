# Hermes Agent gateway (Nous Research) — always-on, reachable via Telegram.
#
# Secrets live in 1Password item `nixos-services/hermes` with fields:
#   opencode_go_api_key     OpenCode Go API key
#   telegram_bot_token      from @BotFather
#   telegram_allowed_users  your numeric Telegram user ID (comma-separate several)
#
# opnix writes each field as a raw value; hermes-agent-env renders them into a
# KEY=value file in /run that the gateway unit loads via EnvironmentFile.
# (Hermes' own environmentFiles option merges at activation time, which runs
# before opnix-secrets on boot, so it would race.)
{
  config,
  lib,
  pkgs,
  ...
}:

let
  secret = name: config.services.onepassword-secrets.secretPaths.${name};
  envDir = "hermes-agent-secrets";
  envFile = "/run/${envDir}/env";

  envVars = {
    OPENCODE_GO_API_KEY = "hermesOpencodeGoKey";
    TELEGRAM_BOT_TOKEN = "hermesTelegramToken";
    TELEGRAM_ALLOWED_USERS = "hermesTelegramUsers";
  };
in
{
  services.onepassword-secrets.secrets = {
    hermesOpencodeGoKey.reference = "op://nixos-services/hermes/opencode_go_api_key";
    hermesTelegramToken.reference = "op://nixos-services/hermes/telegram_bot_token";
    hermesTelegramUsers.reference = "op://nixos-services/hermes/telegram_allowed_users";
  };

  systemd.services.hermes-agent-env = {
    description = "Render Hermes secrets env-file from opnix";
    after = [ "opnix-secrets.service" ];
    wants = [ "opnix-secrets.service" ];
    before = [ "hermes-agent.service" ];
    requiredBy = [ "hermes-agent.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      RuntimeDirectory = envDir;
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = "yes";
    };
    script = ''
      umask 077
      tmp=${envFile}.tmp
      : > "$tmp"
      ${lib.concatStrings (
        lib.mapAttrsToList (var: name: ''
          if [ ! -s ${secret name} ]; then
            echo "missing opnix secret ${name} (${secret name})" >&2
            exit 1
          fi
          printf '%s=%s\n' ${var} "$(tr -d '\n' < ${secret name})" >> "$tmp"
        '') envVars
      )}
      mv "$tmp" ${envFile}
    '';
  };

  services.hermes-agent = {
    enable = true;

    settings = {
      model = {
        provider = "opencode-go";
        # Any id from `hermes model` / the OpenCode Go catalog works here.
        default = "kimi-k2.6";
      };
    };

    # Tools the agent may run (it runs as the unprivileged `hermes` user).
    extraPackages = with pkgs; [
      git
      curl
      jq
      ripgrep
      fd
      config.services.postgresql.package # psql, for the weather database
    ];
  };

  systemd.services.hermes-agent = {
    serviceConfig.EnvironmentFile = envFile;
    restartTriggers = [ config.systemd.services.hermes-agent-env.script ];
  };
}
