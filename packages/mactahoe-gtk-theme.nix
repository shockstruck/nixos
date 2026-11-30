{ lib
, stdenvNoCC
, fetchFromGitHub
, sassc
, glib
, libxml2
, gtk3
, getent
, which
  # Mactahoe-default tint (SHOA-1102): accent + dark surface colors are single
  # sass variables in the pinned source, so the theme can be tinted at build
  # time with NO new assets. Defaults equal the vanilla vinceliuice values, so
  # the package alone still builds vanilla.
  # The argument name must not match a nixpkgs attribute: nixos-unified
  # autowires this file with callPackage, which fills a formal argument from
  # pkgs whenever that attribute exists (an argument named `tint` received the
  # nixpkgs `tint` package instead of this default).
, mactahoePalette ? {
    accent = "#0088FF";
    onAccent = "#ffffff";
    base = "#242424";
    bg = "#333333";
    text = "#dadada";
    fg = "#dedede";
  }
}:

stdenvNoCC.mkDerivation rec {
  pname = "mactahoe-gtk-theme";
  version = "2026-09-10";

  src = fetchFromGitHub {
    owner = "vinceliuice";
    repo = "MacTahoe-gtk-theme";
    rev = version;
    hash = "sha256-P4zevOTHd7KKLj3a9wkaY96tMFMg7iZEpz3NkbdyTwM=";
  };

  nativeBuildInputs = [ sassc glib libxml2 gtk3 getent which ];

  dontBuild = true;
  dontFixup = true;

  postPatch = ''
    substituteInPlace libs/lib-core.sh \
      --replace-fail 'MY_HOME=$(getent passwd "''${MY_USERNAME}" | cut -d: -f6)' 'MY_HOME="$HOME"' \
      --replace-fail 'SUDO_BIN="$(command -v sudo)"' 'SUDO_BIN=""' \
      --replace-fail 'if [[ ! -w "/root" ]]; then' 'if false; then'

    # Mactahoe-default tint (SHOA-1102): accent + dark surface colors are
    # single sass variables in the pinned source — defaults equal vanilla
    # vinceliuice values, no new assets needed.
    substituteInPlace src/sass/_colors-palette.scss \
      --replace-fail '$theme_color_default: #0088FF;' '$theme_color_default: ${mactahoePalette.accent};'

    # The five patterns below are bash double-quoted with \$-escaped dollars so
    # the inner 'light'/'true' quotes survive bash parsing (single quotes inside
    # single-quoted args were consumed as quoting syntax and never matched).
    substituteInPlace src/sass/_colors.scss \
      --replace-fail "\$base_color:                        if(\$variant == 'light', #ffffff, if(\$darker == 'true', #1f1f1f, #242424));" "\$base_color:                        if(\$variant == 'light', #ffffff, ${mactahoePalette.base});" \
      --replace-fail "\$text_color:                        if(\$variant == 'light', #363636, #dadada);" "\$text_color:                        if(\$variant == 'light', #363636, ${mactahoePalette.text});" \
      --replace-fail "\$bg_color:                          if(\$variant == 'light', #f5f5f5, if(\$darker == 'true', #282828, #333333));" "\$bg_color:                          if(\$variant == 'light', #f5f5f5, ${mactahoePalette.bg});" \
      --replace-fail "\$fg_color:                          if(\$variant == 'light', #242424, #dedede);" "\$fg_color:                          if(\$variant == 'light', #242424, ${mactahoePalette.fg});" \
      --replace-fail "\$selected_fg_color:                 \$light_fg_color;" "\$selected_fg_color:                 ${mactahoePalette.onAccent};"
    patchShebangs install.sh libs/lib-install.sh libs/lib-core.sh
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/themes
    HOME=$TMPDIR ./install.sh --dest $out/share/themes --silent-mode -c dark -o normal
    runHook postInstall
  '';

  meta = with lib; {
    description = "MacOS Tahoe-like GTK theme (dark variant), mactahoe-default tinted at build time via sass variables (SHOA-1102)";
    homepage = "https://github.com/vinceliuice/MacTahoe-gtk-theme";
    license = licenses.gpl3Only;
    platforms = platforms.unix;
  };
}
