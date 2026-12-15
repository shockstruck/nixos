# Upstream Linux Homebrew for the laptop. `brew` and `brew-setup` are
# laptop-only, FHS-wrapped entry points for the normal writable
# /home/linuxbrew/.linuxbrew prefix; no formula binaries are added to the
# system PATH. The prefix directory itself is provisioned by one creation-only
# tmpfiles rule, without a cleanup policy, so existing Homebrew data and
# permissions stay where they are.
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
  # less, shadow). buildFHSEnv includes gcc.cc.lib for runtime libraries, not
  # the compiler itself, so add gcc and gnumake for Homebrew's required
  # development tools.
  fhsPackages = p: [
    p.curl
    p.file
    p.gcc
    p.git
    p.gnumake
    p.procps
    p.unzip
    p.which
  ];

  brewLaunch = pkgs.writeShellScript "brew-launch" ''
    if [ "$(id -u)" -eq 0 ]; then
      echo "brew must run as an unprivileged user, not root." >&2
      exit 1
    fi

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

    if [ ! -d ${brewPrefix} ]; then
      echo "Homebrew prefix ${brewPrefix} is missing; rebuild the laptop so tmpfiles creates it." >&2
      exit 1
    fi

    if [ ! -r ${brewPrefix} ] || [ ! -w ${brewPrefix} ] || [ ! -x ${brewPrefix} ]; then
      echo "Homebrew prefix ${brewPrefix} is not readable, writable and searchable by $(id -un)." >&2
      exit 1
    fi

    if ! listing="$(ls -A ${brewPrefix})"; then
      echo "Cannot list Homebrew prefix ${brewPrefix}." >&2
      exit 1
    fi

    if [ -e ${brewBinary} ]; then
      echo "Homebrew is already installed at ${brewPrefix}; refusing to reinstall it." >&2
      exit 1
    fi

    if [ -n "''${listing}" ]; then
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

  # The only tmpfiles rule provisions the dedicated prefix directory. `d` with
  # `:` prefixed mode and ownership applies those fields only when creating the
  # directory, leaving existing permissions and ownership untouched, and there
  # is no age or cleanup argument. tmpfiles implicitly creates the missing
  # /home/linuxbrew parent as root with mode 0755; the laptop account owns
  # .linuxbrew on creation so the unprivileged installer can write it.
  systemd.tmpfiles.rules = [
    "d ${brewPrefix} :0755 :${laptopUser} :users -"
  ];
}
