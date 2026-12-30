# Component inventory

Captured against `origin/main` @ `905e680` (2026-12-30). This doc is not
imported by the flake and does not affect the build; it is a living inventory
that must be re-verified against `main` whenever the flake changes.

## Flake inputs

Every top-level input of `flake.nix`, with its declared source URL and the locked
rev recorded in `flake.lock` (12-char rev shown). The URL refs below are the
declared refs from `flake.nix`; they match each lock node's `original.ref`
(`nixos-unstable`, `v1.7.0`, `v5.8.0`).

| Input | Source URL | Locked rev | Follows |
| --- | --- | --- | --- |
| nixpkgs | `github:nixos/nixpkgs/nixos-unstable` | `c4761e97a7a1` | — |
| nix-darwin | `github:LnL7/nix-darwin` | `2f904fcb274f` | nixpkgs |
| home-manager | `github:nix-community/home-manager` | `eb92f53d53ba` | nixpkgs |
| disko | `github:nix-community/disko` | `2e99380b326b` | nixpkgs |
| flake-parts | `github:hercules-ci/flake-parts` | `63bf28d1422c` | — |
| nixos-hardware | `github:NixOS/nixos-hardware` | `d53962be76d4` | nixpkgs |
| nixos-unified | `github:srid/nixos-unified` | `636397c4ba9d` | — |
| stasis | `github:saltnpepper97/stasis/v1.7.0` | `6bdcd3423ebf` | nixpkgs, flake-parts |
| nix-index-database | `github:nix-community/nix-index-database` | `ba314c10f17f` | nixpkgs |
| nixvim | `github:nix-community/nixvim` | `12e8f8b1de16` | nixpkgs, flake-parts |
| luciole | `github:noctalia-dev/luciole` | `d664822f8de2` | nixpkgs |
| noctalia | `github:noctalia-dev/noctalia-shell/v5.8.0` | `102ad37c506c` | nixpkgs |
| nix-cachyos-kernel | `github:xddxdd/nix-cachyos-kernel/release` | `70b9fba33d2b` | flake-parts (not nixpkgs: upstream forbids it) |

Inputs that follow `nixpkgs`: `nix-darwin`, `home-manager`, `disko`,
`nixos-hardware`, `stasis`, `nix-index-database`, `nixvim`, `noctalia`, `luciole`.
`nix-cachyos-kernel` follows only `flake-parts` and keeps its own `nixpkgs`, so the Hydra-built kernels hit the `lantian` binary cache; the console boots its `linuxPackages-cachyos-latest` (`modules/nixos/console/kernel.nix`). `stasis` and `nixvim` additionally follow `flake-parts`. `flake-parts` pins its
own `nixpkgs-lib` (`nix-community/nixpkgs.lib`), `nixvim` its own `systems`
(`nix-systems/default`, `future-26.11`); `nixos-unified` has no inputs.
`stasis` provides the idle manager consumed by `modules/home/idle.nix`; `luciole` provides the file manager consumed by `modules/home/luciole.nix`.

The flake is wired via `inputs.nixos-unified.lib.mkFlake` (autowiring), for systems
`x86_64-linux`, `aarch64-linux`, `aarch64-darwin`.

## Hosts

All three hosts are `x86_64-linux` NixOS configurations under
`configurations/nixos/`. `desktop` and `laptop` import
`self.nixosModules.default` + `self.nixosModules.gui` +
`inputs.disko.nixosModules.disko` plus their local
boot/hardware/graphics/power/storage modules. `console` is a hardware variant
of `desktop` (same AMD CPU/GPU, single NVMe, LUKS2/TPM2 layout): it imports
`self.nixosModules.default` + `self.nixosModules.console` (not `gui`) +
`inputs.disko.nixosModules.disko`, reuses `desktop`'s boot/hardware/power/storage
files by path, and supplies its own `graphics.nix` (no ROCm OpenCL/Ollama;
`rocmPackages.rocm-smi` only, for GPU telemetry):

| Host | Config | Hostname | Host platform | State version | Local imports |
| --- | --- | --- | --- | --- | --- |
| desktop | `configurations/nixos/desktop/default.nix` | `desktop` | `x86_64-linux` | `24.11` | `./boot.nix`, `./hardware.nix`, `./graphics.nix`, `./power.nix`, `./storage.nix` |
| laptop | `configurations/nixos/laptop/default.nix` | `laptop` | `x86_64-linux` | `24.11` | `./boot.nix`, `./hardware.nix`, `./graphics.nix`, `./power.nix`, `./storage.nix`, `./echo-flashing.nix`, `./esp-flashing.nix`, `./switch-rcm.nix` |
| console | `configurations/nixos/console/default.nix` | `console` | `x86_64-linux` | `26.05` | `../../../modules/nixos/console/project-alpha-runner.nix`, `../../../modules/nixos/console/project-alpha-egress.nix`, `../desktop/boot.nix`, `../desktop/hardware.nix`, `../desktop/power.nix`, `../desktop/storage.nix`, `./graphics.nix` |

`configurations/nixos/console/default.nix` (console only): `nix.settings.extra-substituters`
appends `https://attic.panic.ac/nixos` to nixpkgs' substituters and
`extra-trusted-public-keys` appends the `nixos` Attic signing key, so daemon-driven
substitution (`nix run`, `nixos-rebuild`) can use the private cache while signature
verification stays on. `nix.settings.netrc-file = "/etc/nix/attic.netrc"` points the
daemon at a root-owned mode-0600 netrc holding its console pull-only credential,
provisioned on the host outside the store.

`configurations/nixos/desktop/default.nix` (desktop only): the same Attic
`nix.settings` block — `extra-substituters` appends `https://attic.panic.ac/nixos`,
`extra-trusted-public-keys` appends the `nixos` Attic signing key, and
`netrc-file = "/etc/nix/attic.netrc"` points the daemon at a root-owned mode-0600
netrc holding its desktop pull-only credential, provisioned on the host outside
the store.

`configurations/nixos/laptop/default.nix` (laptop only): the same Attic
`nix.settings` block — `extra-substituters` appends `https://attic.panic.ac/nixos`,
`extra-trusted-public-keys` appends the `nixos` Attic signing key, and
`netrc-file = "/etc/nix/attic.netrc"` points the daemon at a root-owned mode-0600
netrc holding its laptop pull-only credential, provisioned on the host outside
the store.

`configurations/nixos/desktop/hardware.nix` (so desktop and console, not
laptop) prepends `hardware.firmware` with a local `runCommand` package of the
five Navi 31 GC 11.0.0 blobs (`amdgpu/gc_11_0_0_{me,mec,mes1,mes_2,pfp}.bin`),
each a hash-pinned `fetchurl` from linux-firmware commit `9a7c283f` (AMD's
revert of the 2026-08/09 GC 11.0.0 updates), shadowing nixpkgs'
linux-firmware 20260916 copies of those files only; to be dropped once
nixpkgs ships a newer linux-firmware tag.

`configurations/nixos/laptop/hardware.nix` (laptop only): the ThinkPad
`nixos-hardware` modules (`lenovo-thinkpad`, `common-cpu-intel`,
`common-pc-ssd`), `boot.kernelModules = [ "kvm-intel" ]`, `services.fprintd.enable`
with `services.fprintd.enablePam = false` and sufficient
`security.pam.services.{sudo,polkit-1}.fprintAuth` (fingerprint only for
person-present prompts; absent from `login`/greetd), and two systemd
oneshots over the `tpacpi::kbd_backlight` LED. `keyboard-backlight-default`
(`wantedBy multi-user.target`, after
`systemd-backlight@leds:tpacpi::kbd_backlight.service`, with a
`ConditionPathExists` on the LED) sets the backlight to 100% at boot with
`brightnessctl`. `keyboard-backlight-sleep` is `wantedBy` and `before`
`sleep.target`, with `StopWhenUnneeded`, `RemainAfterExit` and a private
`RuntimeDirectory`; its `script` copies the LED's raw sysfs `brightness` value
(a real `0` included) into `$RUNTIME_DIRECTORY` before sleep, and its `preStop`
writes it back when wake makes the unit unneeded, skipping when the LED or a
digits-only saved value is absent rather than restoring a stale level or a
default.

`configurations/nixos/laptop/default.nix` (laptop only): `environment.systemPackages
= [ pkgs.python3 ]` — the nixpkgs `python3` interpreter, installed system-wide
for the laptop. Temurin 11 moved to `graphics.nix`.

