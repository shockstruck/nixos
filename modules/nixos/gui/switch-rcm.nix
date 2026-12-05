{ pkgs, ... }:
{
  # Switch 1 in RCM/APX mode exposes NVIDIA's USB device 0955:7321. A browser
  # WebUSB tool (webrcm) opens it through libusb, which needs the active seat
  # user to hold an ACL on the usb device node. Shipped as a udev package whose
  # file name sorts before systemd's 73-seat-late.rules, because that is the
  # only rule file that schedules the uaccess ACL builtin from the tag — a
  # TAG+="uaccess" in services.udev.extraRules (99-local.rules) is read after
  # it and never applies the ACL.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "switch-rcm-udev-rules";
      destination = "/lib/udev/rules.d/51-switch-rcm.rules";
      text = ''
        SUBSYSTEM=="usb", ATTRS{idVendor}=="0955", ATTRS{idProduct}=="7321", TAG+="uaccess"
      '';
    })
  ];
}
