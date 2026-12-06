{
  config,
  lib,
  iliPkgs,
  ...
}: let
  cfg = config.mich.programs.openpgp-card-ssh-agent;
in {
  options.mich.programs.openpgp-card-ssh-agent = {
    enable = lib.mkEnableOption ''
      Enable openpgp-card-ssh-agent, an SSH agent backed by OpenPGP card
      authentication keys.
    '';
    package = lib.mkPackageOption iliPkgs "openpgp-card-ssh-agent" {pkgsText = "iliPkgs";};
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !config.programs.gnupg.agent.enableSSHSupport;
        message = "mich.programs.openpgp-card-ssh-agent conflicts with programs.gnupg.agent.enableSSHSupport";
      }
      {
        assertion = !config.programs.ssh.startAgent;
        message = "mich.programs.openpgp-card-ssh-agent conflicts with programs.ssh.startAgent";
      }
      {
        assertion = !config.services.gnome.gcr-ssh-agent.enable;
        message = "mich.programs.openpgp-card-ssh-agent conflicts with services.gnome.gcr-ssh-agent";
      }
    ];

    environment.systemPackages = [cfg.package];

    services.pcscd.enable = true;

    environment.extraInit = ''
      if [ -z "$SSH_AUTH_SOCK" ]; then
        export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/openpgp-card/ssh-agent.sock"
      fi
    '';

    systemd.user.sockets.openpgp-card-ssh-agent = {
      description = "ssh-agent backed by OpenPGP card authentication keys";
      wantedBy = ["sockets.target"];
      listenStreams = ["%t/openpgp-card/ssh-agent.sock"];
      socketConfig = {
        SocketMode = "0600";
        DirectoryMode = "0700";
      };
    };
    systemd.user.services.openpgp-card-ssh-agent = {
      description = "ssh-agent backed by OpenPGP card authentication keys";
      requires = ["openpgp-card-ssh-agent.socket"];
      serviceConfig.ExecStart = "${lib.getExe cfg.package} -H fd://";
    };
  };
}
