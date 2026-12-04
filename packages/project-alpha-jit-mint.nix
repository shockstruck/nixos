{ pkgs, ... }:
pkgs.writeShellApplication {
  name = "project-alpha-jit-mint";
  runtimeInputs = [ pkgs.gh ];
  text = ''
    exec ${pkgs.python3}/bin/python3 -I -B ${../modules/nixos/console/project-alpha-jit-mint.py} "$@"
  '';
}
