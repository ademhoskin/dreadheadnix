# The desktop wallpaper: a dark Modus Vivendi Tinted backdrop.
# Generated at build time rather than committed as an SVG or a PNG, keeping the
# repo text-only and the art on the same palette as the rest of the theme.

# The composition is deliberately plain and low-contrast. It is meant to read
# like a boot screen rather than a poster: a vertical ramp, a soft blue/magenta
# bloom, and a darker vignette.

# The bar, wofi and window borders sit on top of this image, so anything
# brighter turns into visual noise.

# Palette: Modus Vivendi Tinted, matching the kitty and Hyprland theme.
#   bg-main #0d0e1c  bg-dim #1d2235  blue #2fafff  magenta #b6a0ff
{ stdenvNoCC, imagemagick }:

stdenvNoCC.mkDerivation {
  pname = "modus-boot";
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

    # Vertical ramp. bg-main at the top edge into the lighter window bg.
    "$IM" -size "''${W}x$H" gradient:'#0d0e1c-#1d2235' "$work/ramp.png"

    # Blooms. Evaluated at low resolution with -fx and scaled up, so there is
    # no visible detail to compete with the bar.
    "$IM" -size 480x300 xc:'#2fafff' -alpha set -channel A \
      -fx '0.40*max(0,1-sqrt(((i-150)/240)^2+((j-90)/170)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom-blue.png"
    "$IM" -size 480x300 xc:'#b6a0ff' -alpha set -channel A \
      -fx '0.34*max(0,1-sqrt(((i-360)/260)^2+((j-210)/180)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom-magenta.png"

    "$IM" "$work/ramp.png" "$work/bloom-blue.png" -compose over -composite \
      "$work/scene1.png"
    "$IM" "$work/scene1.png" "$work/bloom-magenta.png" -compose over -composite \
      "$work/scene2.png"

    # Vignette. Darkens the corners so the wallpaper never competes with bar
    # or window chrome at the edges.
    "$IM" -size "''${W}x$H" radial-gradient:'#00000000-#0d0e1caa' "$work/vignette.png"
    "$IM" "$work/scene2.png" "$work/vignette.png" -compose over -composite \
      -depth 8 -strip "$work/modus-boot.png"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$TMPDIR/wallpaper/modus-boot.png" "$out"
    runHook postInstall
  '';

  meta = {
    description = "Modus Vivendi Tinted dark wallpaper (3840x2400)";
    platforms = [ "x86_64-linux" ];
  };
}
