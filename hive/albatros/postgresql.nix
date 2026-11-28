{pkgs, ...}: {
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_18;

    # The builtin locale provider doesn't depend on glibc, so glibc updates
    # can't change the collation order (and thus silently corrupt indexes).
    # https://wiki.postgresql.org/wiki/Locale_data_changes
    # https://www.postgresql.org/docs/18/collation.html#COLLATION-MANAGING
    initdbArgs = [
      "--encoding=UTF8"
      "--locale-provider=builtin"
      "--locale=C.UTF-8"
    ];

    settings = {
      shared_buffers = "1GB";
      effective_cache_size = "4GB";
      random_page_cost = 1.1;
      wal_compression = "zstd";
    };
  };
}
