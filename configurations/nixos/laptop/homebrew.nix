# Upstream Linux Homebrew for the laptop. `brew` and `brew-setup` are
# laptop-only, FHS-wrapped entry points for the normal writable
# /home/linuxbrew/.linuxbrew prefix; no formula binaries are added to the
# system PATH. The prefix itself is provisioned by tmpfiles, non-recursively
# and without a cleanup policy, so existing Homebrew data stays where it is.
# The installer is pinned here rather than taken from a flake input, and it is
# only run by the explicit brew-setup command, never at activation or from the
# ordinary launcher. Bottles are not promised to run outside the FHS
# environment.
{ config, pkgs, ... }:
let
  brewPrefix = "/home/linuxbrew/.linuxbrew";
  brewBinary = "${brewPrefix}/bin/brew";
  laptopUser = builtins.head config.myusers;

  # Homebrew/install commit d17e742 (2026-12-02). The immutable URL keeps the
  # setup path reproducible; the hash is the sha256 of that commit's install.sh.
  homebrewInstaller = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/Homebrew/install/d17e74230425aaad45f4c5da9c7d563744cb9b80/install.sh";
    hash = "sha256-Gj6YDwNyVyVvZlpt06Zwkdb3YOYkWepzwbvS5FTGUws=";
  };

  # Homebrew's Linux requirements outside what buildFHSEnv already supplies
  # (bash, coreutils, tar/gzip/bzip2/xz, grep/sed/awk, findutils, diffutils,
  # less, shadow).
  fhsPackages = p: [
    p.curl
    p.file
    p.git
    p.procps
    p.unzip
    p.which
  ];

  brewLaunch = pkgs.writeShellScript "brew-launch" ''
    if [ ! -x ${brewBinary} ]; then
      echo "Homebrew is not installed yet. Run: brew-setup" >&2
      exit 1
    fi
    exec ${brewBinary} "$@"
  '';

  brewSetup = pkgs.writeShellScript "brew-setup" ''
    if [ "$#" -ne 0 ]; then
      echo "brew-setup takes no arguments." >&2
      exit 2
    fi

    if [ "$(id -u)" -eq 0 ]; then
      echo "brew-setup must run as an unprivileged user, not root." >&2
      exit 1
    fi

    if [ -e ${brewBinary} ]; then
      echo "Homebrew is already installed at ${brewPrefix}; refusing to reinstall it." >&2
      exit 1
    fi

    if [ -n "$(ls -A ${brewPrefix} 2>/dev/null)" ]; then
      echo "Refusing to bootstrap into non-empty ${brewPrefix}." >&2
      exit 1
    fi

    exec env NONINTERACTIVE=1 HOMEBREW_NO_SUDO=1 bash ${homebrewInstaller} --path ${brewPrefix}
  '';

  mkBrewFHS = name: runScript: pkgs.buildFHSEnv {
    inherit name runScript;
    targetPkgs = fhsPackages;
  };
in
{
  environment.systemPackages = [
    (mkBrewFHS "brew" brewLaunch)
    (mkBrewFHS "brew-setup" brewSetup)
  ];

  # The dedicated prefix is the only thing provisioned here. `d` creates or
  # fixes up just these two directories, never their contents, and no age or
  # cleanup argument is given. The laptop account owns it so the unprivileged
  # installer can write the Homebrew repository without sudo.
  systemd.tmpfiles.rules = [
    "d /home/linuxbrew 0755 ${laptopUser} users -"
    "d ${brewPrefix} 0755 ${laptopUser} users -"
  ];
}
