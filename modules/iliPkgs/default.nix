{iliPackages', ...}: {pkgs, ...}: {
  _module.args.iliPkgs = iliPackages' pkgs;
}
