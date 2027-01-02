{ pkgs, ... }:
let
  # tangled (https://tangled.org/docs/guides/cli/) is the CLI for Tangled, the git
  # forge on AT Protocol. Upstream's flake builds it from source, and that needs
  # network access inside the build sandbox, which this machine doesn't have. So, as
  # with crane and leech, we pin the prebuilt aarch64-darwin release tarball. That's
  # the same file `cli.tangled.org/install.sh` downloads.
  #
  # The tarball ships man pages and bash/zsh/fish completions under share/, so we
  # copy the whole share tree and home-manager links it into the profile.
  #
  # The CLI embeds an agent skill. We write it out at build time into
  # share/tangled/skill/SKILL.md and link that directory to ~/.claude/skills/tangled.
  # ~/.agents/skills/claude points at ~/.claude/skills, so Claude Code, pi, omnigent
  # and ucode all see the skill, and it changes whenever the version is bumped.
  #
  # To bump the version, edit `version`, then convert the hex hash in that tag's
  # tangled-v<version>-aarch64-darwin.tar.gz.sha256 with
  # `nix hash convert --hash-algo sha256 --to sri <hex>`. Tags are listed at
  # https://tangled.org/tangled.org/core/tags (look for cli-v*).
  tangled = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "tangled";
    version = "0.1.0";

    src = pkgs.fetchurl {
      url = "https://tangled.org/tangled.org/core/tags/cli-v${version}/download/tangled-v${version}-aarch64-darwin.tar.gz";
      hash = "sha256-Kyvu7p5LqmKUieDBGe9DAvl3gKhrP+cq+Hf1m19Up2g=";
    };

    dontConfigure = true;
    dontBuild = true;
    # The binary is ad hoc signed; stripping or patching it would break the signature.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin $out/share/tangled/skill
      cp bin/tangled $out/bin/tangled
      chmod 755 $out/bin/tangled
      cp -R share/. $out/share/
      HOME="$TMPDIR" $out/bin/tangled skill show > $out/share/tangled/skill/SKILL.md
      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      HOME="$TMPDIR" $out/bin/tangled --version | grep -q "tangled ${version}"
      grep -q '^name: tangled$' $out/share/tangled/skill/SKILL.md
    '';

    meta = {
      description = "Command line client for Tangled, the git forge on AT Protocol";
      homepage = "https://tangled.org/tangled.org/core";
      license = pkgs.lib.licenses.mit;
      platforms = [ "aarch64-darwin" ];
      mainProgram = "tangled";
    };
  };
in
{
  home.packages = [ tangled ];

  # One real copy of the skill lives in the store, and every agent reaches it through this link.
  home.file.".claude/skills/tangled".source = "${tangled}/share/tangled/skill";
}
