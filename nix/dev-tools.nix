# Shared developer toolchain: home-manager profile and `nix develop` both use
# this list, so an editor sees the same binaries either way.
{ pkgs }:
with pkgs; [
  # core / shell
  neovim
  tmux
  ripgrep
  fd
  bat
  eza
  glow
  btop
  sops
  age
  delta
  lazygit
  gh
  just
  nushell

  # C / C++
  clang
  clang-tools
  lld
  lldb
  gnumake
  cmake
  neocmakelsp
  ninja
  pkg-config
  gdb
  valgrind
  doxygen

  # Rust
  cargo
  rustc
  rustfmt
  clippy
  rust-analyzer

  # Go
  go
  gopls
  gofumpt
  gotools
  delve

  # Zig
  zig

  # D
  ldc
  dub
  dtools
  dfmt
  dscanner
  serve-d

  # Java / Kotlin / .NET
  jdk21
  kotlin
  kotlin-language-server
  ktlint
  dotnet-sdk_11

  # Nix
  nil
  nixfmt

  # Node / JS
  nodejs
  bun
  pnpm
  yarn

  # Python
  python3
  uv
  pipx
  black
  isort
  python3Packages.debugpy

  # OCaml
  ocaml
  opam
  dune_3

  # Formatting / linting
  prettier
  stylua
  shfmt
  shellcheck

  # Language servers
  vtsls
  vscode-langservers-extracted
  tailwindcss-language-server
  basedpyright
  ruff
  lua-language-server
  zls
  bash-language-server
  marksman
  sqls
  dockerfile-language-server
  jdt-language-server
  csharp-ls
  ocamlPackages.ocaml-lsp
  yaml-language-server

  # Debug adapters
  vscode-js-debug
  netcoredbg

  # Terraform / HCL
  terraform
  terraform-ls

  # misc
  awscli2
]
