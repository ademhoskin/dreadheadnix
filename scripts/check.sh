#!/usr/bin/env bash
# Local pre-commit gate: LSP diagnostics, flake evaluation, comment runs.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
fail=0

mapfile -t files < <({ git diff --name-only --diff-filter=ACMR; git ls-files -o --exclude-standard; } | sort -u)
mapfile -t untracked < <(git ls-files -o --exclude-standard)

nix_files=()
for f in "${files[@]}"; do
  [[ $f == *.nix && -f $f ]] && nix_files+=("$f")
done
if ((${#nix_files[@]})); then
  echo "== nil diagnostics =="
  nil diagnostics --deny-warnings "${nix_files[@]}" || fail=1
else
  echo "== nil diagnostics: no changed .nix files =="
fi

echo "== nix eval =="
for c in inspiron inspironNoSecrets inspironTest installer installerTest; do
  if nix eval --raw ".#nixosConfigurations.$c.config.system.build.toplevel.drvPath" > /dev/null; then
    echo "ok: $c"
  else
    echo "FAIL: $c"; fail=1
  fi
done

echo "== comment gate =="
gate_fail=0
code_re='\.(nix|lua|sh|py|rs|go|ts|js|cpp|h|hpp|c|cs|kt|java|ml|zig|d|tf)$'
is_untracked() { local u; for u in "${untracked[@]}"; do [[ $1 == "$u" ]] && return 0; done; return 1; }

# Emits "lineno<TAB>text" for added lines; whole file when untracked.
added_lines() {
  if is_untracked "$1"; then
    awk '{ print NR "\t" $0 }' "$1"
  else
    git diff -U0 -- "$1" | awk '
      /^@@/ { split($3, a, ","); n = substr(a[1], 2) + 0; next }
      /^\+/  { print n "\t" substr($0, 2); n++; next }
      /^ /   { n++ }'
  fi
}

for f in "${files[@]}"; do
  [[ -f $f && $f =~ $code_re ]] || continue
  # '--' is comment syntax only in lua/hs; in shell it is a flag prefix.
  case $f in
    *.lua|*.hs) dash_comment=1 ;;
    *) dash_comment=0 ;;
  esac
  if ! out=$(added_lines "$f" | awk -v file="$f" -v dash="$dash_comment" '
    BEGIN { run = 0; start = 0; in_doc = 0; bad = 0 }
    {
      n = $0; sub(/\t.*/, "", n)
      t = $0; sub(/^[0-9]+\t/, "", t); sub(/^[ \t]+/, "", t)
      if (t ~ /^\/\/\// || t ~ /^\/\/!/ || t ~ /^\/\*\*/ || t ~ /^\/\*!/) {
        in_doc = (t !~ /\*\//); run = 0; next
      }
      if (in_doc) { if (t ~ /\*\//) in_doc = 0; run = 0; next }
      if (t ~ /^#/ || t ~ /^\/\// || t ~ /^\/\*/ || t ~ /^\*/ || (dash && t ~ /^--/) || t ~ /^;;/) {
        if (run == 0) start = n
        run++
      } else {
        run = 0
      }
      if (run == 4) { printf "%s:%s: comment run exceeds 3 lines\n", file, start; bad = 1 }
    }
    END { exit bad ? 1 : 0 }'); then
    echo "$out"
    gate_fail=1
  fi
done
((gate_fail)) || echo "ok: no comment run over 3 lines"

[[ $gate_fail -eq 0 ]] || fail=1

exit $fail
