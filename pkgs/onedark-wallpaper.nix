# The desktop wallpaper: a dark One Dark backdrop.
#
# Generated at build time rather than committed as an SVG or a PNG. That keeps
# the repo text-only and keeps the art on the same palette as the rest of the
# theme: change a hex value here and the wallpaper moves with it.
#
# The composition is deliberately plain and low-contrast. It is meant to read
# like a boot screen rather than a poster: a vertical ramp, a soft blue/purple
# bloom, and a darker vignette. The bar, wofi and window borders sit on top of
# this image, so anything brighter turns into visual noise.
#
# Palette: kept on the pre-switch One Dark ramp, so this image stays unchanged.
#   bg #282c34  bg_dark #21252b  bg_line #2c313c  selection #3e4451
#   fg #abb2bf  muted #5c6370
#   blue #61afef  purple #c678dd
{ stdenvNoCC, imagemagick }:

stdenvNoCC.mkDerivation {
  pname = "onedark-boot";
  version = "1";

  nativeBuildInputs = [ imagemagick ];
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    export MAGICK_TMPDIR="$TMPDIR"
    IM=$(command -v magick || command -v convert)
    work="$TMPDIR/wallpaper"
    mkdir -p "$work"

    W=3840
    H=2400

    # Vertical ramp. bg_dark at the top edge into the lighter window bg.
    "$IM" -size "''${W}x$H" gradient:'#21252b-#282c34' "$work/ramp.png"

    # Blooms. Evaluated at low resolution with -fx and scaled up, so there is
    # no visible detail to compete with the bar.
    "$IM" -size 480x300 xc:'#61afef' -alpha set -channel A \
      -fx '0.40*max(0,1-sqrt(((i-150)/240)^2+((j-90)/170)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom-blue.png"
    "$IM" -size 480x300 xc:'#c678dd' -alpha set -channel A \
      -fx '0.34*max(0,1-sqrt(((i-360)/260)^2+((j-210)/180)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom-purple.png"

    "$IM" "$work/ramp.png" "$work/bloom-blue.png" -compose over -composite \
      "$work/scene1.png"
    "$IM" "$work/scene1.png" "$work/bloom-purple.png" -compose over -composite \
      "$work/scene2.png"

    # Vignette. Darkens the corners so the wallpaper never competes with bar
    # or window chrome at the edges.
    "$IM" -size "''${W}x$H" radial-gradient:'#00000000-#21252b99' "$work/vignette.png"
    "$IM" "$work/scene2.png" "$work/vignette.png" -compose over -composite \
      -depth 8 -strip "$work/onedark-boot.png"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$TMPDIR/wallpaper/onedark-boot.png" "$out"
    runHook postInstall
  '';

  meta = {
    description = "Dark One Dark wallpaper (3840x2400)";
    platforms = [ "x86_64-linux" ];
  };
}
