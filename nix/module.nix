# NixOS: Arke, and its search service (`arke --indexd run`), which keeps whole-computer search
# current, also while Arke is closed. NixOS builds /etc from this configuration, so Arke's own
# "Install" button can't add the service there; this module does instead.
#
# The unit follows the one Arke writes elsewhere (`arke --indexd unit`, from
# crates/indexd/src/linux/install.rs in Arke's repository).
self:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.arke;
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;
in
{
  options.programs.arke = {
    enable = mkEnableOption "Arke, a file manager that never freezes";

    package = mkOption {
      type = types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.arke;
      defaultText = lib.literalExpression "arke-packages.packages.\${system}.arke";
      description = "The Arke package (`arke-rc` for the release candidates).";
    };

    searchService = {
      enable = mkEnableOption ''
        Arke's search service: whole-computer search stays current, also while Arke is closed
        (fanotify, as root)'';

      users = mkOption {
        type = types.listOf types.str;
        default = lib.attrNames (lib.filterAttrs (_: u: u.isNormalUser) config.users.users);
        defaultText = lib.literalMD "every user with `isNormalUser`";
        example = [ "alice" ];
        description = ''
          Who may follow changes through the service. Each sees only the changes in folders
          they can open.
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    systemd.services.arke-indexd = mkIf cfg.searchService.enable {
      description = "Arke index service: keeps whole-computer search up to date";
      documentation = [ "https://github.com/Koimsurai/Arke/blob/main/docs/change-journal.md" ];
      after = [ "local-fs.target" ];
      wantedBy = [ "multi-user.target" ];
      # Who may connect: one uid a line, read on each connection.
      preStart = ''
        users=$STATE_DIRECTORY/users
        : > "$users.partial"
        for name in ${lib.escapeShellArgs cfg.searchService.users}; do
          ${pkgs.coreutils}/bin/id -u "$name" >> "$users.partial" 2>/dev/null || true
        done
        ${pkgs.coreutils}/bin/mv "$users.partial" "$users"
      '';
      serviceConfig = {
        ExecStart = "${lib.getExe cfg.package} --indexd run";
        Restart = "on-failure";
        RestartSec = 5;
        StateDirectory = "arke-indexd";
        StateDirectoryMode = "0755";
        RuntimeDirectory = "arke-indexd";
        RuntimeDirectoryMode = "0755";
        CapabilityBoundingSet = [
          "CAP_SYS_ADMIN"
          "CAP_DAC_READ_SEARCH"
          "CAP_SETUID"
          "CAP_SETGID"
        ];
        AmbientCapabilities = "";
        PrivateMounts = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        PrivateTmp = true;
        PrivateDevices = false;
        PrivateNetwork = true;
        RestrictAddressFamilies = "AF_UNIX";
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectKernelLogs = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectHostname = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        Nice = 5;
        IOSchedulingClass = "idle";
        MemoryMax = "1G";
      };
    };
  };
}
