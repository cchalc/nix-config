{ pkgs, ... }:
let
  # Leech (https://github.com/cyriltovena/leech) is a native disk explorer written in
  # Blood. Its flake is Linux-only and the macOS build needs an exact Blood toolchain,
  # so, as with crane and herdr, we pin the release's universal app tarball (the same
  # file the upstream Homebrew formula installs). The app is ad hoc signed, so fixup
  # is off: stripping or patching it would break the signature.
  #
  # The app lands in ~/Applications/Home Manager Apps; `leech` on PATH execs the app
  # binary directly, like the tap's launcher does for Leech. In-app "Install Update"
  # can't touch the read-only store, so upgrade here instead.
  #
  # To bump the version, edit `version`, then convert that tag's
  # leech-<version>-macos-universal-app.tar.gz.sha256 with
  # `nix hash convert --hash-algo sha256 --to sri <hex>`.
  leech = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "leech";
    version = "0.1.11";

    src = pkgs.fetchurl {
      url = "https://github.com/cyriltovena/leech/releases/download/v${version}/leech-${version}-macos-universal-app.tar.gz";
      hash = "sha256-Jc54z/yTp2tTMZrSH89glQqpSFi6+zX7vbaQARAVusc=";
    };

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out/Applications $out/bin $out/share/doc/leech
      cp -R Leech.app $out/Applications/
      cp -R LICENSE third-party $out/share/doc/leech/
      cat > $out/bin/leech <<EOF
      #!/bin/sh
      exec "$out/Applications/Leech.app/Contents/MacOS/Leech" "\$@"
      EOF
      chmod 755 $out/bin/leech
      runHook postInstall
    '';

    meta = {
      description = "Native disk explorer with a live map and cleanup review";
      homepage = "https://github.com/cyriltovena/leech";
      license = pkgs.lib.licenses.mit;
      platforms = [ "aarch64-darwin" "x86_64-darwin" ];
      mainProgram = "leech";
    };
  };
in
{
  home.packages = [ leech ];
}
