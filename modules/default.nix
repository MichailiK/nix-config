# Called with this flake's args (see flake.nix).
{
  lib,
  ilib,
  ...
} @ args:
lib.pipe ./. [
  ilib.subDirectories
  (builtins.map (directory: {
    name = directory;
    value = {
      # If a module/subdirectory has a default.nix file, only import that. It's
      # called with this flake's args & must return a module (lib.modules.importApply).
      # Otherwise import all nix files as regular modules.
      imports =
        if (ilib.pathFileType ./${directory}/default.nix == "regular")
        then [(lib.modules.importApply ./${directory}/default.nix args)]
        else ilib.listNixFilesInDirectory ./${directory};
    };
  }))
  builtins.listToAttrs
]
