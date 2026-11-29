{ ... }:

# The timer behind "put half-and-half on the list in a couple of days".
#
# The workflow shim is request/response: a `claude` run exists only while
# someone is typing to it, so the `groceries` workflow cannot do anything on a
# future date. `nextcloud-tasks.sh later` writes the intent into a queue
# directory and this unit drains whatever is due, by calling the same CalDAV
# script the workflow calls — so `want` still unchecks rather than duplicating,
# and the change still lands in the event log.
#
# Deliberately NOT a request to the shim. A timer has no Open WebUI identity to
# present and could only mint one by holding the JWT signing secret, which no
# scheduled job should ever have. Calling the script directly needs nothing but
# the relevant person's own Nextcloud app password.

let
  # Same shape as modules/workflow-shim.nix: the scripts are deployed as a
  # checkout, not into the store, because the workflows read and run them from
  # there and bin/deploy-shim.sh verifies that copy.
  raymerScripts = "/home/aj/Repositories/self-hosted/homelab/Raymer/scripts";
  dataDir = "/home/aj/.local/share/voice-assistant/groceries";
in
{
  systemd.services.grocery-queue = {
    description = "Apply the grocery-list items queued for today";

    serviceConfig = {
      Type = "oneshot";
      User = "aj";
      ExecStart = "${raymerScripts}/grocery-queue-run.sh";

      Environment = [
        # jq, curl and date come from here; the script is run by a timer with
        # no login environment.
        "PATH=/run/current-system/sw/bin"
        # Stated rather than derived from $HOME, so the queue the workflow
        # writes to and the queue this reads from cannot drift apart over a
        # difference in how two services resolve a home directory.
        "NC_TASKS_DATA=${dataDir}"
      ];

      # Unlike the shim — which stages only the requesting caller's own
      # password into each run — a scheduled job has to be able to act for
      # whoever queued the item, so it holds all three. What keeps that honest
      # is that it only ever uses the account recorded in the queue entry, and
      # that entry was written by that person's own authenticated request.
      LoadCredential = [
        "nextcloud-aj-app-password:/var/lib/voice-assistant/nextcloud-aj-app-password"
        "nextcloud-dj-app-password:/var/lib/voice-assistant/nextcloud-dj-app-password"
        "nextcloud-mj-app-password:/var/lib/voice-assistant/nextcloud-mj-app-password"
        # How it reports what it did, on the `assistant` topic — the same one
        # the orchestrator uses for answers you were not present for.
        "ntfy-orchestrator-credential:/var/lib/voice-assistant/ntfy-orchestrator-credential"
      ];
    };
  };

  systemd.timers.grocery-queue = {
    description = "Daily drain of the grocery-list queue";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Early enough that an item queued "for Wednesday" is on the list before
      # anyone leaves the house on Wednesday.
      OnCalendar = "*-*-* 07:00:00";
      # This runs on a laptop, which is routinely asleep at 07:00. Persistent
      # makes it fire on the next boot it misses, and the script treats a due
      # date in the past as still due — late is the correct behaviour here,
      # skipped is not.
      Persistent = true;
      RandomizedDelaySec = "5m";
    };
  };
}
