{
  pkgs,
  config,
  ...
}:
{
  programs.fish = {
    enable = true;
    shellInit = ''
      # Nix
      if test -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish'
        source '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish'
      end
      # End Nix
    '';
    interactiveShellInit = ''
      set -U fish_greeting

      # Makes C^z go back to the background task (vim 99% of the time)
      bind \cz 'fg'

      starship init fish | source
      zoxide init fish | source

      # television (tv) shell integration. Binds ctrl-t to tv smart-autocomplete
      # (superseding fzf's ctrl-t file widget); atuin keeps ctrl-r. See
      # config/television/config.toml [shell_integration.keybindings].
      tv init fish | source

      set -g SHELL ${pkgs.fish}/bin/fish

      # Ghostty shell integration (sourced manually — programs.ghostty's built-in
      # integration is disabled; see modules/home-manager/default.nix). Guard on
      # the FILE existing, not just the var: ghostty-based terminals like cmux set
      # GHOSTTY_RESOURCES_DIR to a bundle that ships terminfo/themes but no
      # shell-integration, which would otherwise error on every shell start.
      if set -q GHOSTTY_RESOURCES_DIR
        set -l __ghostty_integration "$GHOSTTY_RESOURCES_DIR/shell-integration/fish/vendor_conf.d/ghostty-shell-integration.fish"
        test -f "$__ghostty_integration"; and source "$__ghostty_integration"
      end
    '';
    shellAbbrs = {
      vi = "nvim";
      vim = "nvim";
      g = "git";
      dc = "docker compose";
      tf = "terraform";
      n = "nvim";
      k = "kubectl";
    };
    functions = {
      gi = {
        description = "Pick commit for interactive rebase";
        body = ''
          set -l commit (git log --oneline --decorate | fzf --preview 'git show (echo {} | awk \'{ print $1 }\')' | awk '{ print $1 }')
          if test -n "$commit"
            git rebase $commit~1 --interactive --autosquash
          end
        '';
      };
      gf = {
        description = "Fixup a commit then autosquash";
        body = ''
          set -l commit (git log --oneline --decorate | fzf --preview 'git show (echo {} | awk \'{ print $1 }\')' | awk '{ print $1 }')
          if test -n "$commit"
            git commit --fixup $commit
            GIT_SEQUENCE_EDITOR=true git rebase $commit~1 --interactive --autosquash
          end
        '';
      };
      gc = {
        description = "fzf git checkout";
        body = ''
          git checkout (git branch -a --sort=-committerdate |
            fzf --preview 'git log (echo {} | sed -E -e \'s/^(\+|\*)//\' | string trim) -- ' |
            sed -E -e 's/^(\+|\*)//' |
            xargs basename |
            string trim)
        '';
      };
      # fzf-pick an AeroSpace window and focus it (ported from omerxx's nushell
      # `ff`). `aerospace list-windows --all` prints "<id> | <app> | <title>",
      # so the first field is the window id.
      ff = {
        description = "fzf-pick an AeroSpace window and focus it";
        body = ''
          set -l win (aerospace list-windows --all | fzf --no-sort)
          if test -n "$win"
            aerospace focus --window-id (echo $win | string split '|' | head -1 | string trim)
          end
        '';
      };
      # `isaac omni` pinned to one Omnigent server, e.g. `omni-dev claude`. Omnigent keeps
      # one host daemon per server, so sessions on different servers run side by side.
      # First use of a server: browser login; on a 412 run `omni-<name> setup` once.
      omni-gtm = {
        description = "isaac omni on the GTM server (gtm-ai-agent)";
        body = ''
          ISAAC_OMNI_SERVER=https://gtm-ai-agent.cloud.databricks.com/api/2.0/omnigent isaac omni $argv
        '';
      };
      omni-dev = {
        description = "isaac omni on the ai-devtools server (isaac.databricks.com/?o=1965859176160743)";
        body = ''
          ISAAC_OMNI_SERVER=https://dbc-a5d4177a-49dc.cloud.databricks.com/api/2.0/omnigent isaac omni $argv
        '';
      };
      # Isaac Claude billed to the Prototype Factory's service principal, not to me. The helper
      # (~/.local/bin/factory-isaac-token, from the factory setup) refreshes the 72h token in
      # ~/.isaac/gateway-overrides/ when under 48h remain. Extra args pass to `isaac claude`.
      pf = {
        description = "isaac claude as the Prototype Factory service principal";
        body = ''
          set -l cfg (factory-isaac-token factory-prototype-factory); or return
          ISAAC_GATEWAY_CFG=$cfg isaac claude $argv
        '';
      };
      # Plain omni (not isaac) on the FEVM talk-demo workspace, with its own state dir so
      # isaac's harness overrides in ~/.omnigent don't apply and model calls hit FEVM's gateway.
      # First use: `omni-fevm setup`, then `omni-fevm login <ws>`.
      # Hermetic: drops inherited ANTHROPIC_*/CLAUDE_CODE_*/OMNIGENT_*/UG_* vars (e.g. when run
      # from inside an agent session) so they can't reroute model calls to another gateway.
      omni-fevm = {
        description = "plain omni on the FEVM demo workspace (fevm-cjc, ~/.omnigent-fevm)";
        body = ''
          set -l scrub
          for v in (set -xn | string match -r '^(?:ANTHROPIC_|CLAUDE_CODE_|OMNIGENT_|UG_).*$|^(?:CLAUDECODE|DATABRICKS_WORKSPACE_ID)$')
            set -a scrub -u $v
          end
          env $scrub \
            OMNIGENT_CONFIG_HOME=$HOME/.omnigent-fevm \
            OMNIGENT_DATA_DIR=$HOME/.omnigent-fevm \
            OMNIGENT_SERVER=https://fevm-serverless-stable-sve6dz.cloud.databricks.com/api/2.0/omnigent \
            DATABRICKS_CONFIG_PROFILE=fevm-cjc \
            omni $argv
        '';
      };
      # Run an ai-kitchen-dbx `just` recipe from any directory, e.g. `kitchen link-agents`,
      # `kitchen sync-public`. Always uses the main checkout's justfile, so recipes act on main.
      kitchen = {
        description = "Run an ai-kitchen-dbx just recipe from anywhere";
        body = ''
          set -l repo $HOME/Projects/Databricks/ai-kitchen-dbx
          just --justfile $repo/justfile --working-directory $repo $argv
        '';
      };
    };
    shellAliases = {
      ga = "git add";
      gc = "git commit";
      gco = "git checkout";
      gcp = "git cherry-pick";
      gdiff = "git diff";
      gl = "git prettylog";
      gp = "git push";
      gs = "git status";
      gt = "git tag";
      ce = "echo 'export UV_PROJECT_ENVIRONMENT=$HOME/.virtualenvs/$(basename $PWD)' > .envrc";
      jd = "jj desc";
      jf = "jj git fetch";
      jn = "jj new";
      jp = "jj git push";
      js = "jj st";
      isaac = "dbexec repo run isaac";
      # window management / agents
      as = "aerospace"; # omerxx's shorthand; pairs with the `ff` function above
      hd = "herdr";     # agent workspace manager (no upstream alias — herdr postdates omerxx's configs)
    };
    plugins = [ ];
  };
}
