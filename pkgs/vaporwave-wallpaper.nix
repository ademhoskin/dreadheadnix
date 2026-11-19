# The desktop wallpaper: a dark purple/orange vaporwave scene.
#
# Generated at build time rather than committed as an SVG or a PNG. That keeps
# the repo text-only and keeps the art on the same palette as the rest of the
# theme: change a hex value here and the wallpaper moves with it.
#
# The composition is deliberately dark and low-contrast. It is meant to read
# like a boot screen rather than a poster: near-black aubergine sky, a soft
# violet bloom, an orange horizon glow low in the frame, and a grid that is
# only suggested. The bar, wofi and window borders sit on top of this image,
# so anything brighter turns into visual noise.
#
# Palette (also in dotfiles/hypr/hyprland.conf):
#   base #05020a  surface #140a1e  raised #241236
#   text #f6ecf8  muted #a78bb8
#   violet #b967ff  magenta #ff4fa3  orange #ff7a2d  amber #ffd27a
{ stdenvNoCC, imagemagick }:

stdenvNoCC.mkDerivation {
  pname = "vaporwave-boot";
  version = "3";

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
    HY=1780
    CX=$((W / 2))

    # Sky. One vertical ramp with an orange band at the horizon, built from
    # adjacent gradient segments and blurred vertically. Stacked translucent
    # layers would leave visible seams where their bounding boxes end; a
    # blurred single column cannot.
    seg=0
    add_segment() {
      "$IM" -size "1x$2" gradient:"$1" "$work/seg$seg.png"
      seg=$((seg + 1))
    }
    add_segment '#040208-#080410' 700
    add_segment '#080410-#14081d' 500
    add_segment '#14081d-#24102e' 300
    add_segment '#24102e-#4a1733' 200
    add_segment '#4a1733-#7a2b32' 60
    add_segment '#7a2b32-#2e1024' 40
    add_segment '#2e1024-#15081a' 200
    add_segment '#15081a-#040208' 400
    "$IM" $(for i in $(seq 0 $((seg - 1))); do printf '%s ' "$work/seg$i.png"; done) \
      -append -blur 0x8 -filter Gaussian -resize "''${W}x$H!" "$work/sky.png"

    # Light. Blooms are evaluated at low resolution with -fx (smooth fields
    # need no detail) and scaled up, rather than drawn as small radial-gradient
    # layers: ImageMagick's radial-gradient does not reach zero alpha at the
    # image edge, so a composited layer leaves a visible straight seam where
    # its bounding box ends. These full-canvas fields fade to zero well inside
    # the frame.
    "$IM" -size 480x300 xc:'#5b2a8f' -alpha set -channel A \
      -fx '0.34*max(0,1-sqrt(((i-170)/230)^2+((j-110)/150)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom1.png"
    "$IM" -size 480x300 xc:'#8a2a6a' -alpha set -channel A \
      -fx '0.26*max(0,1-sqrt(((i-350)/200)^2+((j-60)/130)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/bloom2.png"
    "$IM" -size 480x300 xc:'#ff7a2d' -alpha set -channel A \
      -fx '0.44*max(0,1-sqrt(((i-240)/250)^2+((j-172)/48)^2))^2' \
      -filter Gaussian -resize "''${W}x$H!" "$work/glow.png"
    "$IM" "$work/sky.png" "$work/bloom1.png" -compose over -composite \
      "$work/scene1.png"
    "$IM" "$work/scene1.png" "$work/bloom2.png" -compose over -composite \
      "$work/scene2.png"
    "$IM" "$work/scene2.png" "$work/glow.png" -compose over -composite \
      "$work/scene.png"

    # Stars. Deterministic coordinates: no RANDOM, so the derivation is
    # reproducible. Sparse and dim; they exist to keep the top of the frame
    # from being a flat gradient.
    stars=""
    for i in $(seq 1 260); do
      x=$(((i * 7919 * 37 + 13) % W))
      y=$(((i * 104729 * 13 + 97) % 1450))
      stars+="point $x,$y "
    done
    "$IM" "$work/scene.png" -fill '#c8aede70' -stroke none -draw "$stars" "$work/scene-stars.png"

    bright=""
    for i in $(seq 1 34); do
      x=$(((i * 8191 * 53 + 41) % W))
      y=$(((i * 65537 * 7 + 19) % 1300))
      bright+="point $x,$y "
    done
    "$IM" "$work/scene-stars.png" -fill '#ffe9c8b0' -stroke none -draw "$bright" "$work/scene-stars2.png"

    # Sun. Small and low, mostly hidden by haze: a warm disc, not a poster
    # sun. The lower half is sliced by widening gaps, which reads as
    # vaporwave without the size or brightness dominating the desktop.
    SUN=620
    SC=$((SUN / 2))
    stripes=""
    sy=$((SC + 20))
    gap=5
    while [ "$sy" -lt "$SUN" ]; do
      sh=$((5 + (sy - SC) / 26))
      stripes+="rectangle 0,$sy $SUN,$((sy + sh)) "
      sy=$((sy + sh + gap))
      gap=$((gap + 2))
    done
    "$IM" -size "''${SUN}x$SUN" radial-gradient:'#ffe2b4-#ff5f2e' "$work/sun-core.png"
    "$IM" -size "''${SUN}x$SUN" xc:black -fill white \
      -stroke none -draw "circle $SC,$SC $SC,2" \
      -fill black -draw "$stripes" "$work/sun-mask.png"
    "$IM" "$work/sun-core.png" "$work/sun-mask.png" -alpha off \
      -compose CopyOpacity -composite "$work/sun.png"
    # 75% opacity so the sun sits behind the haze instead of on top of it.
    "$IM" "$work/sun.png" -channel A -evaluate multiply 0.75 +channel "$work/sun-dim.png"
    "$IM" "$work/scene-stars2.png" "$work/sun-dim.png" -gravity NorthWest \
      -geometry +$((CX - SC))+$((HY - SUN + 60)) -compose over -composite \
      "$work/scene-sun.png"

    # Floor. Nearly black plum with a thin orange wash at the top edge, so the
    # grid has something to stand on without lighting up the bottom third.
    FH=$((H - HY))
    "$IM" -size "''${W}x$FH" gradient:'#1c0a28-#040208' "$work/floor.png"
    "$IM" -size "''${W}x260" gradient:'#ff5f2e80-#00000000' "$work/floor-glow.png"
    "$IM" "$work/floor.png" "$work/floor-glow.png" -gravity NorthWest \
      -geometry +0+0 -compose over -composite "$work/floor2.png"

    # Grid. Vertical lines converge on the vanishing point; horizontal lines
    # are spaced geometrically. Both are held below 40% alpha, so the grid is
    # texture rather than a feature.
    vlines=""
    for i in $(seq -9 9); do
      bx=$((CX + i * 200))
      vlines+="line $CX,0 $bx,$FH "
    done
    "$IM" "$work/floor2.png" -fill none -stroke '#b967ff5c' -strokewidth 2 \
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
    "$IM" "$work/floor-v.png" -fill none -stroke '#ff7a2d54' -strokewidth 2 \
      -draw "$hlines" "$work/floor-grid.png"

    # Floor + sun. The floor is opaque at its top edge, which is what cuts the
    # sun off at the horizon.
    "$IM" "$work/scene-sun.png" "$work/floor-grid.png" -gravity SouthWest \
      -geometry +0+0 -compose over -composite "$work/scene-floor.png"

    # Horizon line. Brighter than the grid but still thin: the one hard edge
    # in an otherwise soft image, which is what makes the perspective read.
    "$IM" "$work/scene-floor.png" -stroke '#ffa06090' -strokewidth 2 \
      -draw "line 0,$HY $W,$HY" "$work/scene-line.png"

    # Vignette. Stronger than usual: the corners should fall away to base so
    # the wallpaper never competes with bar or window chrome at the edges.
    "$IM" -size "''${W}x$H" radial-gradient:'#00000000-#040208e6' "$work/vignette.png"
    "$IM" "$work/scene-line.png" "$work/vignette.png" -compose over -composite \
      -depth 8 -strip "$work/vaporwave-boot.png"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$TMPDIR/wallpaper/vaporwave-boot.png" "$out"
    runHook postInstall
  '';

  meta = {
    description = "Dark purple and orange vaporwave wallpaper (3840x2400)";
    platforms = [ "x86_64-linux" ];
  };
}
