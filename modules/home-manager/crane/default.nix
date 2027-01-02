{ pkgs, ... }:
let
  # Crane (https://crane.casa) is a headless web engine for agents. Its MCP server
  # matches chrome-devtools-mcp, and its CLI dumps pages as Markdown. It is not in
  # nixpkgs, and building it needs an exact Zig dev build plus a prebuilt V8. So, as
  # with herdr, we pin the release tarball for macOS aarch64. That binary is signed
  # with a Developer ID and notarized, which is why fixup is off: stripping or
  # patching it would break the signature.
  #
  # This module installs the release only. The nightly (`crane-nightly`, with the
  # Markdown dump and get_page_markdown) comes from `just crane-nightly-update` in
  # ai-kitchen-dbx, because GitHub keeps only the last three nightlies, so a Nix hash
  # for one would stop resolving within days.
  #
  # To bump the version, edit `version`, then convert that tag's SHA256SUMS.txt entry
  # with `nix hash convert --hash-algo sha256 --to sri <hex>`.
  crane = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "crane";
    version = "0.1.0";

    src = pkgs.fetchurl {
      url = "https://github.com/crane-casa/crane/releases/download/v${version}/crane-v${version}-macos-arm64.tar.gz";
      hash = "sha256-Ti9v0iArasUese3OaxByLGt8QxCQJB6mPEMwXtzEifU=";
    };

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/crane $out/bin/crane
      install -Dm644 -t $out/share/doc/crane LICENSE THIRD_PARTY_NOTICES.md BUILD_INFO.txt
      runHook postInstall
    '';

    meta = {
      description = "Headless web platform engine for agents (CDP + built-in MCP server)";
      homepage = "https://crane.casa";
      license = pkgs.lib.licenses.mit;
      platforms = [ "aarch64-darwin" ];
      mainProgram = "crane";
    };
  };
in
{
  home.packages = [ crane ];
}
