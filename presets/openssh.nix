{
  config,
  lib,
  ...
}: {
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      UsePAM = false;
    };
  };

  # Filter internet SSH scans/bruteforce noise out of the journal.
  systemd.services.sshd.serviceConfig.LogFilterPatterns = lib.mkIf config.services.openssh.enable [
    ''~^Invalid user .* from \S+ port \d+$''
    ''~^(Connection (closed|reset) by|Disconnected from) invalid user .* \S+ port \d+ \[preauth\]$''
    ''~^User \S+ not allowed because .*$''

    ''~^Connection (closed|reset) by \S+ port \d+ \[preauth\]$''
    ''~^Timeout before authentication for connection from \S+ to \S+, pid = \d+$''

    ''~^error: kex_exchange_identification: ''
    ''~^error: Protocol major versions differ: ''
    ''~^banner exchange: Connection from \S+ port \d+: ''
    ''~^Unable to negotiate with \S+ port \d+: ''
    ''~^WARNING: connection from \S+ port \d+ is not using a post-quantum key exchange algorithm: .* \[preauth\]$''

    ''~^drop connection #\d+ from \S+ on \S+ penalty: ''
    ''~^srclimit_penalise: ''
    ''~^PerSourcePenalties logging rate-limited: ''
  ];

  # Allows using private SSH keys for authentication via PAM
  security.pam = lib.mkIf config.services.openssh.enable {
    services.sudo.rssh = true;
    rssh = {
      enable = true;
      settings = {
        cue = true;
      };
    };
  };
}
