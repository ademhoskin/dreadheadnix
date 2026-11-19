# SDDM greeter theme: sddm-astronaut with the Dark Modern palette and wallpaper.
#
# The upstream theme hard-codes its theme file in metadata.desktop, so this
# wraps it instead of pointing SDDM at the package directly: copy the tree,
# drop in dotfiles/sddm/dark-modern.conf plus the generated wallpaper, and make
# that the default theme. The alternative (editing files in the store) is not
# possible, and a full fork would duplicate the QML.
#
# Background must be a path relative to the theme directory, which is why the
# wallpaper is copied into Backgrounds/ rather than referenced from the store.
{ stdenvNoCC, sddm-astronaut, themeWallpaper }:
stdenvNoCC.mkDerivation {
  pname = "sddm-dark-modern-theme";
  version = "1";

  dontUnpack = true;

  installPhase = ''
    runHook preInstall

    theme=$out/share/sddm/themes/dark-modern
    install -d "$theme"
    cp -r ${sddm-astronaut}/share/sddm/themes/sddm-astronaut-theme/. "$theme"/
    chmod -R u+w "$theme"

    install -m644 ${themeWallpaper} "$theme/Backgrounds/onedark.png"
    install -m644 ${../dotfiles/sddm/dark-modern.conf} "$theme/Themes/dark-modern.conf"

    substituteInPlace "$theme/metadata.desktop" \
      --replace-fail "ConfigFile=Themes/astronaut.conf" "ConfigFile=Themes/dark-modern.conf" \
      --replace-fail "Name=sddm-astronaut-theme" "Name=dark-modern"

    substituteInPlace "$theme/metadata.desktop" \
      --replace-fail "Theme-Id=sddm-astronaut-theme" "Theme-Id=dark-modern" \
      --replace-fail "Description=sddm-astronaut-theme" "Description=Dark Modern"

    runHook postInstall
  '';
}
