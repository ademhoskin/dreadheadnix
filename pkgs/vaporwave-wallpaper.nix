# The desktop wallpaper: a purple/orange vaporwave sunset.
#
# Generated at build time rather than committed as an SVG or a PNG. That keeps
# the repo text-only and keeps the art on the same palette as the rest of the
# theme: change a hex value here and the wallpaper moves with it.
#
# The palette is documented once in dotfiles/hypr/hyprland.conf:
#   base #07030d  surface #140a1e  raised #241236
#   text #f6ecf8  muted #a78bb8
#   violet #b967ff  magenta #ff4fa3  orange #ff7a2d  amber #ffd27a
{ stdenvNoCC, imagemagick }:

stdenvNoCC.mkDerivation {
  pname = "vaporwave-sunset";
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
    HOR=1480
    CX=$((W / 2))

    # Sky. Near-black aubergine at the top, magenta-violet at the horizon, so
    # the upper third stays dark enough for the bar and window text to sit on.
    "$IM" -size "''${W}x$H" gradient:'#07030d-#4b1150' "$work/sky.png"

    # Stars. Deterministic coordinates: no RANDOM, so the derivation is
    # reproducible. Two passes give a few brighter points among the dim ones.
    stars=""
    for i in $(seq 1 170); do
      x=$(((i * 7919 * 37 + 13) % W))
      y=$(((i * 104729 * 13 + 97) % 1250))
      stars+="point $x,$y "
    done
    "$IM" "$work/sky.png" -fill '#d9c2ecb8' -stroke none -draw "$stars" "$work/sky-stars.png"

    bright=""
    for i in $(seq 1 26); do
      x=$(((i * 8191 * 53 + 41) % W))
      y=$(((i * 65537 * 7 + 19) % 1100))
      bright+="point $x,$y "
    done
    "$IM" "$work/sky-stars.png" -fill '#fff4d9ee' -stroke none -draw "$bright" "$work/sky2.png"

    # Horizon bloom. An orange ellipse centred just above the horizon, wide
    # enough to wash the grid lines without turning the sky orange.
    "$IM" -size "''${W}x1000" radial-gradient:'#ff7a2ecc-#07030d00' "$work/glow.png"
    "$IM" "$work/sky2.png" "$work/glow.png" -gravity NorthWest \
      -geometry +0+$((HOR - 500)) -compose over -composite "$work/scene.png"

    # Sun. Warm core to orange rim, with the lower half sliced by widening
    # gaps: the classic vaporwave disc. The mask is a white circle minus black
    # stripes, used as the alpha channel.
    SUN=1060
    SC=$((SUN / 2))
    stripes=""
    sy=$((SC + 30))
    gap=7
    while [ "$sy" -lt "$SUN" ]; do
      sh=$((8 + (sy - SC) / 22))
      stripes+="rectangle 0,$sy $SUN,$((sy + sh)) "
      sy=$((sy + sh + gap))
      gap=$((gap + 3))
    done
    "$IM" -size "''${SUN}x$SUN" radial-gradient:'#fff2ce-#ff5f2e' "$work/sun-core.png"
    "$IM" -size "''${SUN}x$SUN" xc:black -fill white \
      -stroke none -draw "circle $SC,$SC $SC,2" \
      -fill black -draw "$stripes" "$work/sun-mask.png"
    "$IM" "$work/sun-core.png" "$work/sun-mask.png" -alpha off \
      -compose CopyOpacity -composite "$work/sun.png"
    "$IM" "$work/scene.png" "$work/sun.png" -gravity NorthWest \
      -geometry +$((CX - SC))+$((HOR - SUN + 90)) -compose over -composite \
      "$work/scene-sun.png"

    # Floor. Darker plum with an orange wash at the top edge, so the grid sits
    # on something rather than floating on a flat colour.
    FH=$((H - HOR))
    "$IM" -size "''${W}x$FH" gradient:'#31103c-#07030d' "$work/floor.png"
    "$IM" -size "''${W}x420" gradient:'#ff5f2ed0-#00000000' "$work/floor-glow.png"
    "$IM" "$work/floor.png" "$work/floor-glow.png" -gravity NorthWest \
      -geometry +0+0 -compose over -composite "$work/floor2.png"

    # Grid. Vertical lines converge on the vanishing point at (CX, 0) in
    # floor coordinates; horizontal lines are spaced geometrically so they
    # bunch toward the horizon like a real perspective plane.
    vlines=""
    for i in $(seq -16 16); do
      bx=$((CX + i * 120))
      vlines+="line $CX,0 $bx,$FH "
    done
    "$IM" "$work/floor2.png" -fill none -stroke '#b967ff99' -strokewidth 2 \
      -draw "$vlines" "$work/floor-v.png"

    hlines=""
    hy=4
    step=6
    while [ "$hy" -lt "$FH" ]; do
      hlines+="line 0,$hy $W,$hy "
      hy=$((hy + step))
      step=$((step * 136 / 100))
      [ "$step" -gt 400 ] && step=400
    done
    "$IM" "$work/floor-v.png" -fill none -stroke '#ff7a2d8c' -strokewidth 2 \
      -draw "$hlines" "$work/floor-grid.png"

    # Floor + sun. The floor is opaque at its top edge, which is what cuts the
    # sun off at the horizon.
    "$IM" "$work/scene-sun.png" "$work/floor-grid.png" -gravity SouthWest \
      -geometry +0+0 -compose over -composite "$work/scene-floor.png"

    # Horizon line. Thin and bright: the one hard edge in an otherwise soft
    # image, which is what makes the perspective read.
    "$IM" "$work/scene-floor.png" -stroke '#ffb066ff' -strokewidth 3 \
      -draw "line 0,$HOR $W,$HOR" "$work/scene-line.png"

    # Vignette. Pulls the corners toward the base colour so the wallpaper does
    # not fight the bar and window chrome at the screen edges.
    "$IM" -size "''${W}x$H" radial-gradient:'#00000000-#07030dd0' "$work/vignette.png"
    "$IM" "$work/scene-line.png" "$work/vignette.png" -compose over -composite \
      -depth 8 -strip "$work/vaporwave-sunset.png"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$TMPDIR/wallpaper/vaporwave-sunset.png" "$out"
    runHook postInstall
  '';

  meta = {
    description = "Purple and orange vaporwave sunset wallpaper (3840x2400)";
    platforms = [ "x86_64-linux" ];
  };
}