`configurations/nixos/laptop/graphics.nix` (laptop only): the T500's NVIDIA
layer — `nixpkgs.config.cudaCapabilities = [ "7.5" ]`, the `nvidia_uvm` kernel
module, `hardware.graphics` with 32-bit support, the proprietary driver with
`hardware.nvidia.prime.offload` (iGPU `PCI:0:2:0`, T500 `PCI:1:0:0`) and
`offload.enableOffloadCmd`, and `services.xserver.videoDrivers = [ "nvidia" ]`.
The same module installs `temurin-bin-11-with-gl`: `symlinkJoin` of Eclipse
Temurin JDK 11 with `wrapProgram` on `bin/java`. The wrapper uses
`--prefix LD_LIBRARY_PATH` with the pinned nixpkgs `libGL` (`libglvnd`, via
`lib.makeLibraryPath`). Child JVMs inherit the path, so a launch through the
laptop's system `java` needs no extra command prefix.
The module keeps `rsps-with-gl` (`pkgs.writeShellApplication`),
which takes an existing launch command: usage is
`rsps-with-gl <existing command and arguments>`, for example
`rsps-with-gl java -jar /path/to/client.jar`. It prepends the pinned nixpkgs
`libGL` (`libglvnd`, via `lib.makeLibraryPath`) to `LD_LIBRARY_PATH` for that
one process only, keeps a nonempty inherited path without adding an empty path
segment, and `exec`s the command unchanged, so Java, GPU and PRIME-offload
choices stay with the caller; it does not log the arguments. With no command it
prints usage and exits non-zero. The stock `runelite` package already supplies
`libGL` and is unchanged, and hardware rendering of the actual RSPS client is
not verified here.

`configurations/nixos/laptop/echo-flashing.nix` (laptop only): `environment.systemPackages
= [ firebreak uv android-tools libusb1 curl chromium ]` (firebreak from
`packages/firebreak.nix` via `callPackage`); `users.groups.plugdev` plus
`plugdev` in `extraGroups` for each `config.myusers` user; and
`services.udev.packages` with one
`writeTextFile` installing `/lib/udev/rules.d/51-echo-flashing.rules` (firebreak's
eight README rules, `MODE="0660"`, `GROUP="plugdev"`, `TAG+="uaccess"`, plus
`ID_MM_DEVICE_IGNORE` for tty `0e8d:0003` and `1949:2007`). Not
`services.udev.extraRules`, whose `99-local.rules` sorts after the uaccess step.

`configurations/nixos/laptop/esp-flashing.nix` (laptop only): `environment.systemPackages
= [ esphome esptool espflash arduino-cli picocom ]`; `boot.kernelModules = [ "usbserial"
"cp210x" "ch341" "ftdi_sio" "cdc_acm" ]` for the USB-serial bridges; `users.groups.dialout`
plus `dialout` in `extraGroups` for each `config.myusers` user; and `services.udev.packages`
with one `writeTextFile` installing `/lib/udev/rules.d/51-esp-flashing.rules`. The rule file
matches vendor-wide for the ESP/Arduino bridge vendors `10c4` (CP210x), `1a86` (WCH
CH340/CH9102/CH343/CH341A), `0403` (FTDI) and `303a` (Espressif native USB): one
`SUBSYSTEM=="usb"` node rule and one `SUBSYSTEM=="tty"` rule per vendor (`MODE="0660"`,
`GROUP="dialout"`, `TAG+="uaccess"`), with `ID_MM_DEVICE_IGNORE="1"` on the tty rule so
ModemManager leaves the serial port alone mid-flash. Vendor-wide rather than a fixed PID list
so bootloader re-enumeration and other parts of the same bridges are covered. Like
`echo-flashing.nix`, it is a udev package rather than
`services.udev.extraRules`, whose `99-local.rules` sorts after the uaccess step.

`configurations/nixos/laptop/switch-rcm.nix` (laptop only): `services.udev.packages` with one
`writeTextFile` installing `/lib/udev/rules.d/51-switch-rcm.rules`, a single rule
`SUBSYSTEM=="usb", ATTRS{idVendor}=="0955", ATTRS{idProduct}=="7321", TAG+="uaccess"`, letting
the active seat user open a Switch 1 in RCM/APX mode (vendor `0955` NVIDIA, product `7321`) for
a browser WebUSB payload tool. No `MODE` or `GROUP`. Like the two flashing modules, a udev
package rather than `services.udev.extraRules`, whose `99-local.rules` sorts after the uaccess
step.

