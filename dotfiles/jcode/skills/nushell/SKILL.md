---
name: nushell
description: Use when working in nushell, writing nu scripts or config, or translating zsh/bash habits to nushell's typed pipelines.
---

# Nushell

Target: `nu` 0.116.1. Keep bash for POSIX scripts that must run under `/bin/sh`.
Interactive shell, ad-hoc data work, and anything that benefits from typed
pipelines: use nu.

## Mental model

Pipelines carry values, so filter and shape tables directly instead of cutting
text.

```nu
ls | where size > 1mb | sort-by modified | select name size
```

Each stage sees a real `table`, `record`, `list`, or scalar. `get`, `where`,
`sort-by`, and friends work on structure, so fields with spaces survive without
quoting games.

## Builtins vs externals

`ls`, `ps`, `sys`, `open`, `glob`, `path`, `save`, `http`, `which` are nushell
builtins and return typed values. Anything else is an external command and
returns text. Prefix with `^` to force the external when a builtin shadows it.

```nu
ps | where mem > 100mb | sort-by mem --reverse | first 5 | select pid name mem
^git --version | str trim
```

Nushell does not parse coreutils output for you. Split and parse by hand, or
better, ask the tool for a machine format.

```nu
^df -h | complete | get stdout | detect columns --guess | select Filesystem Size "Use%" | first 3
"alice 3\nbob 7" | lines | parse "{name} {score}" | into int score
```

Use `lines` for line-oriented text, `detect columns` for whitespace-aligned
tables, `parse` for your own pattern, and `from json|csv|toml|yaml` for data.
An external's byte stream is not a string, so `complete | get stdout` when a
filter such as `detect columns` needs one.

## Column work

```nu
let people = [
  {name: alice, dept: eng, score: 3}
  {name: bob, dept: ops, score: 7}
  {name: carol, dept: eng, score: 5}
]
$people | sort-by score --reverse | select name score
$people | group-by dept | transpose dept members
$people | reject dept | insert active true | update score { |r| $r.score + 1 }
```

- `get` one cell or path, `select` keep columns, `reject` drop columns.
- `rename` renames a column, `insert` adds one, `update` rewrites it.
- `group-by` returns a record keyed by value, so `transpose` turns it back into
  a table.
- `transpose` pivots a table to columns and a record to a table.

## Transformations

```nu
1..5 | each { |n| $n * 2 }
1..4 | par-each { |n| { n: $n, square: ($n * $n) } }
[1 2 3 4] | reduce -f 0 { |it acc| $acc + $it }
ls | where type == file | where size > 0b | length
5 | $in * 2
```

`each` maps in order, `par-each` maps in parallel, `reduce -f` carries an
accumulator, `where` keeps rows (it replaced `filter`), `$in` is the pipeline
input.

## Formats

```nu
'{ "a": 1, "b": [2, 3] }' | from json | get b.1
[{id: 1} {id: 2}] | to csv | from csv | get 1.id | into int
{a: 1, b: {c: 2}} | to toml | from toml
```

```nu
let f = ($nu.temp-dir | path join "nu-demo.json")
[{id: 1} {id: 2}] | to json | save -f $f
open $f | get 1.id
rm $f
```

Prefer a tool's own `--json`, `--porcelain`, or `--format` over scraping its
human output. `open` infers the format from the extension; use `open --raw`
when you want the bytes.

## Strings and interpolation

```nu
let name = "world"
$"hello ($name)"
"hello ($name)"
$"cwd is (pwd)"
"a,b,c" | split row ","
"  padded  " | str trim
"nu-0.116.1" | str contains "0.11"
"a-b-c" | str replace -a "-" "+"
"src/main.rs" | str starts-with "src/"
'x=1 y=2' | parse --regex '(\w+)=(\w+)'
"one\ntwo" | lines
```

Only `$"..."` interpolates. Double quotes without the `$` are literal, and
single quotes never process escapes, which makes them the safe home for regex.

## Env, defs, errors

```nu
$env.DEMO = "high"
with-env { DEMO: "low" } { $env.DEMO }
def greet [name: string, --loud(-l)] {
  if $loud { $"HELLO ($name | str uppercase)" } else { $"hello ($name)" }
}
greet world
greet world --loud
```

