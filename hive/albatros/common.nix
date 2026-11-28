{iliPresets, ...}: {
  mich.hive = {
    ssh = {
      knowNodesPublicKeys = true;
      trustedWithAgentForwarding = false;
      publicKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAqa5Zvwl7dA+7IQ3Y4fKCodOFLZKaZqiEA0b2QkrxXu"
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC2ymnbDZfpIHj40vylDrTxqne0ij6U41kIq3QIalqI2EhD+2fleWaBhb+p3T6EHtGVlusQxLZIyrdddvcqNWHXJMhiA1c+RTHLO3vyOjSvhbjaeChNj06+x+Hh+pkm4nTVMZOkrc+afCeWbWGiPajlB7/ASZhmoC56ayC7MQav9tU4FCrhDG9jvPsV3VKcodmbxzGa/cja2zsmaA3SB+KehrfInEY/+KkruvUq+7S+pw0v55Flq/vVq9iowhUGnjPfmpODPfwM7i0bn0EHXPWHixUzNGdqUGroKy+BTXkh3zrNcW2rpiLDdzw+kzcnFrmw9FdOC8MVBLmL6LhCCDCWqMt0mjuegdndVvElKe9ASPuL2Vnb8qzLaIbqtqpcVbi/sPjcx3/Wx8RSiI2xLOAoabxipn8qTWDVfYnOlh54A/1U0qzDKoY8ytIe4B+IEIHSX7arV2xshvbNUsV2HCG+NOKPMDv9mtdHf6aIPAxwu3CbLrePT2pTQSX7RpyuUWisCIrsX3MDE/3pUwXEUShAgJGo/FhM2lWj/4iMg5pWuRj5wcuXzgKYmVfadNRvNyWR80v0X9QC3BMF9cDaMY8I9sgCWReYqPQ02QxNEucMK16Fm8dR7bbIFHJUBQBRI4pSVrULND+OmSwfB14aVzekUAv1HJ4eENNBZpXx96MIrw=="
      ];
      # Host key of the initrd SSH server for remotely unlocking the LUKS volume
      initrd.publicKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL4Sof4F+jNgEIg+3ML/GRrzg26iHLomZYpOzRNXx5Qp"
      ];
    };
  };

  networking.hostName = "albatros";
  networking.domain = "michai.li";

  imports = builtins.attrValues {
    inherit
      (iliPresets.hive)
      base
      ;
    inherit
      (iliPresets)
      nix
      openssh
      comma
      ;
  };

  system.stateVersion = "26.05";
}
