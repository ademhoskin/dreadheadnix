# tablet-osk: tiny libevdev daemon that starts/stops the on-screen keyboard
# on SW_TABLET_MODE transitions (lid folded into tablet mode).
{ stdenv, libevdev, pkg-config }:

stdenv.mkDerivation {
  pname = "tablet-osk";
  version = "0.1.0";

  src = ./.;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ libevdev ];

  installPhase = ''
    runHook preInstall
    install -Dm555 tablet-osk $out/bin/tablet-osk
    runHook postInstall
  '';
}
