# tmux from git master, not from nixpkgs.
#
# nixpkgs unstable ships tmux 3.8. Its input parser still drops APC sequences,
# the introducer for the kitty graphics protocol, so inline images never reach
# the terminal from inside a pane. image-kitty.c landed after 3.8, so no tagged
# release has it yet.
#
# The source comes from the `tmux-src` flake input (github:tmux/tmux/master)
# rather than a hard-coded commit, so `nix flake update tmux-src` moves it.
#
# Delete this file and the overlay in nixos/configuration.nix once nixpkgs
# carries image-kitty.c.
{ tmux, tmux-src, libpng, zlib, ... }:
tmux.overrideAttrs (old: {
  # master reports itself as "next-3.9"; the snapshot has no release number.
  version = "next-3.9";
  src = tmux-src;

  # master's --enable-images (--enable-sixel is kept as an alias) now compiles
  # the PNG/GIF decoders in, so zlib and libpng are required. Neither was a
  # dependency of the sixel-only build.
  buildInputs = (old.buildInputs or [ ]) ++ [ libpng zlib ];

  # nixpkgs carries a control-notify uninitialised read fix; it is already
  # upstream in this snapshot, so the patch no longer applies.
  patches = [ ];

  # versionCheckHook compares `tmux -V` against `version`, and a snapshot
  # reports "next-3.9"; there is nothing meaningful to compare.
  doInstallCheck = false;
})
