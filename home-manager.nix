{ config, lib, pkgs, ... }:

let
  cfg = config.programs.gbtt;
  commands = [ "gb" "gbc" "gbd" "gbh" "gbl" "gbp" "gbr" "gbs" "gbt" "gbtt" "gp" ];
  live = cfg.sourceDir != null;

  integrationSource = path:
    if live then
      config.lib.file.mkOutOfStoreSymlink "${cfg.sourceDir}/shell/${path}"
    else
      "${cfg.package}/share/gbtt/shell/${path}";

  fishFunctions = lib.listToAttrs (map (name: {
    name = "fish/functions/${name}.fish";
    value.source = integrationSource "fish/functions/${name}.fish";
  }) [ "gp" "gbt" "gbtt" ]);
in
{
  options.programs.gbtt = {
    enable = lib.mkEnableOption "Git Branch Task Tracker";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./default.nix { };
      description = "Immutable Nix package (used when sourceDir is null).";
    };
    sourceDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Absolute GBTT checkout path for live, out-of-store symlinks.";
    };
    language = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum [ "en" "ru" ]);
      default = null;
      description = "Optional language override; otherwise GBTT reads its configuration.";
    };
    projectsDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional projects directory override.";
    };
    shells = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [ "bash" "zsh" "fish" ]);
      default = [ "fish" ];
      description = "Shell adapters to link. Source the Bash/Zsh adapter from your rc file.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !live || lib.hasPrefix "/" cfg.sourceDir;
        message = "programs.gbtt.sourceDir must be an absolute checkout path.";
      }
      {
        assertion = cfg.projectsDir == null || lib.hasPrefix "/" cfg.projectsDir;
        message = "programs.gbtt.projectsDir must be an absolute path.";
      }
    ];

    home.packages = if live then [ pkgs.bash pkgs.git pkgs.fzf pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gnused pkgs.python3 ] else [ cfg.package ];

    home.file = lib.optionalAttrs live (lib.listToAttrs (map (name: {
      name = ".local/bin/${name}";
      value.source = config.lib.file.mkOutOfStoreSymlink "${cfg.sourceDir}/bin/${name}";
    }) commands));

    home.sessionVariables =
      lib.optionalAttrs (cfg.language != null) { GBTT_LANG = cfg.language; }
      // lib.optionalAttrs (cfg.projectsDir != null) { GBTT_PROJECTS_DIR = cfg.projectsDir; };

    xdg.configFile =
      lib.optionalAttrs (lib.elem "fish" cfg.shells) fishFunctions
      // lib.optionalAttrs (lib.elem "bash" cfg.shells) {
        "gbtt/gbtt.bash".source = integrationSource "bash/gbtt.bash";
      }
      // lib.optionalAttrs (lib.elem "zsh" cfg.shells) {
        "gbtt/gbtt.zsh".source = integrationSource "zsh/gbtt.zsh";
      };
  };
}
