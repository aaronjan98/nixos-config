{ pkgs, lib, ... }:

# Desktop relays for the self-hosted notification bus: notify.home, which is
# /opt/ntfy on sweetpea. One systemd *user* service per topic, each subscribing
# with the same read-only token and re-emitting what arrives through
# notify-send, so homelab notifications land in the normal desktop panel
# (Quickshell) as well as on the phone.
#
# Replaces the single-topic modules/ntfy-jellyfin-relay.nix. There are three
# topics now and the list will keep growing, and `snapraid` had no relay at all
# — a drive-temperature warning reached the phone and nothing else. Unit names
# keep the shape the one existing relay already had
# (ntfy-jellyfin-relay.service), so nothing that referenced it has to change.
#
# Deliberately not extended to cover the sauron GPU tripwire: that topic lives
# on the *public* ntfy.sh with no credential, because its payload is a boolean
# about a GPU and the topic name is the only secret it needs. Everything here
# says who did what. See modules/ntfy-sauron-gpu-relay.nix.

let
  server = "http://notify.home";

  # Which topics this subscribes to. A topic needs no entry to exist — adding
  # one here only means "show it on this desktop".
  topics = [
    "jellyfin" # qwerty's jellyfin bridge: playback starts, new devices
    "snapraid" # qwerty's snapraid sync / scrub / health-monitor
    "workflows" # framework-13's workflow-shim: a workflow run that failed
    "assistant" # the voice orchestrator: answers to backgrounded questions
    "uptime" # sweetpea's uptime-kuma: a monitor went down or recovered
    "seerr" # arrs-vm's jellyseerr: requests, approvals, now-available
  ];

  # The read-only `desktop` access token (pass: homelab/ntfy/desktop-read-token),
  # not that user's password: a token is revocable on its own with
  # `ntfy token remove` without disturbing the phone, and this one is verified
  # unable to publish. A systemd *user* service runs as aj and cannot read
  # root's 0700 paths, so 0600 in $HOME is the right scope. The script resolves
  # $HOME itself at runtime; the path is here for the reader.
  #   ~/.local/share/ntfy/desktop-token   (mode 0600)
  tokenPath = ".local/share/ntfy/desktop-token";

  # ntfy runs the subscribe command through `sh -c` with $title, $message,
  # $priority and $topic set. This is a script of its own rather than an inline
  # argument because a single-quoted shell command nested inside a Nix string
  # is where this stops being reviewable.
  desktopNotify = pkgs.writeShellApplication {
    name = "ntfy-desktop-notify";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      # Guarded defaults because writeShellApplication sets `nounset`, and a
      # publisher is free to omit any of these.
      t="''${title:-}"
      m="''${message:-(no message)}"
      p="''${priority:-3}"
      # An empty title renders as a blank popup, so fall back to the topic.
      [ -n "$t" ] || t="''${topic:-ntfy}"

      # 4 (high) and 5 (max) are what a publisher marked urgent — snapraid's
      # health-monitor does, its sync and scrub do not. Critical notifications
      # do not auto-dismiss, which is right for a drive running hot and wrong
      # for "someone started a show". Taking the urgency from the message means
      # one relay per topic can carry both.
      urgency=normal
      case "$p" in
        4 | 5) urgency=critical ;;
      esac

      exec notify-send -u "$urgency" "$t" "$m"
    '';
  };

  relay = topic: pkgs.writeShellApplication {
    name = "ntfy-${topic}-relay";
    # bash is required, not optional: `ntfy subscribe <topic> '<command>'` runs
    # the command with `sh -c`, and nothing on a NixOS PATH provides `sh` by
    # that name. Without it every delivery fails with
    #   WARN ... Command failed: exec: "sh": executable file not found in $PATH
    # — the message arrives and the notification silently never appears. Found
    # 2026-11-29, after it had been latent in the GPU relay for weeks.
    # coreutils for `head`: writeShellApplication prepends to PATH rather than
    # replacing it, so this worked by inheritance before. Inheriting a binary
    # is how the `sh` bug stayed invisible, so the dependency is stated.
    runtimeInputs = [ pkgs.ntfy-sh pkgs.bash pkgs.coreutils desktopNotify ];
    excludeShellChecks = [ "SC2016" ];
    text = ''
      # Read the token into the environment rather than passing it as an
      # argument: a command-line secret is visible in `ps` to every local user.
      # ntfy reads --token from $NTFY_TOKEN.
      token_file="$HOME/${tokenPath}"
      if [ ! -r "$token_file" ]; then
        echo "no ntfy token at $token_file -- create one with:" >&2
        echo "  ssh sweetpea 'docker exec ntfy ntfy token add desktop'" >&2
        echo "and store it in pass as homelab/ntfy/desktop-read-token" >&2
        exit 1
      fi
      NTFY_TOKEN="$(head -1 "$token_file")"
      export NTFY_TOKEN
      [ -n "$NTFY_TOKEN" ] || { echo "token file $token_file is empty" >&2; exit 1; }

      # --config /dev/null so this ignores ~/.config/ntfy/client.yml entirely;
      # whatever is in there must not change what this service subscribes to.
      exec ntfy subscribe \
        --config /dev/null \
        "${server}/${topic}" \
        ntfy-desktop-notify
    '';
  };

  service = topic: {
    name = "ntfy-${topic}-relay";
    value = {
      description = "Desktop relay for the ${topic} topic on notify.home";
      wantedBy = [ "default.target" ];

      # Give up rather than thrash when notify.home is unreachable (laptop off
      # the LAN, sweetpea down) or the token is missing. Without a limit this
      # retries forever, which is the failure mode surya-ocr-server had: a
      # missing prerequisite became a restart every few seconds and flooded the
      # journal. 5 tries over 5 minutes, then it stays failed and visible.
      startLimitIntervalSec = 300;
      startLimitBurst = 5;

      serviceConfig = {
        ExecStart = "${relay topic}/bin/ntfy-${topic}-relay";
        Restart = "on-failure";
        RestartSec = 30;
      };
    };
  };
in
{
  systemd.user.services = lib.listToAttrs (map service topics);
}
