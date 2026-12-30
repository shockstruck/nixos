# NixOS workstations

This flake defines two NixOS workstations with one shared user and system
configuration. Hardware-dependent settings stay in each host directory.

| Host | Hardware | Storage |
| --- | --- | --- |
| `desktop` | AMD Ryzen 9 7950X and Radeon RX 7900 XT | 1 TB NVMe |
| `laptop` | Lenovo ThinkPad P15s Gen 2, 11th-generation Intel CPU, Intel iGPU, and 4 GB NVIDIA T500 dGPU | 512 GB NVMe |

Both hosts import the shared modules under `modules/nixos` and the same
home-manager configuration under `configurations/home`. The host trees under
`configurations/nixos` contain only boot, hardware, graphics, power, and disk
layout differences.

## Activation

Run `nix run` from the repository root on either workstation. The default
`nixos-unified` activator reads `hostname -s`, selects the matching `desktop` or
`laptop` configuration, and requests root privileges when needed. Explicit
`nix run .#activate -- <host>` targeting is reserved for remote activation and
requires that host's `nixos-unified.sshTarget` option.

## Attic binary cache credential

A host configured for the private Attic cache uses a pull-only Attic token in
the root-only netrc file its Nix daemon reads. The token is stored in a
Bitwarden secure note named `NixOS Attic Pull Token`; its Notes body must hold
the token itself as one raw JWT (three dot-separated base64url parts, with no
`machine` line or other text). The setup task builds the netrc entry.

The shared desktop and laptop home configuration installs Go Task (`task`), the
Bitwarden CLI (`bw`), and `jq`; `sudo` is part of every NixOS host. Where those
tools are on PATH, prepare the CLI and install or refresh the credential once
per machine:

```sh
# Only when the CLI is not already pointed at the vault server.
task attic:bw-config

# Only when you are not already signed in to the intended vault.
task attic:bw-login

# Unlock in this shell; the task receives the session through the environment.
export BW_SESSION="$(bw unlock --raw)"
task attic:setup
```

`attic:bw-config` sets `bw` to `https://vault.panic.ac` before login. It does
nothing when the CLI already points there, and it refuses to switch a signed-in
session on another server. `attic:bw-login` verifies that server before it runs
`bw login --sso` interactively; it does not log out, switch servers, unlock the
vault, use sudo, or install the credential. `attic:setup` verifies the same
server before it reads the note, so it never falls back to Bitwarden Cloud or
changes the CLI configuration. `BW_SESSION` stays in the environment; it is
never a command argument or a task template.

A host whose profile does not install those tools, such as the console's
smaller home profile, uses a one-shot tool shell. Run the same commands from the
repository root, substituting the one-shot form where the tools are missing:

```sh
nix shell nixpkgs#go-task nixpkgs#bitwarden-cli nixpkgs#jq -c task attic:setup
```

The one-shot shell resolves its tools from the normal Nixpkgs substitute cache,
not the private Attic cache, so it works before the credential exists. Replace
`attic:setup` with `attic:bw-config` or `attic:bw-login` in that command when
needed. On a host without `bw`, capture the unlock session the same way, for
example `export BW_SESSION="$(nix shell nixpkgs#bitwarden-cli -c bw unlock --raw)"`.

The task runs `bw` as you and uses `sudo` only for the final install. It
selects exactly one secure note with that exact name and rejects a missing,
duplicate, wrong-type, empty, or malformed entry without changing the existing
file. It writes only the `attic.panic.ac` entry to `/etc/nix/attic.netrc` as
`machine attic.panic.ac login attic password <token>`, atomically, with owner
`root:root` and mode `0600`. The privileged install is a fixed operation with
that fixed destination and receives only the validated entry on stdin. Rerun it
after rotating the token.

Entering the checkout through direnv loads the repository shell and never reads
Bitwarden or prompts for a token. With direnv, run the commands from the
checkout, using the one-shot tool shell when the loaded shell does not expose
the tools. Without direnv, run them from a normal shell in the checkout.

