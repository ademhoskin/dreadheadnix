{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "jcode";
  version = "1.0.0";

  # Upstream publishes a prebuilt x86_64-linux binary. There is no nixpkgs
  # attribute and no Cargo.lock-based build worth carrying here, so pin the
  # release asset and patch its interpreter/RPATH for NixOS.
  src = fetchurl {
    url = "https://github.com/1jehuang/jcode/releases/download/v${finalAttrs.version}/jcode-linux-x86_64.tar.gz";
    hash = "sha256-iOWiXduVWvyJr9YSKVDxIIX3klSVVv8gcQOFeQ5e8p0=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # The binary needs glibc and libgcc_s. Both must be explicit build inputs so
  # autoPatchelfHook puts their store paths in RUNPATH; on NixOS there is no
  # /usr/lib for the loader to fall back to.
  buildInputs = [
    stdenv.cc.libc
    stdenv.cc.cc.lib
  ];

  # autoPatchelfHook deliberately leaves glibc off RUNPATH; NixOS has no
  # /usr/lib for the loader to fall back to, so append it explicitly. This runs
  # after the wrap in postFixup, which is why it belongs in the hook variable
  # rather than a manual patchelf call.
  appendRunpaths = lib.makeLibraryPath [ stdenv.cc.libc ];

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    install -Dm755 jcode-linux-x86_64.bin $out/bin/jcode
    runHook postInstall
  '';

  # The store is immutable, so jcode's self-updater must never try to replace
  # this binary. --no-update is a global CLI flag and stays in front of any
  # subcommand.
  postFixup = ''
    wrapProgram $out/bin/jcode --add-flags --no-update
  '';

  meta = {
    description = "High-performance coding agent harness";
    homepage = "https://github.com/1jehuang/jcode";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "jcode";
  };
})
