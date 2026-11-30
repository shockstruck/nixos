{ flake, pkgs, ... }:

{
  imports = [
    flake.inputs.nixos-hardware.nixosModules.lenovo-thinkpad
    flake.inputs.nixos-hardware.nixosModules.common-cpu-intel
    flake.inputs.nixos-hardware.nixosModules.common-pc-ssd
  ];

  boot.kernelModules = [ "kvm-intel" ];

  services.fprintd.enable = true;

  # Fingerprint auth is limited to prompts that need a person present: sudo and
  # the polkit-1 service Bitwarden's system-authentication unlock goes through.
  # `enablePam = false` keeps pam_fprintd out of every other PAM service; in
  # particular it stays out of `login`/greetd, where it blocks password entry.
  # Noctalia's lock screen does not use PAM for fingerprint: it talks to fprintd
  # directly over D-Bus. Each enabled service keeps the password as a fallback,
  # so a missing enrollment or a failed swipe never locks the user out.
  # Enroll with `fprintd-enroll` (see README) before relying on it.
  services.fprintd.enablePam = false;
  security.pam.services.sudo.fprintAuth = true;
  security.pam.services.polkit-1.fprintAuth = true;

  systemd.services.keyboard-backlight-default = {
    description = "Enable the ThinkPad keyboard backlight after boot";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-backlight@leds:tpacpi::kbd_backlight.service" ];
    unitConfig.ConditionPathExists = "/sys/class/leds/tpacpi::kbd_backlight/brightness";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.brightnessctl}/bin/brightnessctl --device=tpacpi::kbd_backlight set 100%";
    };
  };

  # The ThinkPad forgets the keyboard-backlight level across suspend, so save the
  # LED's raw sysfs value before sleep and replay it when the machine wakes. The
  # value can legitimately be 0, so the saved file's presence, not its content,
  # decides whether there is anything to restore.
  systemd.services.keyboard-backlight-sleep = {
    description = "Save and restore the ThinkPad keyboard backlight across sleep";
    wantedBy = [ "sleep.target" ];
    before = [ "sleep.target" ];
    unitConfig.StopWhenUnneeded = true;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      RuntimeDirectory = "keyboard-backlight";
    };
    script = ''
      led=/sys/class/leds/tpacpi::kbd_backlight/brightness
      state="$RUNTIME_DIRECTORY/brightness"

      [ -n "$RUNTIME_DIRECTORY" ] || exit 0
      [ -r "$led" ] || exit 0

      level="$(cat "$led")"
      case "$level" in
        "" | *[!0-9]*) exit 0 ;;
      esac

      printf '%s\n' "$level" > "$state"
    '';
    preStop = ''
      led=/sys/class/leds/tpacpi::kbd_backlight
      state="$RUNTIME_DIRECTORY/brightness"

      [ -n "$RUNTIME_DIRECTORY" ] || exit 0
      [ -r "$state" ] || exit 0
      [ -w "$led/brightness" ] || exit 0

      level="$(cat "$state")"
      case "$level" in
        "" | *[!0-9]*) exit 0 ;;
      esac

      max=""
      if [ -r "$led/max_brightness" ]; then
        max="$(cat "$led/max_brightness")"
      fi
      case "$max" in
        "" | *[!0-9]*) exit 0 ;;
      esac

      # A digits-only value can still be too large for the shell to compare; the
      # comparison itself must succeed, so a failed one skips the write instead
      # of falling through to it.
      [ "$level" -le "$max" ] || exit 0

      printf '%s\n' "$level" > "$led/brightness"
    '';
  };
}