After the host's Attic daemon settings are active and the CI run for a `main`
revision has published it, building that revision substitutes from the cache
instead of compiling. CI publishes the desktop, laptop and console closures
automatically on every push to `main`, so a pushed revision is available to
every host without a manual publish step. Installing the credential alone does
not configure a host or activate the result: the daemon settings are a separate
change, and activation and state stay separate.

## Package management

GitOps defines the desired baseline, but ad-hoc CLI tools and desktop
applications do not need a NixOS rebuild. Keep each package manager in its
boundary:

| Manager | Responsibility |
| --- | --- |
| NixOS | Core OS, kernel, drivers, services, system dependencies |
| Home Manager | Declarative user environment and shell configuration |
| Homebrew | Ad-hoc CLI tools |
| Flatpak | Ad-hoc desktop applications |
| Bazaar | GUI management of Flatpaks |
| Attic | Shared Nix binary cache |

Do not migrate existing Nix-managed software indiscriminately, and avoid
duplicating a package in more than one manager unless there is a clear
operational benefit. The Homebrew module (`modules/nixos/homebrew.nix`) is
shared by every NixOS host (`desktop`, `laptop` and `console`).

### Homebrew

Homebrew lives at `/home/linuxbrew/.linuxbrew`, with `brew` and `brew-setup`
provided as FHS-wrapped commands on every host. Homebrew is optional and must
never become a dependency for system functionality.

After the first rebuild that activates the shared module, bootstrap Homebrew
once as your normal user (not root):

```sh
brew-setup
```

`brew-setup` is the explicit first-time entry point; it refuses to overwrite an
existing installation or a non-empty prefix, and the prefix is created by
tmpfiles during activation. Interactive bash and zsh initialize Homebrew
automatically through `brew shellenv` only when
`/home/linuxbrew/.linuxbrew/bin/brew` is executable, so no manual sourcing is
needed. That guarded shell integration lives in `modules/home/shell.nix` and
applies to every host's home profile, including the console's.

Daily use:

```sh
brew install kubectl terraform yq jq gh lazygit k9s
brew update
brew upgrade
brew uninstall <formula>
brew list
```

`programs.nix-ld.enable = true` is set on every host so dynamically linked
Linux executables, including Homebrew bottles, can find an interpreter and
standard libraries on NixOS. The module also provides a `/usr/bin/bash`
compatibility symlink (so `/bin/bash` resolves via `/bin -> usr/bin`) because
Homebrew's `bin/brew` requires `/bin/bash` on NixOS, which only provides
`/bin/sh` by default. Not every formula has a prebuilt Linux bottle;
Homebrew may still compile a formula from source, which can be slow or fail
for formulae that assume a non-NixOS filesystem layout. Homebrew's PATH entries
can also shadow Nix tools of the same name in an interactive shell, so check
`command -v <tool>` if the version differs from the Nix-provided one.

### Flatpak and Bazaar

Flatpak is enabled declaratively and Bazaar (`pkgs.bazaar`, the
`io.github.kolunmi.Bazaar` GUI) is installed by the shared `gui/flatpak.nix`
module on desktop and via the console's desktop import. A systemd oneshot
registers the system Flathub remote as the default along with Flathub Beta, and
Bazaar shows those system remotes. Launch Bazaar from the application launcher
or run `bazaar`; it manages the same system Flatpaks.

Install, update, remove and inspect Flatpak applications without modifying the
repository or rebuilding:

```sh
flatpak install --system flathub <app-id>
flatpak update --system
flatpak uninstall --system <app>
flatpak list --app
flatpak remotes
```

Prefer Nix-managed packages that already exist and avoid duplicating the same
application in both Nix and Flatpak.

### Nix, Attic and Noctalia binary-cache troubleshooting

