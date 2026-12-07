{ pkgs, ... }:
let
  stateFile = "/var/lib/battery-charge-limit";
  thresholdFile = "/sys/class/power_supply/BAT1/charge_control_end_threshold";
in
{
  # Members of this group can update the persistent charge limit without root.
  users.groups.battery = { };

  systemd.tmpfiles.rules = [
    # Create the state file with a first-run default. The value is only used
    # when the file does not exist yet; later edits are never overwritten.
    "f ${stateFile} 0664 root battery - 80"
    # Keep permissions correct if the file already exists.
    "z ${stateFile} 0664 root battery - -"
  ];

  systemd.services.battery-charge-limit = {
    description = "Apply battery charge limit from ${stateFile}";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-tmpfiles-setup.service" ];

    # The Quickshell slider can update the state file many times during a drag.
    # Don't let that hit systemd's default 5-starts-per-10-seconds limit.
    startLimitIntervalSec = 0;

    serviceConfig.Type = "oneshot";

    script = ''
      set -eu

      limit="$(${pkgs.coreutils}/bin/cat ${stateFile})"
      [ -n "$limit" ] || exit 0

      case "$limit" in
        *[!0-9]*)
          echo "Invalid battery charge limit: $limit" >&2
          exit 1
          ;;
      esac

      if [ "$limit" -lt 1 ] || [ "$limit" -gt 100 ]; then
        echo "Battery charge limit out of range: $limit" >&2
        exit 1
      fi

      echo "$limit" > ${thresholdFile}
    '';
  };

  # Apply the value immediately whenever the state file is changed.
  systemd.paths.battery-charge-limit = {
    description = "Watch ${stateFile} for battery charge limit changes";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-tmpfiles-setup.service" ];
    startLimitIntervalSec = 0;
    pathConfig.PathChanged = stateFile;
  };
}
