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
  # waiting for spin-up. Keep it busy (the WD Purple is a 24/7 drive anyway)
  systemd.services.hdd-keepalive = let
    disk = "/dev/disk/by-id/wwn-0x50014ee26a55d133";
    diskUnit = "dev-disk-by\\x2did-wwn\\x2d0x50014ee26a55d133.device";
  in {
    description = "Keep the USB HDD from spinning down";
    wantedBy = [diskUnit "multi-user.target"];
    bindsTo = [diskUnit];
    after = [diskUnit];
    path = [pkgs.coreutils];
    script = ''
      poll=10
      max_idle=50

      dev=$(realpath ${disk})
      sys=/sys/class/block/''${dev##*/}
      blocks=$(( $(< "$sys/size") / 8 )) # 512 byte sectors -> 4K blocks
      echo "watching $dev"

      last= idle=0
      # `read` fails once the disk is gone
      while read -r stat < "$sys/stat"; do
        if [[ $stat != "$last" ]]; then
          # any I/O, including our own keepalive reads
          last=$stat idle=0
        elif (( (idle += poll) >= max_idle )); then
          dd if="$dev" of=/dev/null bs=4096 count=1 iflag=direct status=none \
            skip=$(( SRANDOM % blocks )) || echo "keepalive read failed" >&2
        fi
        sleep "$poll"
      done
    '';
    serviceConfig = {
      Restart = "on-failure";
      DynamicUser = true;
      SupplementaryGroups = ["disk"];
      DevicePolicy = "closed";
      DeviceAllow = ["block-sd r"];
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      PrivateNetwork = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
    };
  };
}
