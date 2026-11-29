{ pkgs, ... }:

# Desktop relay for the self-hosted Jellyfin notification topic.
#
# Companion to modules/ntfy-sauron-gpu-relay.nix, kept as a separate module
# rather than folded into it, because the two differ in the way that matters:
# the sauron GPU topic lives on the PUBLIC ntfy.sh, where the topic name is the
# only secret, and it carries nothing personal ("the GPU did not come up in
# CUDA mode"). This topic carries who watched what and when, for everyone in
# the house, so it lives on the self-hosted instance (notify.home — /opt/ntfy
# on sweetpea) behind a real credential, with auth-default-access deny-all.
#
# The publisher is qwerty's jellyfin-pushbullet-bridge, which dropped
# Pushbullet on 2026-11-29: its free tier caps API pushes at ~100/month and a
# Jellyfin web client stuck in an auth loop exhausted that in half a day.

let
  topic = "jellyfin";

  # notify.home resolves through sweetpea's dnsmasq `.home` wildcard, which is
  # LAN-only — so this relay is a laptop-at-home convenience. The phone gets
  # the same topic through the ntfy app pointed at the same server over the
  # tailnet.
  server = "http://notify.home";

  # A read-only ntfy access token for the `desktop` user, not that user's
  # password: a token is revocable on its own (`ntfy token remove`) without
  # disturbing anything else, and this one cannot publish — verified 403.
  #
  # It lives in aj's home rather than /var/lib, because a systemd *user*
  # service runs as aj and cannot read root's 0700 directories. Mode 0600 in
  # $HOME is the right scope for a credential only this user needs.
  # Path for the reader's benefit; the script resolves $HOME itself at runtime.
  #   ~/.local/share/ntfy/desktop-token   (mode 0600)

  ntfy-jellyfin-relay = pkgs.writeShellApplication {
    name = "ntfy-jellyfin-relay";
    # bash is required, not optional: writeShellApplication restricts PATH to
    # exactly these inputs, and `ntfy subscribe <topic> '<command>'` runs the
    # command with `sh -c`. Without a shell on PATH every delivery fails with
    #   WARN ... Command failed: exec: "sh": executable file not found in $PATH
    # -- the message arrives and the notification silently never appears.
    # Found 2026-11-29 on the first real delivery through the jellyfin relay.
    runtimeInputs = [ pkgs.ntfy-sh pkgs.libnotify pkgs.bash ];
    excludeShellChecks = [ "SC2016" ];
    text = ''
      # Read the token into the environment rather than passing it as an
      # argument: a command-line secret is visible in `ps` to every local user.
      # ntfy reads --token from $NTFY_TOKEN.
      token_file="$HOME/.local/share/ntfy/desktop-token"
      if [ ! -r "$token_file" ]; then
        echo "no ntfy token at $token_file -- create one with:" >&2
        echo "  ssh sweetpea 'docker exec ntfy ntfy token add desktop'" >&2
        exit 1
      fi
      NTFY_TOKEN="$(head -1 "$token_file")"
      export NTFY_TOKEN
      [ -n "$NTFY_TOKEN" ] || { echo "token file $token_file is empty" >&2; exit 1; }

      # --config /dev/null so this ignores ~/.config/ntfy/client.yml entirely;
      # whatever is in there must not change what this service subscribes to.
      #
      # Normal urgency, unlike the GPU relay's `critical`: someone starting a
      # show is information, not an alarm, and critical notifications do not
      # auto-dismiss.
      exec ntfy subscribe \
        --config /dev/null \
        "${server}/${topic}" \
        'notify-send -u normal "$title" "$message"'
    '';
  };
in
{
  systemd.user.services.ntfy-jellyfin-relay = {
    description = "Desktop relay for the self-hosted Jellyfin ntfy topic";
    wantedBy = [ "default.target" ];

    # Give up rather than thrash when notify.home is unreachable (laptop off
    # the LAN, sweetpea down) or the token is missing. Without a limit this
    # retries forever, which is the failure mode surya-ocr-server had: a
    # missing prerequisite became a restart every few seconds and flooded the
    # journal. 5 tries over 5 minutes, then it stays failed and visible.
    startLimitIntervalSec = 300;
    startLimitBurst = 5;

    serviceConfig = {
      ExecStart = "${ntfy-jellyfin-relay}/bin/ntfy-jellyfin-relay";
      Restart = "on-failure";
      RestartSec = 30;
    };
  };
}
