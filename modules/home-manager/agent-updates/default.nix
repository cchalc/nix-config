# Keeps omnigent, GTM Genie and the stock Genie Code CLI current, and makes GTM Genie
# omnigent's `genie` harness (omnigent >= 0.26.0).
#
# - omnigent: a uv tool from the configured package index (stable releases, not git main), so
#   `omni upgrade` follows tagged releases. Never omnigent's install.sh: it offers brew.
# - GTM Genie: updated only via `just gtm-genie-update` in ai-kitchen-dbx (Homebrew-safe).
# - Stock genie (~/.local/bin/genie, ~/.genie): official databricks/genie-code-cli install.sh.
# - crane-nightly (~/.local/bin): only via `just crane-nightly-update` in ai-kitchen-dbx (pinned,
#   hash-checked installer). GitHub keeps only three nightlies. The release `crane` is the nix
#   module ../crane.
#
# Harness wiring: omnigent resolves the binary from OMNIGENT_GENIE_PATH and seeds each
# session's private home from the runner's GENIE_HOME (forwarded to the runner only through
# OMNIGENT_RUNNER_ENV_PASSTHROUGH). It copies only config.toml and cannot pass
# `--profile`, so `genie-harness-home` writes GTM's base config + its managed `clf` profile
# to ~/.genie-omnigent/config.toml: the same effective config `gtm-genie` runs.
{ config, pkgs, ... }:
let
  home = config.home.homeDirectory;
  genieHarnessHomeDir = "${home}/.genie-omnigent";
  logFile = "${home}/Library/Logs/agent-tool-updates.log";

  genieHarnessHome = pkgs.writeShellApplication {
    name = "genie-harness-home";
    text = ''
      exec ${pkgs.python3.withPackages (ps: [ ps.tomli-w ])}/bin/python3 -I ${./genie-harness-home.py} "$@"
    '';
  };

  # Shared by the fish wrappers and the weekly job, so a daemon either one restarts
  # keeps routing `genie` to GTM Genie.
  harnessEnv = ''
    export OMNIGENT_GENIE_PATH="$HOME/.gtm-genie/bin/genie"
    export GENIE_HOME="${genieHarnessHomeDir}"
    export OMNIGENT_RUNNER_ENV_PASSTHROUGH="''${OMNIGENT_RUNNER_ENV_PASSTHROUGH:+$OMNIGENT_RUNNER_ENV_PASSTHROUGH,}GENIE_HOME"
  '';

  agentToolUpdates = pkgs.writeShellApplication {
    name = "agent-tool-updates";
    # PATH is set explicitly below: no Homebrew dirs, so no installer can find brew.
    runtimeInputs = [ ];
    text = ''
      set +e
      export PATH="$HOME/.nix-profile/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
      ${harnessEnv}

      log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }
      failed=()
      step() {
        local name="$1"
        shift
        log "== $name"
        if "$@" </dev/null; then log "ok: $name"; else log "FAILED: $name"; failed+=("$name"); fi
      }

      update_omnigent() { omni upgrade; }
      update_gtm_genie() {
        just -f "$HOME/Projects/Databricks/ai-kitchen-dbx/justfile" gtm-genie-update
      }
      update_crane_nightly() {
        just -f "$HOME/Projects/Databricks/ai-kitchen-dbx/justfile" crane-nightly-update
      }
      update_stock_genie() {
        local latest current dir
        latest="$(gh api repos/databricks/genie-code-cli/releases/latest --jq .tag_name)" || return 1
        latest="''${latest#v}"
        current="$(genie --version 2>/dev/null | awk '{ print $NF }')"
        if [[ "$current" == "$latest" ]]; then
          log "stock genie $current is the latest release"
          return 0
        fi
        log "stock genie $current -> $latest"
        dir="$(mktemp -d)"
        curl -fsSL -o "$dir/install.sh" \
          "https://github.com/databricks/genie-code-cli/releases/download/v$latest/install.sh" || return 1
        bash "$dir/install.sh" --no-modify-path --version "$latest"
      }

      log "agent-tool-updates start"
      step "omnigent (omni upgrade)" update_omnigent
      step "GTM Genie (just gtm-genie-update)" update_gtm_genie
      # Always regenerate: a GTM update can change its managed clf profile.
      step "genie harness home (genie-harness-home)" ${genieHarnessHome}/bin/genie-harness-home
      step "stock Genie Code CLI" update_stock_genie
      step "crane-nightly (just crane-nightly-update)" update_crane_nightly

      if ((''${#failed[@]})); then
        msg="Failed: $(IFS=', '; echo "''${failed[*]}"). See ${logFile}"
        log "$msg"
        /usr/bin/osascript -e "display notification \"$msg\" with title \"agent-tool-updates\"" || true
        exit 1
      fi
      log "agent-tool-updates done"
    '';
  };
in
{
  home.packages = [ genieHarnessHome agentToolUpdates ];

  # Weekly, Mondays 09:00. Run now: launchctl kickstart gui/$(id -u)/org.nix-community.home.agent-tool-updates
  launchd.agents.agent-tool-updates = {
    enable = true;
    config = {
      ProgramArguments = [ "${agentToolUpdates}/bin/agent-tool-updates" ];
      StartCalendarInterval = [ { Weekday = 1; Hour = 9; Minute = 0; } ];
      StandardOutPath = logFile;
      StandardErrorPath = logFile;
      RunAtLoad = false;
      ProcessType = "Background";
    };
  };

  # omni/omnigent carry the harness env, so the host daemon they start (and its runners)
  # route `genie` to GTM Genie. A daemon started elsewhere (desktop app) lacks it:
  # `omni stop`, then start from fish. omni-fevm calls omni, so it gets the same routing.
  programs.fish.functions = {
    omni = {
      description = "omni with GTM Genie as the genie harness (agent-updates module)";
      wraps = "omni";
      body = ''
        set -l pass GENIE_HOME
        set -q OMNIGENT_RUNNER_ENV_PASSTHROUGH; and set pass "$OMNIGENT_RUNNER_ENV_PASSTHROUGH,GENIE_HOME"
        env OMNIGENT_GENIE_PATH=$HOME/.gtm-genie/bin/genie GENIE_HOME=${genieHarnessHomeDir} \
          OMNIGENT_RUNNER_ENV_PASSTHROUGH=$pass command omni $argv
      '';
    };
    omnigent = {
      description = "omnigent with GTM Genie as the genie harness (agent-updates module)";
      wraps = "omnigent";
      body = ''
        set -l pass GENIE_HOME
        set -q OMNIGENT_RUNNER_ENV_PASSTHROUGH; and set pass "$OMNIGENT_RUNNER_ENV_PASSTHROUGH,GENIE_HOME"
        env OMNIGENT_GENIE_PATH=$HOME/.gtm-genie/bin/genie GENIE_HOME=${genieHarnessHomeDir} \
          OMNIGENT_RUNNER_ENV_PASSTHROUGH=$pass command omnigent $argv
      '';
    };
    # The managed Omnigent servers reject `harness: genie` until they run
    # omnigent >= 0.26, so the Genie harness runs on the local server for now.
    omni-genie = {
      description = "omnigent session on the GTM Genie harness (local server)";
      body = ''
        omni run --server local --harness genie $argv
      '';
    };
  };
}
