# Always-on home server role: never sleep, run lid-closed, shut down cleanly
# when a power cut drains the battery.
{ ... }:

{
  # Lid closed is the normal state now.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
    IdleAction = "ignore";
  };

  # Hard-disable every sleep state, whoever asks (Plasma, noctalia, logind).
  # The suspend hooks in default.nix stay in place but no longer fire.
  systemd.sleep.settings.Sleep = {
    AllowSuspend = "no";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };

  # Default critical action was HybridSleep, which is now disallowed anyway.
  # On a power cut: run on battery, then power off cleanly before it's flat.
  services.upower = {
    enable = true;
    criticalPowerAction = "PowerOff";
    percentageLow = 15;
    percentageCritical = 10;
    percentageAction = 7;
  };

  # Apple SMC fan control (thermald already handles the passive trip points).
  services.mbpfan.enable = true;

  # Bound the journal on a long-running box.
  services.journald.extraConfig = ''
    SystemMaxUse=500M
  '';
}
