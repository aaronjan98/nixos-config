{ config, lib, pkgs, ... }:

# Framework 13 AMD host-specific overrides. Everything shared lives in
# ../common/default.nix — this file only contains what differs per machine.
#
# nixos-hardware module (framework-13-7040-amd) is applied in flake.nix,
# not here, because it comes from an external flake input.

let
  frameworkWorkspaceRules = lib.concatStringsSep "\n" (
    map
      (workspace:
        "    workspace = ${toString workspace}, monitor:eDP-1, gapsin:13, gapsout:35")
      (lib.range 1 99)
  );
  frameworkSizeRules = lib.concatStringsSep "\n" (
    [
      "    # Framework-only btop terminal size for Super+P."
      "    windowrulev2 = size 1730 1040, class:^(btop-scratch)$"
      ""
      "    # Framework-only app sizes for Super+P."
    ]
    ++ map
      (workspace:
        "    windowrulev2 = size 1986 1270, onworkspace:${toString workspace}, class:^(firefox|kitty|com\\.mitchellh\\.ghostty|vesktop|org-jdownloader-update-launcher-JDLauncher|codium|com\\.wolfram\\.Wolfram\\.14\\.3)$")
      (lib.range 1 99)
  );
in {
  imports = [
    ./hardware-configuration.nix
    ../common/default.nix
    ../../modules/home-assistant.nix
    ../../modules/orchestrator.nix
    ../../modules/workflow-shim.nix
    ../../modules/grocery-queue.nix
    ../../modules/speakers-suspend-off.nix
    ../../modules/wifi-reliability.nix
 ../../modules/matter-plug-healer.nix
  ];

  networking.hostName = "framework-13";

  # This host lives ON 10.0.50.0/24, and sweetpea advertises that same /24 as a
  # tailnet subnet route (for the travel laptops to reach home devices when
  # away). Common config enables --accept-routes, which is right for the laptops
  # but wrong here: framework-13 would accept a route for its OWN LAN and
  # black-hole local traffic (e.g. the Matter/Kasa plug at .124) into the tunnel.
  # Override it off — this host reaches its LAN directly and tailnet peers by
  # their 100.x addresses.
  # Full saga: memory/2026-08-29 speaker-plug-matter-recovery.md
  services.tailscale.extraSetFlags = lib.mkForce [ "--accept-routes=false" "--operator=aj" ];

  # Cut power to the desk speakers when the laptop suspends (see the module).
  # NOTE: this host is an always-on home server (logind ignores lid/idle/suspend),
  # so it effectively only ever suspends on an explicit `systemctl suspend`. The
  # real "I've walked away" signal here is hypridle's 5-min blackout, so the
  # speaker-off is primarily driven from there (below).
  aj.speakersSuspendOff.enable = true;

  # Turn the desk speakers off when hypridle blanks the screen at 5-min idle.
  # (Turn-back-on when the screen wakes is intentionally not wired — set
  # aj.hyprIdle.extraResumeCmd to "${config.aj.speakersSuspendOff.script} on" if
  # you later want that.)
  aj.hyprIdle.extraBlackoutCmd = "${config.aj.speakersSuspendOff.script} off";

  # Hard backstop for the case the 5-min blackout can't catch: while audio plays
  # (a Discord voice call, an autoplaying tab) the PipeWire idle inhibitor freezes
  # hypridle, so the speakers-off never fires and the amp stays on all day. This
  # watches raw input instead of idle, so after 30 min of no keyboard/mouse/touch
  # it cuts the speakers regardless of audio. Lower the number if 30 min is too
  # long a grace period; it only matters while something is holding audio open.
  aj.hyprIdle.inputCutoffSecs = 1800;
  aj.hyprIdle.inputCutoffCmd = "${config.aj.speakersSuspendOff.script} off";

  # The morning alarm is now owned by the voice-assistant orchestrator (runtime
  # schedule, plays through the Firefox/Navidrome web player) — not a Nix timer.
  # See voice-assistant/orchestrator/alarm.py.

  # MT7925 wifi reliability (L1 ASPM disable + connectivity watchdog) lives in
  # ../../modules/wifi-reliability.nix. That targets ASPM per-device rather than
  # the system-wide pcie_aspm=off kernel param, so no reboot is needed.

  # Quickshell UI scale — compensates for higher DPI at Hyprland scale=1.
  # ThinkPad uses the QML fallback (1.25); adjust this value to taste.
  environment.sessionVariables = {
    QS_UI_SCALE = "1.75";
    # Declares that the desk speakers (Kasa plug via HA, scripts/speakers.sh)
    # hang off this host, which makes Quickshell render its speaker toggle in
    # the topbar. A capability flag, not a hostname check: if the speakers move
    # machines, set it on that host instead and the icon follows.
    QS_SPEAKERS = "1";
    # Cursor for the user session (Hyprland). Overrides the common mkDefault 32
    # for this host's HiDPI panel.
    XCURSOR_THEME = "Breeze_Hacked";
    XCURSOR_SIZE = "48";
  };

  # Hyprland per-host overrides — loaded last (99-) so they win over dotfiles
  # defaults. `env =` registers the cursor theme/size for spawned clients;
  # `exec-once = hyprctl setcursor` applies it inside Hyprland itself.
  #
  # Known issue (not fixed here — it's upstream): the cursor renders oversized at
  # the greeter and at early desktop, self-correcting only once a scale-change
  # redraw occurs. Confirmed via reboot tests to be independent of theme, of
  # every XCURSOR_SIZE/theme setting, of the external monitor, and unaffected by
  # no_hardware_cursors / enable_hyprcursor / use_cpu_buffer — i.e. a Hyprland
  # 0.52.1 HiDPI cursor-scaling bug, not a config error. Size is set to 48 (down
  # from 72) partly to reduce how jarring that startup cursor is. Full writeup:
  # memory/2026-08-17 framework cursor oversized at boot.md.
  environment.etc."hypr/conf.d/99-host.conf".text = ''
    env = XCURSOR_THEME,Breeze_Hacked
    env = XCURSOR_SIZE,48
    exec-once = hyprctl setcursor Breeze_Hacked 48

${frameworkSizeRules}

${frameworkWorkspaceRules}

    # Samsung external monitor workspace row. Keep laptop spacing compact while
    # giving tiled windows on the ultrawide more breathing room.
    workspace = 101, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 102, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 103, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 104, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 105, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 106, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 107, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 108, monitor:DP-1, gapsin:12, gapsout:36
    workspace = 109, monitor:DP-1, gapsin:12, gapsout:36
  '';

  # Kanata layout — identical to ThinkPad for now; diverge here as needed.
  environment.etc."kanata/kanata-internal.kbd".source = ./kanata/kanata-internal.kbd;

  # Syncthing peers — every other host this machine should sync with.
  aj.syncthing.devices = {
    thinkpad-t14.id = "JGO6ECN-PM4ILSY-YMPRV7C-A4MR5L5-JQAOCFQ-UKXMT4N-UE6CYJE-PLDVXAB";
    qwerty.id       = "F4NZQDP-JYNM45X-6M4J5QE-UY4RI3E-DYCRDWS-BX2L6KF-SIW3M3I-WG7I5AR";
  };

  # SSH public keys for the local git server on this machine.
  # Add the Framework's own ed25519 key here after first boot.
  aj.gitServer.authorizedKeys = [
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDGb60AEnOZcVGE+gU1ogT8Hen4VKFj/t+Y+/8tKyldvEf3gDpsdQk0q0QQUrmSCIsXATwItxebzGw/LIwTLN0YyRD55dF34UkRvVTHFJNSBnCQnpvlozbr6Q3u1ZHtETzX43ypGbHp7SfSjYFZIxjYQGlP7oXJkiL0kUvrFqh7cslIZl62/FzCsZIxJLojlWlscHMnYIqxlgSs5EZZ02sVp4/q85YkfNqL+j00rzD634bLTE/AbsKrcr37jLQkvlWMZU25B2owOjPFg0zb7G0dOE7q7g688MqUkWl/my4L6giKo27pov7abLJWEuvRYvViMGMegcPbSA4IpoRtYUMiBV1G9jIUgPxjfovdZzIh5OkqoFjawa299VaY/G6ZPc9GYVuy8w+gLBF+LQZfyDojBEIKSlx/JtDOQd90iepr6eoQZrX6G6AsswhWOswtWY8vXOHohGVUuAjHujKLxv212c1G1LIhBYLGRtV5wxVnR4wMcEc9gUL9iVScwmM/Ohs= aaronjan98@gmail.com"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBpHu1YwxlgUENahANYgmkk2cNEGOEcurdNJQMIVR8PF aj@framework-13"
  ];

  # SSH public keys for logging in as aj on this machine.
  users.users.aj.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK+2LbKzQXnAojIRQPRsSBe6LwseuXyiyvByfzJA85E2 aj@thinkpad-t14"
    "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDGb60AEnOZcVGE+gU1ogT8Hen4VKFj/t+Y+/8tKyldvEf3gDpsdQk0q0QQUrmSCIsXATwItxebzGw/LIwTLN0YyRD55dF34UkRvVTHFJNSBnCQnpvlozbr6Q3u1ZHtETzX43ypGbHp7SfSjYFZIxjYQGlP7oXJkiL0kUvrFqh7cslIZl62/FzCsZIxJLojlWlscHMnYIqxlgSs5EZZ02sVp4/q85YkfNqL+j00rzD634bLTE/AbsKrcr37jLQkvlWMZU25B2owOjPFg0zb7G0dOE7q7g688MqUkWl/my4L6giKo27pov7abLJWEuvRYvViMGMegcPbSA4IpoRtYUMiBV1G9jIUgPxjfovdZzIh5OkqoFjawa299VaY/G6ZPc9GYVuy8w+gLBF+LQZfyDojBEIKSlx/JtDOQd90iepr6eoQZrX6G6AsswhWOswtWY8vXOHohGVUuAjHujKLxv212c1G1LIhBYLGRtV5wxVnR4wMcEc9gUL9iVScwmM/Ohs= aaronjan98@gmail.com"
  ];

  # SSH — open for remote access now that this machine stays home as a server.
  services.openssh = {
    enable = true;
    listenAddresses = lib.mkForce [
      { addr = "127.0.0.1"; port = 22; }
      { addr = "::1"; port = 22; }
      { addr = "0.0.0.0"; port = 22; }
    ];
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];

  # This machine stays available as a home-service host. Let Hyprland/hypridle
  # black out displays, but do not let logind suspend the system itself.
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandleLidSwitchDocked = "ignore";
    HandleSuspendKey = "ignore";
    HandleHibernateKey = "ignore";
    IdleAction = "ignore";
  };

  # Set at initial install — update this to match the actual NixOS installer version used.
  system.stateVersion = "25.11";
}
