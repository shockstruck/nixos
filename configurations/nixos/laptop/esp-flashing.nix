# Flashing ESP32/ESP8266 and Arduino boards from the laptop over USB: the
# ESPHome, esptool, espflash and arduino-cli toolchain, a serial console, the
# USB-serial kernel drivers for the common bridge chips, and the group/udev
# access those ports need. Laptop only — nothing here touches modules/, so the
# desktop and console are unaffected. Kept separate from echo-flashing.nix
# rather than folded into it: that file is about Echo/firebreak devices and its
# plugdev grant and rule set belong to that tool, while this covers generic
# ESP/Arduino serial boards and their own dialout grant.
{ config, lib, pkgs, ... }:
{
  environment.systemPackages = [
    pkgs.esphome
    pkgs.esptool
    pkgs.espflash
    pkgs.arduino-cli
    pkgs.picocom
  ];

  # The USB-serial bridge chips on ESP dev boards and Arduino clones. systemd's
  # 50-udev-default.rules already puts ttyUSB*/ttyACM* in group dialout, so the
  # dialout membership below is the baseline grant; the rules add the USB device
  # node and the seat's uaccess ACL.
  boot.kernelModules = [ "usbserial" "cp210x" "ch341" "ftdi_sio" "cdc_acm" ];

  users.groups.dialout = { };
  users.users = lib.genAttrs config.myusers (_: { extraGroups = [ "dialout" ]; });

  # Shipped as a udev package, not services.udev.extraRules: extraRules is
  # 99-local.rules, which sorts after systemd's 73-seat-late.rules uaccess step,
  # so TAG+="uaccess" would never take effect. Each bridge gets a usb-node rule
  # and a tty rule; a tty rule for every bridge vendor (10c4 CP210x, 1a86 WCH,
  # 0403 FTDI, 303a Espressif native USB) also keeps ModemManager, which
  # NetworkManager enables by default, off the serial port mid-flash.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "esp-flashing-udev-rules";
      destination = "/lib/udev/rules.d/51-esp-flashing.rules";
      text = ''
        SUBSYSTEM=="usb", ATTR{idVendor}=="10c4", ATTR{idProduct}=="ea60", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="1a86", ATTR{idProduct}=="7523", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="1a86", ATTR{idProduct}=="55d4", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="0403", ATTR{idProduct}=="6001", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="303a", ATTR{idProduct}=="1001", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="usb", ATTR{idVendor}=="303a", ATTR{idProduct}=="0002", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="10c4", ATTRS{idProduct}=="ea60", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="7523", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="55d4", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6001", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", ATTRS{idProduct}=="1001", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", ATTRS{idProduct}=="0002", MODE="0660", GROUP="dialout", TAG+="uaccess"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="10c4", ENV{ID_MM_DEVICE_IGNORE}="1"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="1a86", ENV{ID_MM_DEVICE_IGNORE}="1"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ENV{ID_MM_DEVICE_IGNORE}="1"
        SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", ENV{ID_MM_DEVICE_IGNORE}="1"
      '';
    })
  ];
}
