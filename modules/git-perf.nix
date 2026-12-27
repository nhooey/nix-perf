{
  config,
  lib,
  pkgs,
  selfPackages ? { },
  ...
}:
let
  cfg = config.gitPerf;

  defaultGitPerfPackage =
    pkgs.git-perf or (selfPackages.git-perf or (import ../pkgs/git-perf.nix {
      inherit lib pkgs;
    })
    );

  baseEnv = {
    NIX_PERF_PROJECT = config.projectName;
  }
  // lib.optionalAttrs (config.cacheDir != null) {
    NIX_PERF_CACHE_DIR = config.cacheDir;
  };

  perfRecordWrapper = pkgs.writeShellApplication {
    name = cfg.commands.record;
    runtimeInputs = [
      cfg.package
      pkgs.coreutils
      pkgs.git
      pkgs.jq
    ]
    ++ lib.optional cfg.junit.normalizeXml pkgs.xmlstarlet;
    runtimeEnv =
      baseEnv
      // {
        NIX_PERF_JUNIT_OUT_FLAG = cfg.junit.outFlag;
        NIX_PERF_JUNIT_NORMALIZE = if cfg.junit.normalizeXml then "1" else "0";
        NIX_PERF_RECORD_NFB_JQ = "${../scripts/perf-record-nfb.jq}";
        NIX_PERF_RECORD_CLOSURES_JQ = "${../scripts/perf-record-closures.jq}";
        NIX_PERF_RECORD_HYPERFINE_JQ = "${../scripts/perf-record-hyperfine.jq}";
      }
      // lib.optionalAttrs (cfg.junit.command != null) {
        NIX_PERF_JUNIT_COMMAND = cfg.junit.command;
      };
    text = builtins.readFile ../scripts/perf-record.sh;
  };

  perfAuditWrapper = pkgs.writeShellApplication {
    name = cfg.commands.audit;
    runtimeInputs = [
      cfg.package
      pkgs.git
    ];
    runtimeEnv = baseEnv;
    text = builtins.readFile ../scripts/perf-audit.sh;
  };

  perfReportWrapper = pkgs.writeShellApplication {
    name = cfg.commands.report;
    runtimeInputs = [
      cfg.package
      pkgs.coreutils
      pkgs.git
    ];
    runtimeEnv = baseEnv;
    text = builtins.readFile ../scripts/perf-report.sh;
  };

  perfSyncWrapper = pkgs.writeShellApplication {
    name = cfg.commands.sync;
    runtimeInputs = [
      cfg.package
      pkgs.git
    ];
    runtimeEnv = baseEnv;
    text = builtins.readFile ../scripts/perf-sync.sh;
  };
in
{
  options.gitPerf = {
    enable = lib.mkEnableOption "Commit-linked git-perf historical stats commands";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultGitPerfPackage;
      defaultText = lib.literalExpression "pkgs.git-perf or self.packages.\${system}.git-perf";
      description = "git-perf package used by perf-* commands.";
    };

    category = lib.mkOption {
      type = lib.types.str;
      default = "perf";
      description = "Devshell command category for git-perf commands.";
    };

    junit = {
      command = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Language-agnostic test command invoked by perf-record to produce JUnit XML.";
      };

      outFlag = lib.mkOption {
        type = lib.types.str;
        default = "--out";
        description = "Flag passed to junit.command specifying the target JUnit XML path.";
      };

      normalizeXml = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Strip <properties>, <system-out>, and <system-err> with xmlstarlet before importing into git-perf.";
      };
    };

    commands = {
      record = lib.mkOption {
        type = lib.types.str;
        default = "perf-record";
        description = "Command name for recording benchmark and JUnit stats into git-perf.";
      };

      audit = lib.mkOption {
        type = lib.types.str;
        default = "perf-audit";
        description = "Command name for running git perf audit.";
      };

      report = lib.mkOption {
        type = lib.types.str;
        default = "perf-report";
        description = "Command name for generating HTML reports via git perf report.";
      };

      sync = lib.mkOption {
        type = lib.types.str;
        default = "perf-sync";
        description = "Command name for syncing refs/notes/perf-v3 with git remotes.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    build = {
      packages = [
        cfg.package
        perfRecordWrapper
        perfAuditWrapper
        perfReportWrapper
        perfSyncWrapper
      ];

      devshellCommands = [
        {
          name = cfg.commands.record;
          category = cfg.category;
          help = "Record JUnit, hyperfine, closure, and build timings into git-perf";
          package = perfRecordWrapper;
        }
        {
          name = cfg.commands.audit;
          category = cfg.category;
          help = "Audit commit performance history with git-perf";
          package = perfAuditWrapper;
        }
        {
          name = cfg.commands.report;
          category = cfg.category;
          help = "Generate HTML performance trend report with git-perf";
          package = perfReportWrapper;
        }
        {
          name = cfg.commands.sync;
          category = cfg.category;
          help = "Pull or push git-perf notes with the git remote";
          package = perfSyncWrapper;
        }
      ];
    };
  };
}