```nu
def ratio [a: int, b: int] {
  if $b == 0 {
    error make { msg: "division by zero", label: { text: "b is zero", span: (metadata $b).span } }
  }
  $a / $b
}
try { ratio 1 0 } catch { |e| $"caught: ($e.msg)" }
ratio 6 3
```

- `def --env` lets a definition mutate the caller's environment (`cd`, `$env`).
- `def --wrapped` collects unknown flags into the trailing rest parameter.
- `complete` captures an external's streams without failing the pipeline.

```nu
let r = (^sh -c 'echo hi; exit 3' | complete)
$r | select stdout exit_code
$nu.config-path
$nu.os-info.name
```

A nonzero external aborts a script or `nu -c`; capture it with `complete` (or
`do -i`) when you want to continue. At the interactive prompt,
`$env.LAST_EXIT_CODE` holds the previous status.

## Control flow

```nu
for x in 1..3 { print $"n=($x)" }
if (1 + 1) == 2 { "yes" } else { "no" }
match 3 {
  1 => "one"
  2 => "two"
  _ => "many"
}
```

Ranges are inclusive (`1..3`), exclusive with `1..<3`, and open-ended as
`3..` in subcommands like `str substring`.

## zsh to nushell

| zsh | nushell |
| --- | --- |
| `export FOO=bar` | `$env.FOO = "bar"` |
| `echo $(cmd)` | `(cmd)` or `$"(cmd)"` |
| `alias g=git` | `alias g = ^git` |
| `f() { ... }` | `def f [] { ... }` |
| `a && b` | `a; b` (both always run, no short-circuit) |
| `find . -name '*.rs'` | `glob "**/*.rs"` |
| `xargs -n1 cmd` | `each { \|x\| ^cmd $x }` |
| `$VAR` | `$env.VAR` (`$var` is for `let`/params) |
| `[[ -f x ]]` | `('x' \| path type) == 'file'` |
| `source f` | `source f.nu` |

## Gotchas

- No `&&` or `||` between commands. Use `;` (unconditional) or `if`.
- A failing external aborts the script. Wrap it in `complete` or `do -i` to
  inspect the code and keep going.
- No word splitting. A list expands only with the spread operator: `^cmd ...$args`.
- A string does not split into arguments. Use `split row " "` then spread.
- Redirects are `o>`, `e>`, `out+err>`, and `o+e>| cmd`.
- `=~` is regex match, `==` is equality, `in` is membership.
- Numbers carry units: `1mb`, `2sec`, `500ms`, so comparisons need no conversion.
- Config is split: `$nu.env-path` (`env.nu`), `$nu.config-path` (`config.nu`),
  and `$nu.loginshell-path` (`login.nu`).
- Set `$env.config.edit_mode = "vi"` in `config.nu` for vi bindings.

```nu
let o = ($nu.temp-dir | path join "nu-o.txt")
let e = ($nu.temp-dir | path join "nu-e.txt")
^sh -c 'echo out; echo err >&2' o> $o e> $e
open $o | str trim
open $e | str trim
rm -f $o $e
```

## Developer workflows

```nu
help commands | where name =~ "json" | select name | first 5
ps | sort-by mem --reverse | first 5 | select pid name mem
sys mem
glob "**/*.nix" | each { |f| { file: $f, lines: (open $f | lines | length) } } | sort-by lines --reverse | first 5
glob "**/*.nix" | par-each { |f| { file: $f, bytes: (ls $f | get 0.size) } } | sort-by bytes --reverse | first 5
```

HTTP APIs come back parsed, so reach for a field immediately:

```nu
http get https://api.github.com/repos/nushell/nushell | select stargazers_count default_branch
```

## Write a wrapper with a schema

Shape a verbose or text-only tool into records once, then use columns normally.

```nu
def --wrapped gst [...args: string] {
  ^git status --porcelain ...$args
  | lines
  | where { |l| ($l | str length) > 2 }
  | each { |l|
      {
        status: ($l | str substring 0..1 | str trim)
        path: ($l | str substring 3..)
      }
    }
}
gst
```

`gst -uall` passes `-uall` through `--wrapped` to the external. From here
`gst | where status == "??" | get path` lists untracked files.
