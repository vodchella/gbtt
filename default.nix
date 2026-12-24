{ lib, stdenvNoCC, makeWrapper, bash, coreutils, findutils, git, fzf, gnugrep, gnused }:

stdenvNoCC.mkDerivation {
  pname = "gbtt";
  version = "0.1.0";
  src = lib.cleanSource ./.;
  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/gbtt" "$out/bin" "$out/share/gbtt"
    cp -r bin lib help "$out/libexec/gbtt/"
    cp -r shell "$out/share/gbtt/"
    cp README.md config.example "$out/share/gbtt/"
    patchShebangs "$out/libexec/gbtt/bin"

    for cmd in gb gbc gbd gbl gbp gbr gbs gbt gbtt gp; do
      makeWrapper "$out/libexec/gbtt/bin/$cmd" "$out/bin/$cmd" \
        --prefix PATH : "${lib.makeBinPath [ bash coreutils findutils git fzf gnugrep gnused ]}"
    done
    runHook postInstall
  '';

  meta = {
    description = "Git branch-based task tracker and project navigation toolkit";
    platforms = lib.platforms.linux;
    mainProgram = "gbtt";
  };
}
