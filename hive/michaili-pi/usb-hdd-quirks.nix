# Workarounds for the USB HDD enclosure (Ugreen, Realtek RTL9201 bridge,
# 0bda:9201) holding a WD Purple HDD.
{pkgs, ...}: {
  # The RTL9201 hangs on queued WRITEs under UAS, and the resulting UAS
  # error-recovery reset escalates into an xHCI "Host System Error" that kills
  # RPi's USB controller (VL805), taking down the SSD as well.
  # - usb-storage u: ignore UAS, use bulk-only transport
  # - usb-storage p: device has a write cache (bridge lies about it under BOT)
  # - usbcore k: no USB3 link power management (bridge can't even toggle U1)
  boot.kernelParams = [
    "usb-storage.quirks=0bda:9201:up"
    "usbcore.quirks=0bda:9201:k"
    # TODO Test if this is necessary
    "usbcore.autosuspend=-1"
  ];

  # Under BOT the RTL9201 reports the drive's write cache as disabled, so the
  # kernel would never send cache flushes. Tell the kernel (only) it has write-back.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="scsi_disk", ATTRS{idVendor}=="0bda", ATTRS{idProduct}=="9201", ATTR{cache_type}="temporary write back"
  '';

  # The RTL9201 spins the HDD down when idle, and the first read afterwards
  # fails after 10s (ILLEGAL REQUEST / INTERNAL TARGET FAILURE) instead of
  # waiting for spin-up. Keep it busy with one random direct 4K read a minute
  # (the WD Purple is a 24/7 drive anyway).
  systemd.services.hdd-keepalive = {
    description = "Keep the USB HDD from spinning down";
    serviceConfig = {
      Type = "oneshot";
      # Missing disk or a read failing must not mark the unit failed
      SuccessExitStatus = "0 1";
    };
    path = [pkgs.coreutils pkgs.util-linux];
    script = ''
      dev=/dev/disk/by-id/wwn-0x50014ee26a55d133
      [ -b "$dev" ] || exit 0
      blocks=$(( $(blockdev --getsize64 "$dev") / 4096 ))
      dd if="$dev" of=/dev/null bs=4096 count=1 iflag=direct status=none \
        skip=$(( $(od -An -N4 -tu4 /dev/urandom) % blocks ))
    '';
  };
  systemd.timers.hdd-keepalive = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "1min";
      AccuracySec = "5s";
    };
  };
}