`configurations/home/kevin.nix` defines the shared home configuration (`me =
{ username = "kevin"; … }`, imports `self.homeModules.default`,
`home.stateVersion = "26.05"`), used by `desktop` and `laptop`.
`configurations/home/console/kevin.nix` is the console's own, smaller Home
Manager profile (`me` + `self.homeModules.{me,nix,gc,git,ssh,theme,hyprland,
noctalia,kitty,brave,shell,neovim,direnv,nix-index,archives,luciole}` — the theme/hyprland/
Noctalia/kitty modules back the desktop session from
`modules/nixos/console/desktop.nix`, `brave` carries Kevin's "basic apps" ask,
paired with the managed policy imported by `console/desktop.nix`, and
`shell`/`neovim`/`direnv`/`nix-index` give the console the same zsh/
powerlevel10k shell as desktop/laptop; still no `idle` — stasis
(`modules/home/idle.nix`) would lock/suspend a couch session with no
keyboard at hand — and no
`packages`/`bitwarden`; `luciole` (imported explicitly) is the one app lifted
out of the desktop set, the file manager the shared Noctalia dock pins;
`wayland.windowManager.hyprland.extraConfig` adds
`hl.on("hyprland.start", …)` running `hl.exec_cmd("opengameinstaller --hidden")`
(concatenated with `modules/home/hyprland.nix`'s own `extraConfig`), so OGI
starts once per desktop session with only its tray icon in Noctalia's bar; imports
`./heroic.nix` by relative path, a `home.activation` script that merges
`defaultSettings.addSteamShortcuts = true` into the mutable
`~/.config/heroic/config.json` at activation so games Heroic installs land in
Steam's library for Big Picture; imports `./limo.nix` by relative path,
console-only, `home.packages = [ pkgs.limo ]` plus `xdg.mimeApps.enable` and
`defaultApplications."x-scheme-handler/nxm" = "limo.desktop"` so Limo is the
default Nexus Mods `nxm://` handler for this desktop session — Nexus Mods
discontinued its own cross-platform app in January 2026, and Limo deploys
mods into the game directory itself, so no launch hook is needed for Steam,
OGI or Heroic titles; imports `./qbittorrent.nix` by relative path,
console-only, `systemd.user.services.qbittorrent-nox` running `qbittorrent-nox`
as kevin with a Nix-generated `qBittorrent.conf` copied into
`~/.local/share/qbittorrent-nox` on every start — WebUI on `127.0.0.1:8080`
with `WebUI\LocalHostAuth=false`, so OpenGameInstaller's qBittorrent client
works with no credential in the source; a user service rather than
`services.qbittorrent` because that module sets `ProtectHome`), selected via
`modules/nixos/common/myusers.nix`'s `myhome.dir` option, which the console
host sets to `self + /configurations/home/console`. The subdirectory has no
`default.nix`, so neither nixos-unified autowiring nor `myusers`'s own
directory scan (which only reads regular files) picks it up as a sibling
profile. `configurations/darwin/example.nix` is the un-wired nix-darwin
example configuration.

## Imported modules

### Home modules — `modules/home/`

`modules/home/default.nix` auto-imports every sibling entry whose name is not
`default.nix` via `attrNames (readDir ./)`; directory entries (`neovim`, `theme`)
resolve to their `default.nix`.

| Module | Purpose |
| --- | --- |
| `archives.nix` | `home.packages`: `zip`, `unzip`, `p7zip`; imported explicitly by `configurations/home/console/kevin.nix` since that profile has no `default.nix` and misses this directory's `readDir` autowiring |
| `bitwarden.nix` | Bitwarden vault config + `bw-ssh-pull` helper script |
| `brave.nix` | `programs.brave-origin.enable` + Bitwarden extension; activation script merges `brave.location_bar_is_wide=true` into the profile's `Preferences` (no policy exists for this pref) |
| `direnv.nix` | direnv setup (`programs.direnv` with `nix-direnv`) |
| `fastfetch.nix` | fastfetch with the NGR logo; `noctalia` fastfetch theme colored from the Nullscapes palette (terminal-only) (`config.theme.nullscapes`) and activated via `"theme": "noctalia"` |
| `gc.nix` | Home-manager garbage collection |
| `git.nix` | Git config (`programs.git`, `lazygit`) + aliases (`g`, `lg`) |
| `idle.nix` | stasis idle manager (`services.stasis`, imported via `flake.inputs.stasis.homeModules.default`): a RUNE plan with `lock_screen` at 300 s, `dpms` at 330 s and `suspend` at 1800 s (`timeout`s are relative to the previous step firing); the idle and pre-sleep steps (`prepare_sleep_command`) run Noctalia's shell-native lock screen (`noctalia msg session lock`), `enable_dbus_inhibit true` honors session-bus inhibitors, and `dpms` restores outputs on wake; `pause_on_lid_close false` keeps the plan running with the lid closed (physical input still resets it; stasis ignores the key before v1.7.0); `services.stasis.package` is the upstream package with two process-driven tests skipped via `checkFlags` for the Nix build sandbox; not imported by the console profile |
| `kitty.nix` | Kitty terminal config (Nullscapes palette, `background_opacity = "0.76"`) |
| `me.nix` | User config options (`me.username`, `me.fullname`, `me.email`) |
| `neovim/default.nix` | Imports nixvim home module; `programs.nixvim = import ./nixvim.nix` |
| `neovim/nixvim.nix` | nixvim configuration for neovim |
| `hyprland.nix` | Hyprland compositor home config; `wayland.windowManager.hyprland` (`configType = "lua"`, `systemd.enable = true`) providing the Lua `settings` (input defaults, MacTahoe border/background colours from `config.theme.mactahoe`) and `extraConfig` (a per-output rule scaling any output whose mode is ≥ 3840×2160 to 2, the Noctalia shell verbs via `noctalia msg`, media/brightness keys, and the shared lid-switch bind); keybinds incl. `noctalia msg session lock`; cursor is `home.pointerCursor` (Adwaita, size 24) |
| `luciole.nix` | Luciole file manager: imports `flake.inputs.luciole.homeModules.default`, `programs.luciole.enable`, `xdg.mimeApps` default for `inode/directory`, and `xdg.dataFile` installing Luciole's D-Bus service as `org.freedesktop.FileManager1`; autoloaded on desktop/laptop, imported explicitly by `configurations/home/console/kevin.nix` |
| `nextcloud.nix` | Nextcloud desktop client (`services.nextcloud-client`, autostarted in background) + `home.packages` for its desktop entry and D-Bus integration files |
| `nix-index.nix` | nix-index database setup |
| `nix.nix` | Nix client settings |
| `noctalia.nix` | Noctalia V5 shell (`programs.noctalia`, systemd user service); active palette MacTahoe (`theme.custom_palette = "mactahoe"`), `eldritch` exported as a selectable custom palette; `package` is the pinned flake's default build; `lockscreen.fingerprint = true` pins the v5.6.0 default so the lock screen reads fprintd over D-Bus (inert on hosts without fprintd) |
| `packages.nix` | `home.packages` list + `programs.*` (see below) |
| `shell.nix` | Shell config (zsh, p10k, eza aliases, bash/zsh init); `home.packages = [ ripgrep ]` + `programs.{eza,fzf,bat}.enable`; guarded Homebrew `brew shellenv` in `programs.bash.initExtra` and `programs.zsh.initContent`, evaluated only when `/home/linuxbrew/.linuxbrew/bin/brew` is executable |
| `ssh.nix` | `programs.ssh` github.com host config (SHOA-1092) |
| `theme/default.nix` | Aggregates theme modules → `./eldritch.nix`, `./mactahoe.nix`, `./nullscapes.nix` |
| `theme/eldritch.nix` | Eldritch base16 palette (SHOA-999); still exported as a Noctalia custom palette, no longer the default |
| `theme/mactahoe.nix` | Active theme: `theme.mactahoe` palette (vanilla MacTahoe dark/light, 16 Noctalia m* roles + `terminal`) read by `noctalia.nix` and `hyprland.nix`; GTK theme `MacTahoe-Dark` (`packages/mactahoe-gtk-theme.nix`, tinted from the palette's dark variant), icons `kora` (`kora-icon-theme`), `colorScheme = "dark"` |
| `theme/nullscapes.nix` | Terminal-only theme: `theme.nullscapes` palette (dark, 16 Noctalia m* roles + `terminal`) read by `kitty.nix` and `fastfetch.nix`; sets no GTK theme, icons or cursor |
| `work.nix` | Work-specific config (zsh/bash `initExtra`, e.g. macOS linker `ulimit`) |

### NixOS modules — `modules/nixos/`

| Module | Contents |
| --- | --- |
| `default.nix` | Imports `common`, `./homebrew.nix`, `./multica.nix` and `./opencode-policy.nix`; firmware, `environment.systemPackages = [ pkgs.docker-compose pkgs.lm_sensors pkgs.pciutils pkgs.usbutils ]` (`sensors`, `lspci`, `lsusb` on every host), networkmanager, `nix.settings.experimental-features = [ "nix-command" "flakes" ]` pin, shared `nix.settings.extra-substituters = [ "https://noctalia.cachix.org" ]` and `extra-trusted-public-keys` for Noctalia's upstream cache (merge-only `extra-` fields; hosts keep their Attic blocks), `nixpkgs.config.allowUnfree`, netbird, openssh, timezone `America/Detroit`, docker, zramSwap |
| `homebrew.nix` | Shared Linux Homebrew on every NixOS host: two `pkgs.buildFHSEnv` launchers `environment.systemPackages = [ brew brew-setup ]` using `/home/linuxbrew/.linuxbrew`; `brew` rejects root before executing the installed prefix's `bin/brew`, preserves arguments and status, and prints the setup command when it is absent; `brew-setup` is the explicit, unprivileged first-time entry point, refusing root, a missing/unwritable/unlistable prefix and an existing `bin/brew` or other non-empty prefix, then running the immutable, hash-pinned upstream installer from `Homebrew/install` commit `d17e742` (2026-12-02); the FHS environment adds `curl`, `file`, `gcc`, `git`, `gnumake`, `procps`, `unzip` and `which` over `buildFHSEnv`'s base tools; `programs.nix-ld.enable = true` so dynamically linked Linux executables such as bottles find an interpreter and standard libraries on NixOS; `systemd.tmpfiles.rules` has a creation-only `d` rule for `/home/linuxbrew/.linuxbrew` owned by `brewUser` (`builtins.head config.myusers`, with `:`-prefixed mode and ownership leaving an existing directory untouched) and no cleanup policy, while tmpfiles creates the missing `/home/linuxbrew` parent as root with mode 0755, plus an `L+ /usr/bin/bash` compatibility symlink to `${pkgs.bashInteractive}/bin/bash` so Homebrew's `/bin/bash` shebang resolves on NixOS (which provides `/bin/sh` with `/bin -> usr/bin`); formula binaries stay under the prefix and off the global `PATH`, with guarded interactive-shell `shellenv` integration in `modules/home/shell.nix`; bottles are not promised to run outside the FHS environment |
| `common/default.nix` | Imports `./myusers.nix` |
| `common/myusers.nix` | Declares the `myusers` and `myhome.dir` options and per-user top-level configuration; system-wide `programs.zsh.enable` |
| `multica.nix` | Dedicated `multica` system user (`isSystemUser`, own `multica` group, home `/var/lib/multica` created with mode `700`, `bashInteractive` shell for `sudo -u multica -H opencode auth login` / `multica login`, `extraGroups = [ "systemd-journal" "video" "render" ]` only — no `wheel`/`docker`/`libvirtd`/`networkmanager`/`i2c`, not a Nix `trusted-user`); `environment.systemPackages = [ pkgs.multica-cli pkgs.opencode pkgs.lsof pkgs.vulkan-tools pkgs.mesa-demos ]` (the last three back the operator allowlist's `lsof`, `vulkaninfo` and `eglinfo`); a `systemd.tmpfiles.settings."10-multica-games"` `A+` rule granting `u:multica:rX,d:u:multica:rX` recursively on `/home/kevin/UGI_Games` (no entry on `/home/kevin` itself, absent hosts skipped); `systemd.services.multica-daemon` (`multica daemon start --foreground` as `User`/`Group` `multica`, `wantedBy multi-user.target`, after/wants `network-online.target`, `ConditionPathExists` on `/var/lib/multica/.multica/config.json` so it stays inert before `multica login`, `Restart = "on-failure"`, `RestartSec = 10`; environment `HOME`, `MULTICA_DAEMON_AUTO_UPDATE=false`, `MULTICA_SERVER_URL=https://multica.panic.ac` (outranks `config.json`'s `server_url`; the documented on-host login repeats it as `--server-url`), `MULTICA_OPENCODE_PATH` pinned to the opencode build, `MULTICA_CLAUDE_PATH`/`MULTICA_CODEX_PATH` pinned to a non-existent path so only opencode is exposed, `MULTICA_WORKSPACES_ROOT=/var/lib/multica/multica_workspaces`, `PATH=/run/wrappers/bin:/run/current-system/sw/bin` with `enableDefaultPath = false`; hardening `NoNewPrivileges`, `ProtectHome = "tmpfs"` with `BindReadOnlyPaths = [ "-/home/kevin/UGI_Games" ]` (the game library is the only path under `/home` the unit sees, read-only; skipped where it does not exist), `PrivateTmp`, `ProtectKernelTunables`, `RestrictSUIDSGID`, `ProtectSystem = "strict"` with `ReadWritePaths` the home only). Reaches desktop, laptop and console through `default.nix`; no credential declared. Also exposed as `nixosModules.multica` by nixos-unified autowiring |
| `opencode-policy.nix` | opencode managed config `environment.etc."opencode/opencode.json"`, reaching desktop, laptop and console through `default.nix` (not darwin: `modules/darwin/common` links only `common/`). Top level only `$schema`, `share = "disabled"`, `autoupdate = false`, `plugin = [ "file://<store path of opencode-guard/guard.js>" ]` and `agent.multica-operator` (`mode = "primary"`, `disable = false`, `model = "deepseek/deepseek-flash"`, a read-only diagnostics `prompt`, and a `permission` block: `bash` `"*": "deny"` then an allowlist of read-only commands as `X` and `X *` — unit, session, journal, network, process (`ps`, `pgrep`, `top -b -n1`, `lsof`), kernel (`dmesg`, `lsmod`, `modinfo`, `lscpu`, `systemd-analyze time`/`blame`/`critical-chain`/`security`/`cat-config`, `coredumpctl list`/`info`), hardware and graphics (`vulkaninfo`, `eglinfo`, `nvidia-smi`, `rocm-smi`), Flatpak (`list`/`info`/`ps`/`remotes`/`history`), `nix-store --query`/`-q` and file inspection (`du`, `findmnt`, `getfacl`, `which` alongside `ls`/`cat`/`grep`/…) — then trailing denies for redirection, command substitution, `--option`, `--attachment`, URLs, the multica CLI's `--server-url`/`--profile`/`--workspace-id`, Nix `--store`/`--eval-store`/substituters, `systemctl`/`loginctl`/`systemd-analyze` `-H`/`--host`, the `ss` filter, `lspci` `-q`/`-Q`/`-O` and `lsof` `@host` forms that resolve an agent-chosen name over DNS, `vulkaninfo -o`/`--output`, and `dmesg` clear/console flags (model guidance: opencode matches the unquoted command text, so quoting defeats these); no `nix path-info`, `nix log` or `nix why-depends`, which evaluate flakerefs or realise their installables; `edit` denied except the `multica` user's `multica_workspaces` and, for a daemon run as an ordinary user, `/home/<user>/multica_workspaces` — both the absolute and the `/`-relative form — and within it denied for `opencode.json(c)`, `.opencode/` and `AGENTS.md`; `read`/`external_directory` `"*": "deny"`, allow system paths (now including `/run/booted-system`, absolute and `/`-relative), `/home/kevin/UGI_Games` and below, and the workspaces, then deny secret paths in `~/`, absolute and `/`-relative forms; `webfetch`/`websearch`/`task`/`question` denied), selected by the Multica agent's `--agent multica-operator`. Advisory against a process that owns its workspace root: the `multica` user in `multica.nix` is the boundary. Rendered by a local ordered-object renderer instead of `builtins.toJSON` (which sorts keys) because opencode applies the last matching rule in file order. No provider key: `opencode auth login` stays imperative. Also exposed as `nixosModules.opencode-policy` by nixos-unified autowiring |
| `opencode-guard/` | Not a module (no `default.nix`, so nixos-unified does not wire it): `guard.js`, a dependency-free opencode server plugin referenced from the managed config by `opencode-policy.nix`. For the `multica-operator` agent only, it denies any `bash` call whose full command string has a redirection or process substitution, `$(…)`, a backtick, ANSI-C quoting, brace or parameter expansion, an unterminated quote, a `#` comment, `://`, or a hostname-shaped argument (dotted name, `--flag=` value, or `@host`, also inside a bundled flag such as `-i@host`; file and unit suffixes are exempt only when they are not delegated TLDs) to a command outside its local-only list; inert for every other agent, and denies a session whose agent it never saw. Adds to the `bash` pattern denies, which stay. `replay.mjs` replays a case table through the plugin's hooks with `node` and checks the suffix list against `tlds.txt`, a checked-in copy of the IANA root zone list; nothing in CI runs it |
| `gui/default.nix` | Imports `./brave.nix`, `./flatpak.nix`, `./hyprland.nix`; boot console/quiet/plymouth settings, `services.xserver.enable` |
| `gui/brave.nix` | Managed Brave policy (`environment.etc."brave/policies/managed/policies.json"`), incl. default search provider (Brave Search), force-pinned Bitwarden toolbar entry, and a `3rdparty.extensions` block presetting Bitwarden's managed-storage environment to `vault.panic.ac` (fresh installs only) |
| `gui/flatpak.nix` | Bazaar (`pkgs.bazaar`) plus a `flatpak-remotes` oneshot registering the `flathub` and `flathub-beta` system remotes it shows |
| `gui/hyprland.nix` | Noctalia greeter display manager (cursor `Adwaita`), `programs.hyprland.enable` with `xwayland.enable`, `services.flatpak.enable`, Steam, fonts, Grayjay flatpak service |
| `console/default.nix` | Imports `./session.nix`, `./kernel.nix`, `./performance.nix`, `./input.nix`, `./launchers.nix`, `./streaming.nix`, `./desktop.nix`, `./cec.nix`, `./rgb.nix`, `./power.nix`, `./steamos-manager.nix`, `./context-mesh-proxy.nix`; boot quiet/plymouth settings (no `services.xserver.enable` — gamescope needs no X server stack). Console-only: reaches neither desktop nor laptop |
| `console/session.nix` | `programs.gamescope.capSysNice`, `programs.gamescope.enableWsi` (the Gamescope WSI Vulkan layer, the client-side path for HDR swapchains), `programs.steam` (incl. `remotePlay.openFirewall = true`, which opens the firewall for Steam Remote Play, `gamescopeSession.enable`, `gamescopeSession.args = [ "--mangoapp" "--hdr-enabled" "--adaptive-sync" ]` — HDR10 output and VRR requested from gamescope, the ChimeraOS `gamescope-session-plus` opt-ins, since the GPU drives the HDR/VRR-capable TV directly; SDR content shows at gamescope's default 400 nits, inverse tone mapping off — `gamescopeSession.env = { ENABLE_HDR_WSI = "1"; DXVK_HDR = "1"; }` (the client-side pair ChimeraOS exports with `--hdr-enabled`), `gamescopeSession.steamArgs = [ "-gamepadui" "-steamos3" "-steampal" "-steamdeck" "-pipewire-dmabuf" ]` — the full SteamOS gaming-mode flag set Valve/ChimeraOS/Bazzite all use, replacing the nixpkgs default's desktop-Big-Picture `-tenfoot`; `-steamos3` is what makes Steam's "Switch to Desktop" call `steamos-session-select` at all, `protontricks.enable`, `extraPackages = [ steamos-session-select ]`), `services.greetd` autologin into `console-session` (a loop that reads Steam's "Switch to Desktop" request and starts either `steam-gamescope` or the Hyprland/Noctalia session from `./desktop.nix` — launched through `start-hyprland --path ${config.security.wrapperDir}/Hyprland` from `programs.hyprland.package`, which returns on a clean compositor exit; the "Return to Gaming Mode" path ends it with `hyprctl dispatch exit` when `HYPRLAND_INSTANCE_SIGNATURE` is set — falling back to `tuigreet` when neither is requested), `services.pipewire`/`security.rtkit`, bluetooth (with `hardware.bluetooth.settings` carrying SteamOS's BlueZ `main.conf` tuning from Jovian: `General.MultiProfile`/`FastConnectable`/`KernelExperimental`, `LE.ScanIntervalSuspend`/`ScanWindowSuspend`)/flatpak/polkit/dconf. `console-session` runs `systemctl --user start steamos-manager.service` (the user daemon from `./steamos-manager.nix`, whose unit is bound to `graphical-session.target` that the gamescope session never reaches; failure tolerated) and then `steam-tweaks` (`./launchers.nix`) immediately before `steam-gamescope` on every loop iteration, re-asserting Steam's declared compat-tool mappings and launch options while Steam is guaranteed not running; it also starts `steam-notif-daemon.service` (callpackaged `packages/steam-notif-daemon.nix`; `systemd.user.services.steam-notif-daemon`, `Restart=on-failure`, no `wantedBy`) right before `steam-gamescope` and stops it right after, so the daemon owns `org.freedesktop.Notifications` only while gamescope runs (Noctalia owns it in the Hyprland session) |
| `console/kernel.nix` | `boot.kernelPackages` = `nix-cachyos-kernel`'s `linuxPackages-cachyos-latest` (non-LTO), `.extend`ed so `xone` older than 0.6.0 gets the vendored `console/xone-linux-7.4.patch` (dlundqvist/xone#236, builds against Linux 7.4); `nix.settings.extra-substituters`/`extra-trusted-public-keys` for upstream's `cache.lantian.pub` (`https://cache.lantian.pub/lantian`) and the separately built `cache.xinux.uz` (`https://cache.xinux.uz`). Console-only; desktop and laptop keep nixpkgs' default kernel |
| `console/performance.nix` | CachyOS-style tuning: `services.scx-loader` (`default_sched = "scx_lavd"`, aliased `scx.service`), `services.ananicy` (`ananicy-cpp` + `ananicy-rules-cachyos`), `programs.gamemode`, `vm.max_map_count` sysctl, `vm.mmap_rnd_bits = 28` (NixOS's `55-nixos-aslr-entropy.conf` sets the kernel maximum, 32; at 32 Proton's inherited seccomp filter kills `wine64-preloader` children with SIGSYS), `boot.kernelModules = [ "ntsync" ]` + udev uaccess rule. No `services.lact` on the console: steamos-manager (`./steamos-manager.nix`) owns the amdgpu sysfs knobs there and lactd would re-apply its own profile over Steam's settings (the desktop keeps LACT in `configurations/nixos/desktop/graphics.nix`) |
| `console/input.nix` | `hardware.xone.enable`, `hardware.xpadneo.enable` (Xbox controllers, dongle + Bluetooth), `services.udev.packages = [ pkgs.game-devices-udev-rules ]`, `hardware.uinput.enable` |
| `console/launchers.nix` | `environment.systemPackages`: `heroic`, `protonup-qt`, `mangohud`, `lutris` (`pkgs.lutris.override` with a `buildFHSEnv` wrapper that gives its `multiPkgs` `gtk2 = gtk3`, since nixpkgs marks `gtk2` `meta.problems.broken` and Lutris's FHS env names it only there), `umu-launcher`, callpackaged `opengameinstaller`, `bun` (OGI's NixOS branch expects Bun on PATH and offers no installer), `unrarFatboy` (a `writeShellApplication` named `unrar` wrapping `pkgs.unrar`; reports success when fatboy-unpack's per-volume `unrar x … -idn -kb -y` call exits 6 with unrar's 'start extraction from a previous volume' warning, transparent otherwise), `python3` (interpreter for the umu zipapp OGI downloads under `~/.local/share/OpenGameInstaller/bin/umu/` — OGI's own game flow now resolves `umu-run` through `OGI_UMU_RUN`, which points at the nixpkgs `umu-launcher` above (see `packages/opengameinstaller.nix`), but `python3` stays here for any community addon that still spawns the zipapp path directly); `protonCachyosUserSettings` (`{ PROTON_FSR4_UPGRADE = "1"; }`, hoisted to its own `let` binding — the one source of truth for this dict) passed as callpackaged `protonCachyos`'s (`packages/proton-cachyos-bin.nix`) `userSettings` argument — the FSR 4 upgrade on by default for every game run through the store tool, via that package's `user_settings.py` mechanism; per-game launch environment overrides it — sets `environment.sessionVariables.PROTONPATH` to its `steamcompattool` output (the umu/OGI default Proton, since OGI spreads `process.env` into every `umu-run` it spawns and only overrides `PROTONPATH` per game) and is added to `programs.steam.extraCompatPackages` (merges with `session.nix`'s `proton-ge-bin`); `steamTweaks` (attrset: `compatToolMapping` — appid to compat-tool name, `"0"` = `protonCachyos.steamDisplayName` — `launchOptions` — appid to launch-options string, empty by default — and `protonCachyosUserSettings` — the same binding above, reaching the JSON so the embedded Python can apply it to other Proton-CachyOS copies) rendered to `steamTweaksJson` via `writeText`/`builtins.toJSON`, applied by `steamTweaksApply` (`writeShellApplication` named `steam-tweaks`, `python3.withPackages (ps: [ ps.vdf ])`) — the ChimeraOS `steam-tweaks`/`chimera_app/steam_config.py` model rendered from Nix instead of their downloaded YAML tweaks database (that database is deliberately not adopted: it is tuned for ChimeraOS's own Proton set and would override Proton-CachyOS per title, and pulling a moving remote file at session start is the opposite of declarative); writes `CompatToolMapping` entries into `config/config.vdf` (creating the `InstallConfigStore.Software.Valve.Steam` skeleton if the file does not exist yet) and `LaunchOptions` into every `userdata/<id>/config/localconfig.vdf`, tolerating both `Valve`/`valve` and `Steam`/`steam` key casing, idempotent (skips the write and log line when nothing changed), skipping entirely while Steam is running; also refuses to write, and removes any existing, `CompatToolMapping` entry for a Steam Linux Runtime app id (`RUNTIME_APPIDS`: scout/soldier/sniper/4.0/steamrt4-arm64), `repair_runtimes` deletes a runtime's install tree, `downloading/` entry and manifest when its `appmanifest_<appid>.acf` is `StateFlags 4` but zeroed (`buildid`/`SizeOnDisk` `0` or missing, or no `InstalledDepots`), only under `steamapps` in the main Steam library, so Steam offers it for reinstall from Library → Tools again (ValveSoftware/steam-for-linux#13248, #13199), and `sync_proton_cachyos_defaults` writes the same `user_settings.py` `protonCachyos` gets into every `compatibilitytools.d/proton-cachyos-*-slr*` directory (case-insensitive, symlinks followed, a `proton` file required) that OGI's `auto` picker or Steam's own picker could select instead of the store tool — a fixed marker line lets a rewrite tell "ours, stale" from a user's own file (left alone, one stderr line), and any write error (a read-only directory, for example) is logged and skipped rather than aborting the rest of the script; called from `console-session` (`./session.nix`) before `steam-gamescope`; `systemd.services.chromium-flatpak` installs/updates `org.chromium.Chromium` from Flathub for OGI's genesis-lib addon, mirroring `gui/hyprland.nix`'s `grayjay-flatpak` |
| `console/streaming.nix` | `services.sunshine` (`enable`, `capSysAdmin`, `openFirewall`, `autoStart`) |
| `console/rgb.nix` | `systemd.services.rgb-off` (`Type=oneshot`, `StateDirectory=rgb-off`): switches off the ASUS Aura USB motherboard/fan-header RGB controller (`0b05:19af`) as a client of the OpenRGB server the console already runs (`services.hardware.openrgb` from `configurations/nixos/desktop/hardware.nix`; `wants`/`after` `openrgb.service`, uses `services.hardware.openrgb.package`). A `writeShellApplication` runs `openrgb --config $STATE_DIRECTORY --nodetect --device "TUF GAMING B850M-PLUS WIFI" --mode off` (the controller is named "ASUS " + DMI `board_name`), retrying every 2s up to 30 times while the server is not yet listening or has not detected the controller. `wantedBy` `multi-user.target` and `after`/`wantedBy` the same sleep targets as `./cec.nix`, so it runs at boot and after every resume. Asserts the server is enabled on its default port 6742. Never detects hardware itself and never touches another controller |
| `console/cec.nix` | HDMI-CEC one-touch-play and TV standby over a Pulse-Eight USB-CEC adapter (`pkgs.libcec`'s `cec-client`), modelled on Bazzite's `cec-onboot`/`cec-onsleep`/`cec-onpoweroff`: `cec-onboot` (turns the TV on and sets active source) runs on boot/hotplug via a `services.udev.extraRules` `SYSTEMD_WANTS` rule and on resume via `wantedBy` on the sleep targets; `cec-onsleep`/`cec-onpoweroff` first run `am 0` (turn off the adapter's EEPROM-stored autonomous mode, which libcec documents as what lets the TV/CEC bus wake the host) and then put the TV on standby `before` suspend/hibernate/poweroff; a second udev rule also disables the adapter's own USB remote wakeup, leaving the keyboard, the xone dongle (already armed by its own driver) and the power button as the wake paths |
| `console/power.nix` | `services.logind.settings.Login = { HandlePowerKey = "suspend"; HandlePowerKeyLongPress = "poweroff"; }` — physical power button suspends to RAM (game stays in memory), ~5s hold powers off; modelled on ChimeraOS's `power_off.conf` (generic, non-Deck hardware). Steam's own SteamOS "Suspend" menu item and CEC/controller-wake are already handled by `./session.nix`'s gamescope args and `./cec.nix`/`./input.nix` respectively; no `powerbuttond` (Deck-only, not in nixpkgs) |
| `console/steamos-manager.nix` | Valve's `steamos-manager` (callpackaged `packages/steamos-manager.nix`) behind Steam's Quick Access "Performance" tab: `services.dbus.packages` (system-bus policy/activation and session-bus activation files), `environment.systemPackages` (`steamosctl`), `systemd.services.steamos-manager` (root daemon, `steamos-manager -r --device-config <toml>`, `Type=notify-reload`, `BusName=com.steampowered.SteamOSManager1`, upstream's restart/start-limit values, `wantedBy multi-user.target`) and `systemd.user.services.steamos-manager` (user daemon, same flag without `-r`, `wantedBy graphical-session.target`; started by hand from `console-session` for the gamescope session). `--device-config` bypasses upstream's exact-match DMI device lookup (no upstream config matches this board and there is no generic fallback); the forced TOML (`writeText`) carries `[gpu_performance] driver = "amdgpu"` and `[gpu_power_profile] driver = "amdgpu"` only — `GpuPerformanceLevel1`/`GpuPowerProfile1` over `power_dpm_force_performance_level`, `pp_power_profile_mode`, `pp_dpm_sclk`, `pp_od_clk_voltage` (the overdrive mask from `configurations/nixos/desktop/hardware.nix`), plus the unconfigured `CpuScaling1` (cpufreq governor) and `CpuScheduler1` (starts/stops `scx.service`, the alias of `scx_loader` that `./performance.nix` declares). `[tdp_limit]` deliberately absent: `TdpLimit1` needs a `[tdp_limit.range]` the daemon never derives from the card, so it waits for the console's `power1_cap_min/max/default` readings |
| `console/context-mesh-proxy.nix` | Console-only loopback Context-Mesh token proxy: `systemd.services.context-mesh-proxy` (`wantedBy` `multi-user.target`, after `network-online.target`) runs `context-mesh-proxy.py` (read into the store with `builtins.readFile`) as a `DynamicUser` service listening on `127.0.0.1:8790`. The script allowlists the Context-Mesh `initialize`, `ping`, `tools/list` and `tools/call` methods, the `search`, `get_schema` and `call` tools, and the `context7.`, `deepwiki.` and `octocode.` sources, and forwards them to the Kong gateway, with OAuth tokens from the `auth.panic.ac` token endpoint. The app credential is the encrypted systemd credential `kong-ai-operator-console`, loaded with `LoadCredentialEncrypted` from `/etc/credstore.encrypted/` and gated by `ConditionPathExists`. The unit sets `ProtectHome`, `NoNewPrivileges`, `PrivateTmp`, `RestrictAddressFamilies` to AF_INET and AF_INET6 only, and `Restart = on-failure`. `context-mesh-proxy_test.py` sits beside it and is referenced by neither Nix nor CI |
| `console/desktop.nix` | Imports `../gui/brave.nix` (standalone `environment.etc` entry, carries Brave's managed policy without the rest of `gui/`) and `../gui/flatpak.nix` (Bazaar + the `flatpak-remotes` oneshot; `services.flatpak.enable` is already on via `./session.nix`); `programs.hyprland.enable` with `xwayland.enable`, `services.gvfs`/`services.udisks2` (for the console profile's luciole), `environment.pathsToLink`, `fonts.packages` (Noctalia's icon/text fonts, copied from `gui/hyprland.nix`) — a console-only copy, not an import, of `gui/hyprland.nix`'s system layer; deliberately omits `services.displayManager.noctalia-greeter` (would double-define `services.greetd.settings.default_session` against `./session.nix`), Grayjay, kdeconnect, an explicit gnome-keyring and `services.xserver.enable` |
| `console/project-alpha-runner.nix` | Console-only Project Alpha CI runner, disabled by default (`services.project-alpha-console-runner.enable = false`); all host-side config sits under `mkIf` and the guest evaluation stays lazy, so the default console starts no runner and needs no credential. Under explicit enablement one manual-only `project-alpha-console-runner.service` (no `wantedBy`, `Restart=no`, stopped before `sleep.target`, bounded by `CPUQuota`, `MemoryMax`, `MemorySwapMax`, `RuntimeMaxSec` and `TimeoutStopSec`) runs a dedicated unprivileged user with `kvm` group access on `DevicePolicy=closed`/`DeviceAllow=/dev/kvm rw` only. The unit runs in an empty network namespace with `RestrictAddressFamilies=none`, so it can create no socket at all; systemd connects the isolated egress gateway's AF_UNIX stream socket as the service manager (`OpenFile=`) and passes it as fd 3, so the gateway socket can be root-only and a missing socket fails the unit, and the launcher requires `LISTEN_FDS` of `1` and a socket at `/proc/self/fd/3` before QEMU takes it as `-netdev stream,addr.type=fd,addr.str=3` (no bridge, SLiRP, forwarded port or host mount). `TemporaryFileSystem=/run:ro` and `/var:ro` plus `InaccessiblePaths` for `/nix/var`, both sockets and `/etc/credstore*` hide the host's systemd, D-Bus, Docker, user and broker sockets and the credential key, and `BindPaths`/`ReadWritePaths` expose only the state directory. `SystemCallFilter` starts from `@system-service` plus `seccomp` (QEMU's `-sandbox` needs it) and denies `@privileged`, `@resources`, the socket syscalls and io_uring (which `@aio` would otherwise allow past the address-family restriction); QEMU runs `-sandbox on,obsolete=deny,elevateprivileges=deny,spawn=deny,resourcecontrol=deny`. systemd `LoadCredential` reads one fresh single-use GitHub JIT configuration from a root-provisioned AF_UNIX socket, for a repository-level runner on `project-alpha-rsps/server` only, and the broker must authenticate its caller and follow the pinned rules: request a token for repository ID `1207177553` with `administration: write` and require `repository_selection` = `selected`, exactly that repository and permissions exactly `administration: write` and `metadata: read`; POST the constant `/repos/project-alpha-rsps/server/actions/runners/generate-jitconfig` path on `api.github.com` with redirects off and a fresh random runner name, accepting only 201; prove the repository with GET on `/repos/project-alpha-rsps/server/actions/runners/{runner.id}` with the same token and redirects off and require 200 with the same `id`, `name` and label names; require label names exactly `["project-alpha-rsps-console"]` and no default labels; `runner_group_id` is the default group's integer, confirmed before activation and not recorded here, where the step 2 value must equal it; only a step 2 omission allows step 3's value to be compared, and absence from both is a rejection; and `ephemeral` `true` when present; require decoded `AgentName` (key matched ignoring case) to equal the random name exactly, never comparing `runner.id` with `AgentId`, then apply the guest rules; and on any failure, timeout or odd response send zero bytes on the socket (the launcher rejects an empty credential), DELETE the runner, log a fixed message only, find the runner by its exact random name if the ID is unknown, and refuse further mints until a person confirms the runner list. It declares no organization runner group and applies no workflow/ref allowlist. No key is configured here: if a broker holds one, it is a host-only root-only systemd encrypted credential at `/etc/credstore.encrypted/project-alpha-console-runner-app-key`, loaded only by the broker's own unit with `LoadCredentialEncrypted` and gated by `ConditionPathExists`, as `context-mesh-proxy.nix` does, never in Git (this repository is public), the store, an image, the guest or logs; the module adds no key option and installs the root-only `project-alpha-console-jit-provide` command only when the runner is enabled. The command starts the runner asynchronously, serves one read to the root systemd executor for this unit and credential, and removes the socket. It packs only the guest's own closure into a read-only EROFS image with `nixos/lib/erofs-store-image.nix`, formats a fresh 24 GiB ext4 root in its state directory on every start, and boots the guest headless with `-accel kvm` (4 vCPU / 8 GiB by default), fw_cfg carrying the JIT credential path only, and `-no-reboot`; the images are removed when the unit stops and by a single `ExecStopPost` command after a crash. `console/project-alpha-runner-guest.nix` is the standalone minimal x86_64 guest evaluated from the pinned nixpkgs (not the workstation config): read-only store bind, DHCP through the gateway, no sudo, SSH or Nix daemon socket (`nix.daemon.enable = false`), Git and JDK 21, and one root bootstrap that reads the root-only fw_cfg `raw` attribute once, then runs `console/project-alpha-jit-state.sh` (a committed fragment embedded with `builtins.readFile`) with `TMPDIR=/run`, the guest's literal `https://github.com/project-alpha-rsps/server`, the runner root and the runner user. The decoder materialises only the pinned runner's `.runner`/`.credentials` (plus optional `.credentials_rsaparams`) state under the guest-local `RUNNER_ROOT`, rejecting unexpected names with a fixed line that names no key and malformed values, and requiring `.runner` to be an object of unique case-insensitive alphanumeric keys, an `ephemeral` boolean `true` or case-insensitive string `"true"`, a non-empty `workFolder`, an optional `gitHubUrl` that must match `https://github.com/project-alpha-rsps/server` exactly when present and at least one `serverUrl`/`serverUrlV2` present with each one present matching a `*.actions.githubusercontent.com` service host, and writes the jq-normalised object; it then deletes the payload and runs `Runner.Listener run --once` as the unprivileged guest user with no blob in argv or environment, with `ACTIONS_RUNNER_HOOK_JOB_STARTED` pointing at `console/project-alpha-job-started.sh` embedded by `writeShellApplication`, which requires `GITHUB_REPOSITORY_ID` `1207177553` and `GITHUB_SERVER_URL` `https://github.com` from the runner's own context and otherwise prints one fixed line and terminates every process it can signal; upstream ADR 1751 says that hook is not a security control, actions download before it runs and a hook that cannot start only fails the job, so it never replaces the broker rules. The one-JIT-per-start option needs a reviewed mint tool that runs steps 2-6 off the console and, in place of step 1, checks that `GET /repos/project-alpha-rsps/server` returns ID `1207177553`; pasting an unchecked JIT is not acceptable. The bootstrap sets the listener's `PATH` to exactly the store `bin` directories of the job tools in `environment.systemPackages` (`cacert` has none), so `bashInteractive` supplies the `.sh` hook's `bash` and nothing is inherited. It powers the VM off when the listener exits. `console/project-alpha-jit-state_test.py` runs the committed decoder under `bash -euo pipefail` against synthetic payloads (the recorded real shape, casing, service-host and rejection cases, and fixed-line output checks) and `console/project-alpha-job-started_test.py` checks the hook text and runs only a copy whose terminating call is replaced by a recorder under an explicit minimal environment; all five console runner suites run in CI’s `Validate` job. The console host also imports `console/project-alpha-egress.nix`; the runner unit `requires` and is `after` `project-alpha-egress.socket` (A8), so an enabled runner cannot start without the gateway. Both runner files are imported by path from the console host only, so neither becomes a `nixosModules` flake output |
| `console/project-alpha-jit-mint.py` | Off-console mint with repository and runner proof, using the operator's GitHub CLI login. |
| `console/project-alpha-jit-mint_test.py` | Offline fake-API suite in Validate, including cleanup after an attempted mint. |
| `console/project-alpha-jit-provide.py` | Root-only manual `project-alpha-console-jit-provide` command installed only when the runner is enabled; serves one credential to systemd without adding a broker or socket unit. |
| `console/project-alpha-jit-provide_test.py` | Unprivileged one-shot socket suite in Validate. |
| `console/project-alpha-egress.nix` | Console-only egress gateway for the disabled Project Alpha CI guest, disabled by default (`services.project-alpha-console-egress.enable = false`); one `mkIf`, no `wantedBy`, so the default console starts no gateway unit, user, socket or namespace. All unit settings live in `project-alpha-egress/units.json`, which Nix only loads; Nix adds only the `Exec*=` lines, the overlap unit's `iproute2` `PATH`, the gateway `ListenStream` (from `services.project-alpha-console-runner.egressSocket`, asserted to be one socket inside a dedicated `/run/project-alpha-*` directory, created `0700 root:root` by tmpfiles and `DirectoryMode=`), and the relay service's `IPAddressDeny=` from `deny-ipv4.list` plus `deny-ipv6.list` (comments stripped; HAProxy reads the same files). A `-overlap` oneshot refuses when any host route or address overlaps `198.18.0.0/30` and gets `iproute2` on `PATH` because `ip` is not in systemd's default path; `-netns` is the only unit with `CAP_NET_ADMIN` and guards the private namespace before changing it; the `-dns` socket/service answers listed names at `198.18.0.1:53` from `allow-exact.list` plus one-label `*.actions.githubusercontent.com` (A records only; every other type is empty NOERROR, unlisted NXDOMAIN), and a refused TCP handler thread closes only that connection; the `-relay` socket/service runs HAProxy `-db` on `198.18.0.1:443` in the fail-closed order (SNI character check before the exact list, resolve, reject unset, deny list by `-m ip -f`, `set-dst`, fixed 443) with resolver retries under the inspect delay and a fail-closed `deny_probe.py` `ExecStartPre`; the root-only AF_UNIX gateway socket accepts one connection at a time and runs `passt` in the guest namespace with the exact `passtArgs`. `namespace.nft` drops all input/output/forward except established replies and TCP/UDP 53 and TCP 443 to `198.18.0.1`. All five services set `RestrictSUIDSGID=`, `LockPersonality=` and `RestrictRealtime=`; `PrivateDevices=` is enabled only on the relay, DNS and overlap services, and the relay alone caps its journal at 512 lines per 5 minutes because it logs one line per connection. `project-alpha-egress_test.py` sits outside the asset directory and runs without Nix, root or network |

### Darwin modules — `modules/darwin/`

| Module | Contents |
| --- | --- |
| `default.nix` | nix-darwin configuration (TouchID sudo, macOS dock/finder defaults) |
| `common` | Symlink to `../nixos/common` (shared myusers / zsh / home-manager wiring) |

### Flake modules — `modules/flake/`

| Module | Purpose |
| --- | --- |
| `activate-home.nix` | `nix run` activate-home app when no NixOS configurations are wired |
| `devshell.nix` | Default dev shell (`just`, `nixd`, `omnix` — provides `om`) loaded by the repo-root `.envrc`'s `use flake` |
| `neovim.nix` | Packages neovim built from `../home/neovim/nixvim.nix` via nixvim |
| `template.nix` | `nix flake init` templates |
| `toplevel.nix` | Imports nixos-unified flake modules (default + autoWire); formatter `nixpkgs-fmt` |

## Installed package sets

### `home.packages` (from `modules/home/packages.nix`, Desktop applications block incl. Telegram + Signal)

| Group | Packages |
| --- | --- |
| General | `omnix`, `opencode` |
| Desktop applications | `bitwarden-desktop`, `bolt-launcher`, `ente-auth`, `firefox`, `github-desktop`, `gnome-calendar`, `gnome-disk-utility`, `lmstudio`, `looking-glass-client`, `mission-center`, `obsidian`, `netbird-ui`, `paperweight`, `papers`, `proton-authenticator`, `proton-pass`, `proton-vpn`, `protonmail-bridge-gui`, `protonmail-desktop`, `runelite`, `signal-desktop`, `telegram-desktop`, `discord.override { withVencord = true; }`, `vscodium` |
| Unix tools | `age`, `ansible`, `bitwarden-cli`, `cloudflared`, `crane`, `fluxcd`, `gh`, `go-task`, `helmfile`, `kubeconform`, `kubecolor`, `kubectl`, `kubernetes-helm`, `kustomize`, `minijinja`, `mise`, `ranger`, `fd`, `sd`, `sops`, `stern`, `talhelper`, `talosctl`, `terraform`, `tree`, `gnumake`, `yamllint`, `yq-go`, `proton-pass-cli`, `_1password-cli` |
| Nix dev | `cachix`, `nil`, `nix-info`, `nixpkgs-fmt` |
| Other | `less` (man pager) |

### `programs.*` enabled in `modules/home/packages.nix`

`jq`, `btop` (both `enable = true`). `bat`, `fzf`, `eza` moved to
`modules/home/shell.nix`, along with `ripgrep` (`home.packages`), so the
console's `shell` import gets the tools its aliases need.

`modules/home/fastfetch.nix` additionally adds `home.packages = [ pkgs.fastfetch ]`.

### System packages

`environment.systemPackages = [ pkgs.docker-compose pkgs.lm_sensors pkgs.pciutils
pkgs.usbutils ]` in `modules/nixos/default.nix`, `brew` and `brew-setup` from the
shared `modules/nixos/homebrew.nix`, and `[ pkgs.multica-cli pkgs.opencode
pkgs.lsof pkgs.vulkan-tools pkgs.mesa-demos ]` in `modules/nixos/multica.nix`,
on every NixOS host; everything else is installed per-user via home-manager or
by a host profile's own modules.

## Repo-local packages — `packages/`

| Package | File | Notes |
| --- | --- | --- |
| paperweight | `packages/paperweight.nix` | Callpackaged in `modules/home/packages.nix` |
| firebreak | `packages/firebreak.nix` | firebreak `1.14.1` from PyPI (`fetchPypi`), `buildPythonApplication` with `hatchling`, `pyserial` and `pyusb`; `update-checker` dropped (optional import) and `--no-update-check` wrapped in; `postPatch` makes `child_path()` return `sys.path` for the emOS child; `android-tools` on the wrapper `PATH`. Callpackaged in `configurations/nixos/laptop/echo-flashing.nix`; also a flake output |
| mactahoe-gtk-theme | `packages/mactahoe-gtk-theme.nix` | MacTahoe-Dark GTK theme, `tint` argument (defaults are the vanilla MacTahoe values); consumed by `modules/home/theme/mactahoe.nix` |
| wallpapers | `packages/wallpapers.nix` | Wallpaper collection (SHOA-1058, `packages/wallpapers/assets/`); consumed by `modules/home/noctalia.nix` |
| project-alpha-jit-mint | `packages/project-alpha-jit-mint.nix` | Autowired `packages.<system>.project-alpha-jit-mint` flake output for the off-console mint; not installed on any host. |
| opengameinstaller | `packages/opengameinstaller.nix` | OpenGameInstaller front-end, built from the `shockstruck/OpenGameInstaller` fork's `v4.3.1-ss.17` release (fork of `Nat3z/OpenGameInstaller`, same `Build/release` AppImage): AppImage unpacked with `appimageTools.extract`, its `resources/app.asar` run on nixpkgs `electron_43-bin` (the bundled 40.10.2 is EOL in nixpkgs, and nixpkgs' newer locks mark every major below 43 EOL; the `-bin` attribute is used because `electron_43` selects a Chromium source build on Linux; the asar's native modules are all N-API, so the major is free) with no bubblewrap sandbox — needed for OGI's own Play button (pressure-vessel via `umu-run`), since Steam-managed shortcuts no longer route through OGI at launch as of ss.1 (OGI writes the launch environment into the shortcut's `LaunchOptions` and Steam starts the game directly); wrapper execs `systemd-cat -t opengameinstaller --stderr-priority=warning` in front of `electron`, so OGI's stdout/stderr (including `[umu]` lines) land in the journal instead of vanishing when the process is launched from a `.desktop` entry or Steam shortcut — read them with `journalctl -t opengameinstaller`, this package's replacement for the `update/latest.log` the upstream `-Setup.AppImage` would have produced and which this package deliberately does not ship; wrapper also sets `ELECTRON_FORCE_IS_PACKAGED=1` (keeps `app.isPackaged` true on a bare `electron` binary), `APPIMAGE=/run/current-system/sw/bin/opengameinstaller` so OGI's per-game `.desktop` entries (`Exec=<launcher> --game-id=N`) and the Steam re-sync's legacy-executable match still resolve the launcher (Steam shortcuts themselves no longer exec it on Linux), and (as of ss.9) `OGI_UMU_RUN` to `lib.getExe umu-launcher` (the nixpkgs package above) so OGI's Play button and redistributable installer resolve `umu-run` through nixpkgs' FHS-wrapped `steam.buildRuntimeEnv` instead of the upstream umu zipapp OGI downloads, whose pressure-vessel is a generic-Linux dynamically linked binary NixOS refuses to exec; as of ss.12, a game's settings also expose a "Redistributables" repair action (recorded redistributables plus an allowlisted set of common winetricks runtimes, reinstalled into the existing prefix without migrating or touching the Steam shortcut) — routed through the same `OGI_UMU_RUN`-resolved `umu-run`, so no change to this package was needed; as of ss.14, OGI's startup migrations rewrite a stored SteamRip or Fatboy unpack addon entry from `gitlab.com/fat-addons/*` to the ShockStruck forks (`github.com/shockstruck/steamrip-addon`, `github.com/shockstruck/fatboy-unpack`) and reinstall them — addons are runtime user config, so this package pins no addon; as of ss.15, OGI's compat-tool listing (its `auto` Steam-shortcut compat tool and the per-game Proton picker) also scans the tool directories named by `PROTONPATH` and `STEAM_EXTRA_COMPAT_TOOLS_PATHS` and follows symlinked tool directories, so that `auto` can resolve to the store Proton-CachyOS from `console/launchers.nix` when OGI's environment carries those variables (FSR 4 does not depend on it: `steam-tweaks` also seeds every ProtonUp-Qt Proton-CachyOS copy); as of ss.16, a WebTorrent download stages in a visible `<Game>/torrent/` (an existing hidden `.torrent` staging directory is still reused) and setup no longer moves it into `old_files`, and a seeding torrent card gets a Stop seeding action; as of ss.17, OGI's startup migrations add the DODI Repacks addon (`github.com/shockstruck/dodi-addon`) to the addons list when no entry already names it and install it, repairing an entry that is configured but was never cloned — still runtime user config, so this package pins no addon; callpackaged in `modules/nixos/console/launchers.nix` |
| steamos-manager | `packages/steamos-manager.nix` | Valve's SteamOS Manager daemon (`gitlab.steamos.cloud/holo/steamos-manager` `v26.4.1`, `fetchFromGitLab`), `rustPlatform.buildRustPackage` with `cargoLock.lockFile = ./steamos-manager/Cargo.lock` — upstream's lock vendored byte-identical beside the package (all crates.io, no git deps) instead of a `cargoHash`; `doCheck = false` (tests assume Deck hardware and FHS paths); patches `packages/steamos-manager/hardcode-paths.patch` (Jovian-NixOS's, trimmed to the store-path hunks for the daemon's data dirs, D-Bus activation stubs, `dmidecode`, `scx_lavd` (`scx.full`), `iw`/`iwd`/`trace-cmd`, applied through `replaceVars`) and `disable-ftrace.patch` (Jovian's, verbatim: the root daemon's ftrace relay to the absent `steamos-log-submitter`); build inputs mirror Jovian's (`glib`, `pkg-config`, `bindgenHook`, `wrapGAppsNoGuiHook` / `glib`, `gsettings-desktop-schemas`, `speechd-minimal`, `udev`); `postInstall` copies the D-Bus system service/policy, session service and interface XML files, `data/devices/*.toml` and `data/platform.toml` (Deck-only script paths that fail upstream's `is_valid` check and stay off the bus); systemd units are not installed — `modules/nixos/console/steamos-manager.nix` declares them; MIT; `mainProgram = "steamosctl"`; tracked by the weekly `nix-update` pass like the other packages (re-check the patches after a bump) |
| proton-cachyos-bin | `packages/proton-cachyos-bin.nix` | CachyOS's Proton fork (FSR 4 / OptiScaler auto-injection); not in nixpkgs, fetches upstream's prebuilt `-slr` release tarball (`x86_64_v3` asset) via `fetchurl`, `outputs = [ "out" "steamcompattool" ]` in the `proton-ge-bin` shape, `dontConfigure`/`dontBuild`/`dontFixup` (fixup would corrupt the Wine binaries and pressure-vessel scripts), `compatibilitytool.vdf` renamed to the stable display name held in `steamDisplayName` (hoisted to `let`, exposed as `passthru.steamDisplayName` so consumers do not repeat the literal — mirrors nixpkgs `proton-ge-bin`) across version bumps; `userSettings` argument (attrset of string to string, default `{ }`) is written via `writeText` into `$steamcompattool/user_settings.py`, Proton's own tool-level defaults mechanism (`proton`'s `init_session` applies each entry only when the launch environment does not already set it) — so a caller can default env vars for every game run through this tool without touching the session; `passthru.nixUpdateArgs = [ "--version-regex" "cachyos-(.+)-slr" ]` lets `.github/workflows/update-flake-lock.yaml`'s daily "Update packaged apps" step bump `version`/`hash` automatically, since CachyOS's release tags (`cachyos-<version>-slr`) aren't a bare version `nix-update` can infer on its own; callpackaged in `modules/nixos/console/launchers.nix`, which points `environment.sessionVariables.PROTONPATH` at its `steamcompattool` output, sets `userSettings = { PROTON_FSR4_UPGRADE = "1"; }`, and adds it to `programs.steam.extraCompatPackages` |
| steam-notif-daemon | `packages/steam-notif-daemon.nix` | Jovian-Experiments' `steam_notif_daemon` `v1.0.1` (`fetchFromGitHub`, `meson`/`ninja`/`pkg-config`, `systemd` + `curl`, `-Dsd-bus-provider=libsystemd`): a minimal `org.freedesktop.Notifications` server forwarding other applications' XDG notifications into Steam's overlay via `steam://open_xdg_notification/…` (not Steam's own toasts); `packages/steam-notif-daemon/handler.patch` is Jovian's `jovian.patch` verbatim, applied through `replaceVars` to point the hard-coded Steam path at a `writeShellScript` handler running `~/.steam/root/ubuntu12_32/steam` in the `steamRun` FHS env passed by `console/session.nix` (`programs.steam.package.run`), falling back to `steam-run` from `PATH` when the argument is unset; MIT; `mainProgram = "steam_notif_daemon"`; run by `modules/nixos/console/session.nix` around `steam-gamescope` |
