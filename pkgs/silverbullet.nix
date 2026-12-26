{
  lib,
  stdenv,
  fetchurl,
  unzip,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "silverbullet";
  version = "3.0.1";

  # nixpkgs still packages 2.12.1, which predates the MCP endpoint (/.mcp), so
  # pin upstream's statically linked release binary.
  src = fetchurl {
    url = "https://github.com/silverbulletmd/silverbullet/releases/download/${finalAttrs.version}/silverbullet-server-linux-x86_64.zip";
    hash = "sha256-2vRFU4PbuQF2wKvH1wCVsV3IjnHPQRzSnwvMVqfwjxQ=";
  };

  nativeBuildInputs = [ unzip ];

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    install -Dm755 silverbullet $out/bin/silverbullet
    runHook postInstall
  '';

  meta = {
    description = "Open-source, self-hosted, offline-capable Personal Knowledge Management (PKM) web application";
    homepage = "https://silverbullet.md";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "silverbullet";
  };
})