The private Attic cache pulls through the root-owned netrc at
`/etc/nix/attic.netrc` (see [Attic binary cache credential](#attic-binary-cache-credential));
on a host without the credential, run `task attic:setup` as documented there.
Private cache reads use that netrc; a missing or stale entry causes substitution
misses. Check the effective Nix configuration on the host:

```sh
nix config show substituters
nix config show trusted-public-keys
# Older Nix: nix show-config | grep -E 'substituters|trusted-public-keys'
```

The expected substituters include `https://attic.panic.ac/nixos`,
`https://noctalia.cachix.org`, the nixpkgs cache and the host's kernel/CUDA
caches; the expected keys include the `nixos` Attic key and
`noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4=`.

Attic now publishes on every push to `main` (and manual `Attic publish`
dispatch) without age/sops transfer encryption: the build job uploads the
plaintext export and run-bound manifest, and the publisher imports, pushes and
signature-verifies it. Check that the latest `Attic publish` workflow run on
GitHub Actions succeeded for the revision you are building. If a revision has
not landed on `main`, the publish run has not finished, or a derivation is
local/unmerged, Nix still builds it locally — cache misses for unpublished
derivations are expected. The Noctalia Cachix substituter and key are configured
in shared NixOS settings, but Noctalia's `inputs.nixpkgs.follows` currently
overrides its nixpkgs input, so the hashes do not match the system pin and the
upstream Noctalia cache can still miss until Kevin approves removing that
`follows` and refreshing `flake.lock`.

## Desktop session

Both workstations share one declarative Wayland session:

- **Hyprland** (`modules/nixos/gui/hyprland.nix`) is the compositor, enabled with
  XWayland. The **Noctalia greeter** (greetd; nixpkgs
  `services.displayManager.noctalia-greeter`) is the display manager and selects
  the `hyprland` session. The previous GNOME desktop and GDM are removed.
- **Noctalia** (`modules/home/noctalia.nix`) is the shell: it provides the bar,
  launcher, settings, clipboard, wallpaper, and control center. It starts as a
  systemd user service bound to `graphical-session.target`, which the Hyprland
  session satisfies, so no compositor `exec-once` entry is needed. Wallpapers
  (ported from s1devist1/my-linux-hp via `packages/wallpapers.nix`) are rotated
  by its wallpaper automation.
- **Fastfetch** (`modules/home/fastfetch.nix`) renders the NGR boxed layout
  (`ngr1.txt` logo) with the Nullscapes palette; the Noctalia "Game Mode"
  desktop button runs `fastfetch`.
- **Home Manager** Hyprland config lives in `modules/home/hyprland.nix`, which is
  auto-imported by `modules/home` and therefore shared by every host. It provides
  the Lua main config, systemd graphical-session integration, and the shared
  keybindings below. Outputs at 3840x2160 or larger (a TV) are set to scale 2;
  every other output keeps scale 1.
- **Session locking and idle** are owned by **stasis** (`modules/home/idle.nix`):
  lock after 300 s idle, turn the outputs off after 330 s, suspend after
  1800 s. stasis is the single idle manager; its idle and pre-sleep steps run
  Noctalia's shell-native lock screen (`noctalia msg session lock`), which is
  enabled via `programs.noctalia.settings.lockscreen.enabled`. The `SUPER`+`L`
  bind spawns the same locker directly.
- **Laptop lid** is split across two owners: undocked, closing the lid suspends
  via logind's `HandleLidSwitch` (`configurations/nixos/laptop/power.nix`);
  docked (a second display connected), logind ignores the lid and Hyprland
  (`modules/home/hyprland.nix`) disables the internal `eDP-1` panel on close
  and restores it on open.
- **File management** uses Luciole (Noctalia's file manager) with GVfs/UDisks integration. KDE Connect is
  retained, but Dolphin and KDE System Settings are not installed.
- **Input defaults** enable Num Lock in the Hyprland session on both hosts. The
  laptop also sets its ThinkPad keyboard backlight to full brightness at boot.
  (Greeter-screen Num Lock is not covered — the Noctalia greeter has no numlock
  toggle.)
- **Echo flashing** is laptop-only (`configurations/nixos/laptop/echo-flashing.nix`):
  firebreak, its uvx runner with libusb and curl, adb and Chromium, the Echo
  udev rules, and the `plugdev` group.
- **Theme** is MacTahoe (`modules/home/theme/mactahoe.nix`): the MacTahoe
  palette in Noctalia (dark mode) and for the Hyprland border and background
  colours; the `MacTahoe-Dark` GTK theme with `kora` icons for applications; and
  the Adwaita cursor (also set on the Noctalia greeter). Nullscapes
  (`modules/home/theme/nullscapes.nix`, ported from
  [triplespike/Spike-dotfiles](https://github.com/triplespike/Spike-dotfiles))
  is terminal-only: it themes kitty and fastfetch. Noctalia shows a 12-hour
  clock and weather set to Detroit, MI in Fahrenheit. Both hosts use the
  `America/Detroit` timezone.
- **Boot splash**: the NixOS-branded Breeze Plymouth animation replaces routine
  boot messages while preserving automatic status output for failures.

### Keybindings

`SUPER` is the main modifier.

| Binding | Action |
| --- | --- |
| `SUPER`+`Return` | Launch `kitty` |
| `SUPER`+`Q` | Close the focused window |
| `SUPER`+`L` | Lock the session (stasis / Noctalia lock screen) |
| `SUPER`+`←` `→` `↑` `↓` | Move focus |
| `SUPER`+`1`…`5` | Switch to workspace 1-5 |
| `SUPER`+`SHIFT`+`1`…`5` | Move window to workspace 1-5 |
| `SUPER`+`Space` | Toggle the Noctalia application launcher |
| `SUPER`+`S` | Toggle Noctalia settings |
| `SUPER`+`C` | Toggle the clipboard history |
| `SUPER`+`W` | Open the wallpaper chooser |
| `SUPER`+`SHIFT`+`E` | Toggle the session menu |
| `SUPER`+`N` | Toggle the control center |
| `SUPER`+`D` | Open Noctalia settings for display configuration |
| `XF86` media and brightness keys | Volume, mute, media, and brightness control |

The media and brightness keys are bound through `noctalia msg` and keep working
while the session is locked. `kitty` is installed by the shared home-manager
configuration (`modules/home/kitty.nix`), so the terminal binding works on every
host.

Shared CLI tooling includes Ansible, Crane, SOPS and age, Talos (`talosctl` and
Talhelper), Kubernetes helpers (`kubectl`, Kubecolor, and Stern), Terraform,
Flux, Helm, Helmfile, Kustomize, Task, MiniJinja CLI, Mise, and the 1Password
CLI.

## Biometric fingerprint auth & Bitwarden unlock

The `laptop` host enables fprintd (`services.fprintd.enable`) in
`configurations/nixos/laptop/hardware.nix`. PAM fingerprint is scoped
deliberately: only `sudo` and `polkit-1` set `fprintAuth = true`, and
`services.fprintd.enablePam = false` keeps `pam_fprintd` out of every other PAM
service. `polkit-1` is what Bitwarden's system-authentication unlock
authenticates through; `sudo` covers a person-present privileged prompt.
Fingerprint is a **sufficient** factor each time, so the password always remains
a working alternative: a missing enrollment or a failed swipe never locks you
out.

Noctalia's lock screen does not use PAM for fingerprint. It talks to fprintd
directly over D-Bus, and `modules/home/noctalia.nix` pins
`lockscreen.fingerprint = true` (already the v5.6.0 default). That module is
shared, so the setting also reaches `desktop`, where it is inert because fprintd
is not enabled. The Noctalia greeter stays password-only on purpose:
`pam_fprintd` in `login`/greetd blocks password entry, so it is deliberately
absent there.

### Enrollment (run as your user on the laptop)

The NixOS fprintd module installs `pkgs.fprintd`, so `fprintd-enroll`,
`fprintd-verify`, `fprintd-list`, and `fprintd-delete` are available on the
host. Enrollment is per-user state under `/var/lib/fprint` and is not
declarative, so it has to be repeated by hand after a reinstall.

```sh
# Enroll the default finger; keep swiping when prompted until it completes.
fprintd-enroll

# Enroll a specific finger instead (see `fprintd-enroll --help` for names).
fprintd-enroll -f right-index-finger

# Test the enrolled fingerprint.
fprintd-verify

# List enrolled fingers for your user.
fprintd-list kevin

# Remove all enrolled fingers for your user.
fprintd-delete kevin
```

### Bitwarden fingerprint unlock

Bitwarden Desktop is the native nixpkgs `bitwarden-desktop` package
(`modules/home/packages.nix`). Per the official guide — Bitwarden Help,
[_Unlock with Biometrics_](https://bitwarden.com/help/biometrics/) (Linux tab):

1. Log in to the Bitwarden desktop app with your master password or PIN first.
2. Go to **File → Settings → Security** and check **Unlock with system
   authentication**; confirm the update when prompted.
3. After enabling, you still log in with your master password or PIN on app
   start; biometrics then unlock the vault. The polkit prompt authenticates via
   the system PAM stack (fingerprint, with password fallback).

> **Flatpak-only caveat**: the manual `com.bitwarden.Bitwarden.policy` copy to
> `/usr/share/polkit-1/actions/` in the Bitwarden doc applies only to the
> Flatpak build and does **not** apply here — we use the native nixpkgs package,
> which ships the polkit policy. The polkit agent is provided by Noctalia
> (`modules/home/noctalia.nix`, `polkit_agent = true`) with
> `security.polkit.enable = true` (`modules/nixos/gui/hyprland.nix`).

### Confirm on the host

- `lsusb` should show a Synaptics `06cb:` fingerprint reader.
- `fprintd-list kevin` should show the finger you enrolled.
- If `lsusb` instead shows a Goodix `27c6:` reader, the approved unfree Goodix
  TOD driver is a follow-up, not part of this change; the password path still
  works.

## Console host

`console` is a third workstation: the same AMD hardware class as `desktop`
(single NVMe, LUKS2/TPM2 disko layout, reused from `desktop`'s boot, hardware,
power and storage files), but with no Hyprland/Noctalia desktop session. It
boots straight into Steam's gamescope session (SteamOS/Bazzite-style "deck
mode") via a `greetd` autologin, with Heroic, ProtonUp-Qt, MangoHud,
OpenGameInstaller, Xbox controller drivers (`hardware.xone`, `hardware.xpadneo`),
and CachyOS-inspired scheduling (`services.scx-loader` with `scx_lavd`,
`services.ananicy`, `programs.gamemode`). Proton-CachyOS is Nix-built from
upstream's release tarball and set as the default Proton for umu-launcher
and OGI-launched games (via `PROTONPATH`), while remaining selectable as a
Steam Play compatibility tool. It has its own, smaller Home Manager
profile under `configurations/home/console/`. While in gaming mode,
XDG notifications from non-Steam apps are forwarded into Steam's overlay by
`steam_notif_daemon`.

The physical power button suspends to RAM with the running game still in
memory (SteamOS-style quick resume), holding it ~5s powers off; the
controller or the power button resumes, and the TV follows over HDMI-CEC.

The gamescope session runs with HDR output and adaptive sync (VRR) requested
(`--hdr-enabled --adaptive-sync`, plus the Gamescope WSI layer): Steam's
Display settings expose the HDR toggle, HDR-capable games output HDR10 to the
TV, SDR titles stay SDR.

Steam's Quick Access "Performance" tab is backed by Valve's `steamos-manager`
daemon (`packages/steamos-manager.nix`, wired in
`modules/nixos/console/steamos-manager.nix`), run with a forced device config
for this non-Deck board: GPU performance level / manual clock, GPU power
profile, CPU governor and the `scx_lavd` scheduler toggle work through the
same amdgpu and cpufreq sysfs files LACT would use, so LACT is not enabled on
the console. The TDP slider is left out until the card's `power1_cap` range
is known.

### FSR 4 and OptiScaler per game

Proton-CachyOS's own directory carries a tool-level `user_settings.py`, so
the FSR 3.1 -> FSR 4 upgrade is **on by default** for every game run through
it — OGI, umu, Heroic, Lutris and Steam alike, with nothing to set per game.
A game's own launch environment always overrides the default, so
`PROTON_FSR4_UPGRADE=0 %command%` opts a title out (anti-cheat games, or run
those under GE-Proton instead). OptiScaler injection stays per game, set
through the launch environment: it injects a DLL into the game process,
which anti-cheat titles may reject, and the OptiScaler path is upstream
work-in-progress. In OpenGameInstaller, set per-game variables in the game's
**Game Arguments** field (default `%command%`); leading `VAR=value` tokens
become the game's environment, Steam-style. The same string works in
Steam's launch options and in Heroic's or Lutris's per-game environment
settings.

OGI's own Steam shortcuts run through Steam's compat tool, not umu, so
`PROTONPATH` does not reach them. `steam-tweaks` (the ChimeraOS model,
declared in `modules/nixos/console/launchers.nix`) sets Steam's "Run other
titles with" to Proton-CachyOS at every gamescope-session start, and the
same attrset takes per-title compat tools and launch options by Steam
appid, so a title's `PROTON_USE_OPTISCALER=1 %command%` or
`PROTON_FSR4_UPGRADE=0 %command%` can be declared instead of typed;
anything not declared is left as Steam wrote it. It also refuses any
compat-tool mapping for a Steam Linux Runtime app and clears a zeroed one
so it can be reinstalled from Library → Tools, and gives every
Proton-CachyOS copy under `compatibilitytools.d` (a ProtonUp-Qt or OGI
install, picked instead of the store tool) the same `user_settings.py`
FSR 4 default as the store tool, so the upgrade applies whichever copy
gets picked.

Game has native FSR 3.1 (the supported path): nothing to set. Optionally, on
the first run, `PROTON_FSR4_INDICATOR=1 %command%` shows the FSR 4
watermark so you can confirm it is active, and `PROTON_FSR4_UPGRADE=0
%command%` opts the title out entirely. Select FSR in the game; frame
generation is the game's own FSR 3.1 FG.

Game offers only DLSS or XeSS: prepend `PROTON_USE_OPTISCALER=1`, select DLSS
in the game, then set the upscaler to FSR 4 in OptiScaler's overlay (Insert).
Less supported; drop the variable if a game breaks.

Notes for the RX 7900 XT (RDNA3):

- `DXIL_SPIRV_CONFIG=wmma_rdna3_workaround` is only needed when pinning a
  DLL older than 4.1.1.
- `PROTON_FSR4_UPGRADE=4.0.0` pins an older DLL if a title stutters on the
  newest one.
- `PROTON_OPTISCALER_NAME=d3d12.dll` (or `dbghelp.dll`) if OptiScaler fails
  to hook as `dxgi.dll`.
- `PROTON_MLFG_UPGRADE=1` enables AMD's ML frame generation. It is emulated
  on RDNA3, needs FSR 4.0.3 or newer and the prefix set to Windows 11, and
  is off by default; treat it as a per-game experiment.
- DLLs download on first launch into `~/.cache/protonfixes/upscalers` and
  the prefix's `drive_c/windows/system32/umu/`. The AMD DLL is never part
  of this repository.

On an installed console system, select its configuration explicitly:

```sh
sudo nixos-rebuild switch --flake .#console
```

## Local AI

The desktop runs Ollama as a localhost-only NixOS service through the ROCm
package, which natively supports its Radeon RX 7900 XT, and preloads
`qwen3.5:9b`. The laptop does not run Ollama.

The desktop's Ollama package is built only for its own GPU target and CPU
feature set (`gfx1100`) instead of every generation upstream ships, so it
compiles from source rather than hitting the binary cache.

The first boot can finish before the background model download completes. Check
its progress or run the model with:

```sh
systemctl status ollama-model-loader.service
journalctl -u ollama-model-loader.service -f
ollama run qwen3.5:9b
ollama ps
```

## Containers

Both workstations run the native Docker service and include Docker Compose.
The workstation user belongs to the `docker` group, which provides
root-equivalent access through the Docker daemon.


## Validate

Evaluate both configurations without changing a running system:

```sh
nix eval .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath
nix eval .#nixosConfigurations.laptop.config.system.build.toplevel.drvPath
```

Build both system closures without creating a result symlink:

```sh
nix build --no-link .#nixosConfigurations.desktop.config.system.build.toplevel
nix build --no-link .#nixosConfigurations.laptop.config.system.build.toplevel
nix flake check
```

If a Noctalia input was just added or changed, refresh its lock graph first
(non-activating):

```sh
nix flake lock --update-input noctalia
```

The `stasis` input is unused and pending removal, so it no longer needs this treatment.

## Apply changes

Roll out an accepted change to one host at a time, selecting that host's
configuration explicitly:

```sh
# Replace HOST with desktop or laptop.
sudo nixos-rebuild switch --flake .#HOST
```

Roll back an accepted change that has already landed with a Git revert followed
by the host rebuild:

```sh
git revert <integration-commit>
sudo nixos-rebuild switch --flake .#HOST
```

### TTY recovery

If the Hyprland session fails to start after a rebuild, switch to a virtual
console (`Ctrl`+`Alt`+`F3`), sign in, and roll the host back to its previous
generation without using the display manager:

```sh
sudo nixos-rebuild switch --rollback --flake .#HOST
```

## Fresh laptop install

Use the checked-in installer from the minimal NixOS installer for the confirmed
ThinkPad P15s Gen 2. Boot the ISO in UEFI mode, then clone the repository or
fast-forward an existing clean checkout:

```sh
# New checkout:
git clone https://github.com/shockstruck/nixos.git
cd nixos

# Existing checkout instead:
git fetch origin main
git pull --ff-only origin main
```

Run the installer with both selections explicit. Omitting either option prompts
for it; hardware detection is read-only and advisory and never selects a host
or disk. The installer displays the CPU, GPU, target disk model/size,
partitions, and mounts, then stops unless the target is a whole disk, UEFI is
available, exactly one usable TPM2 device is visible, the laptop target is the
confirmed 476.9 GiB size, and the laptop GPU identities match the configured
addresses:

```sh
./install.sh --host laptop --disk /dev/nvme0n1
```

The laptop PRIME configuration uses Intel `0000:00:02.0` and NVIDIA
`0000:01:00.0`, with vendor identities `8086` and `10de`. If either address or
vendor identity differs, the installer stops before Disko. It also resolves the
Disko revision from the checked-in `flake.lock` and uses that pinned revision.

The installer requires this exact confirmation. A generic `yes`, `y`, or
different wording fails closed:

```text
Type exactly 'WIPE /dev/nvme0n1 AS laptop' to continue:
```

Disko permanently destroys the existing partition table and data; the wipe
cannot be undone. It leaves the 1 GiB EFI system partition unencrypted and
creates the Btrfs root, home, and Nix subvolumes inside a LUKS2 volume. During
formatting, enter a LUKS passphrase twice. The installer then enrolls the same
volume for TPM2 automatic unlock and asks for that passphrase once more before
running `nixos-install`.

The TPM enrollment intentionally has no PCR binding because Secure Boot is not
configured. This keeps NixOS generation changes bootable without re-enrollment;
it protects a removed disk or a disk whose TPM has been cleared, but not against
an attacker who controls the complete machine and its unverified boot chain. If
TPM unlock is unavailable, boot falls back to the LUKS passphrase.

The installer runs Disko with `--mode destroy,format,mount` and the exact
`--flake ".#laptop"` selector, followed by:

```sh
sudo nixos-install --flake ".#laptop"
sudo nixos-enter --root "/mnt" -c "passwd kevin"
```

The source has no initial password, password hash, or disk key. The LUKS and
account passwords are entered only at interactive prompts, and the installer
never prints or declares them. It never reboots automatically. After the
installer reports success, reboot manually:

```sh
sudo reboot
```

## Install another host

For a normal installation of the desktop or the console, validate the target
disk, TPM2, and backups and use the same guarded encrypted installer with the
matching explicit host selector. Do not select one machine's configuration on
another machine. The console shares the desktop's disko layout, so it uses the
same checked-in target disk and the same TPM2 and LUKS2 flow.

```sh
# The installer also accepts --host desktop or --host console; use the
# checked-in target disk.
./install.sh --host desktop --disk /dev/nvme0n1
./install.sh --host console --disk /dev/nvme0n1
```

After rebooting into an installed system, select the matching host explicitly
for future source-controlled updates:

```sh
# Replace HOST with desktop, laptop or console.
sudo nixos-rebuild switch --flake .#HOST
```
