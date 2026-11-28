# dreadheadnix

NixOS flake for a Dell Inspiron 16 7630 2-in-1: flake + home-manager + disko,
Hyprland, Neovim, jcode. See `README.md` for install steps and repo layout.

Code style, commenting, doc-comment, commit and reporting conventions live
in the global rules at `~/.jcode/prompt-overlay.md` (checked in here as
`dotfiles/jcode/prompt-overlay.md`). They are not repeated below.

## Repo-specific rules

- **This repo is private**, but that is no excuse: never commit a secret, a password, a hash, or an API
  key in plaintext. The account password is generated at install time into
  `/var/lib/nixos-secrets/passwd`. API credentials are committed only as
  age-encrypted `secrets/secrets.yaml`, and sops-nix exposes them at
  `/run/secrets/<name>`; the age private key stays outside the tree.
- **The installer installs `inspironNoSecrets`.** `nixos-install` runs the
  activation script, and sops-nix needs the age key, which a fresh target does
  not have; restore it and switch to `#inspiron` after the first boot.
- **Nix**: prefer nixpkgs idioms — explicit options over magic, and don't
  duplicate what a module already provides. Check whether an option exists
  before hand-rolling a service.
- **`install.sh` is destructive.** It erases a whole disk. Any change to it
  keeps the typed confirmation step and the partition-label check.
- **`nixos/disko.nix` is not reversible.** There is no undo and no dual-boot
  support. Layout changes get rehearsed in the CI VM before they touch a disk.
- **The laptop config and the ISO config stay separate.** The ISO is built from
  `installation-cd-minimal.nix`, which overrides `fileSystems`; importing the
  laptop's disk layout into it silently discards that layout rather than
  erroring.
- **The CI-only `*Test` outputs may differ from the real ones in credential
  policy only.** `installerTest` and `inspironTest` exist so the rehearsal can
  reach a shell. Their disk layout, bootloader and services must stay identical
  to `installer` and `inspiron`, or the rehearsal stops proving anything. The
  rehearsal covers `inspironTest` (secrets off); the secrets-on activation path
  is not rehearsed.

## Verifying changes

Run `./scripts/check.sh` before calling a change done, or from inside the dev
shell with `nix develop -c ./scripts/check.sh`. It runs `nil diagnostics
--deny-warnings` on changed `.nix` files, evaluates every flake output, and
rejects added inline comment runs longer than three lines. `nix eval` on its own
is not enough: it misses LSP diagnostics and long comments.

Nix is available on the development machine, so the configuration can also be
evaluated locally without building anything:

```sh
nix eval --raw .#nixosConfigurations.inspiron.config.system.build.toplevel.drvPath > /dev/null
nix eval --raw .#nixosConfigurations.inspironNoSecrets.config.system.build.toplevel.drvPath > /dev/null
nix eval --raw .#nixosConfigurations.inspironTest.config.system.build.toplevel.drvPath > /dev/null
```

That catches a wrong option name or a broken import in about a minute. CI still
builds the ISO and rehearses the install; a local eval only proves evaluation.

Two jobs, and they prove different things: `build-iso` shows the configuration
evaluates and the ISO builds; `install-test` boots that ISO under UEFI in QEMU,
runs `install.sh` against a blank disk, and asserts the installed system boots.
Only the second one touches a disk, and it is the only thing that ever executes
`install.sh`.
