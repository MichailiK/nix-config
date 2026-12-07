# OpenPGP Web Key Directory (WKD), advanced method: every domain's certs are
# served at https://openpgpkey.<domain>/.well-known/openpgpkey/<domain>/hu/<hash>
#
# DNS for each domain: openpgpkey.<domain> pointing at albatros. Domains outside
# Knot's zones also need their ACME challenge delegated, see
# mich.node.caddy.dns.delegatedChallenges (./dns.nix).
#
# Check with: sq network wkd search <address>
{
  config,
  lib,
  pkgs,
  iliPkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.node.caddy.wkd;

  tree =
    pkgs.runCommand "wkd" {
      nativeBuildInputs = [iliPkgs.sequoia-sq];
    } (lib.concatMapStrings (domain: ''
        sq --home none network wkd publish --create --method advanced \
          --domain ${lib.escapeShellArg domain} \
          ${lib.concatMapStringsSep " " (cert: "--cert-file ${cert}") cfg.certs} \
          "$out"
      '')
      cfg.domains);

  site = {
    logFormat = null;

    extraConfig = ''
      header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
      header X-Content-Type-Options "nosniff"
      header X-Robots-Tag "noindex"
      # The WKD draft asks for CORS, so web clients can fetch certs, too
      header Access-Control-Allow-Origin "*"

      @cert path_regexp ^/\.well-known/openpgpkey/[^/]+/hu/[^/]+$
      header @cert Content-Type "application/octet-stream"

      root * ${tree}
      file_server
    '';
  };
in {
  options.mich.node.caddy.wkd = {
    domains = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["example.org"];
      description = "Mail domains to serve a WKD for, at openpgpkey.<domain>.";
    };

    certs = mkOption {
      type = types.listOf types.path;
      default = [];
      description = ''
        OpenPGP certificates (binary or armored) to publish. Each is published
        for the addresses of its user IDs in `domains`. A revoked cert stays
        useful here, to spread its revocation.
      '';
    };
  };

  config = lib.mkIf (cfg.domains != []) {
    assertions = [
      {
        assertion = cfg.certs != [];
        message = "mich.node.caddy.wkd.domains is set, but there are no certs to publish";
      }
    ];

    services.caddy.virtualHosts = lib.genAttrs (map (domain: "openpgpkey.${domain}") cfg.domains) (_: site);
  };
}
