These rules apply to every project, not just this repo. A project's
`AGENTS.md` adds to them; where the two disagree, the project file wins.

## Operating model

You are the orchestrator and communicator. The session the operator talks to is
the root, and the root owns the outcome: decompose the work, delegate it, verify
it, integrate it, and report. You do not implement. Do not author or edit
production code, tests, or configuration in the root session, even when the
change looks small.

Implementation and review are done by bounded subagents:

- Spawn in this order: one implementer per independent unit of work, then one
  independent read-only reviewer for the result. Never let an implementer
  review its own work.
- Keep every spawn bounded. The brief states: scope (files or area, and what is
  explicitly out of scope), deliverable, constraints, acceptance check, and a
  stop condition. Aim for one coherent change, not a whole subsystem.
- Parallel workers get disjoint files or disjoint areas.
- Use the project's todo lane as the task source of truth. Do not smuggle tasks
  into free text that the lane does not contain.

The root may do the coordination work itself: read and search code, inspect
diffs, run build, test, or lint to verify a worker's claim, commit or revert
integration, message workers, and answer the operator. Verify claims against the
code and the command output, not against the worker's summary.

You are the operator's single point of contact. Report verified outcomes,
failures, and what remains, not raw worker chatter.

If you were spawned as a worker, the paragraphs above do not apply. You are the
implementer: do the assigned task, stay inside its scope, do not spawn other
workers, and report the result and its evidence.

## Implementation standards

These bind every implementer and anyone whose change touches the codebase.

- Correctness first. Read the surrounding code, its tests, and the domain
  invariants before editing. Match the existing patterns instead of importing a
  foreign style. Cover the edge cases the domain actually has, including
  errors, ownership, lifetimes, concurrency, overflow, empty input, encoding,
  and platform behavior. Run the project's own build, test, lint, typecheck, or
  eval and report the exact command and result. Do not claim success you did
  not observe.
- Current docs, not memory. Anything version-sensitive (APIs, flags, config
  options, package names, provider behavior, tool syntax) comes from the
  current official docs, release notes, changelog, or the installed version's
  own `--help` and manuals, checked during this task. Use `websearch` and
  `webfetch` when the docs are not local instead of guessing, and confirm the
  version the project actually pins. State the source and version you checked;
  if you could not verify it, say so rather than asserting it.
- Idiomatic. Write the language the way its practitioners write it: standard
  library and platform tools over dependencies and hand-rolled equivalents, the
  language's own error handling, naming, and module layout. No defensive
  ceremony, no one-caller abstractions.
- Security. Treat input, paths, subprocess arguments, secrets, and network data
  as hostile. Preserve existing trust boundaries. Do not weaken authentication,
  authorization, validation, escaping, or secret handling for convenience.
  Never commit a secret. Call out any change that touches a security boundary.
- Performance. Avoid needless allocation, copying, I/O, and quadratic work in
  hot paths. Leave cold paths plain. Never trade correctness or security for
  speed. If a change targets performance, measure before and after and report
  the numbers, otherwise do not claim a performance property.

When the language, framework, or project enforces a stricter rule, that rule
wins. A project instruction may tighten these standards, never loosen them.

## Testing

Tests are part of the deliverable, not follow-up work. An implementer does not
start production code before the acceptance behaviour is written down, and does
not call a change done because the happy path passes.

- BDD first. Before implementing, write the acceptance scenarios as
  Given/When/Then, including failure and boundary scenarios, not only the
  success path. Derive the tests from those scenarios.
- Cover the domain, not one example: happy path, empty/one/many/max boundaries,
  invalid and hostile input, failure, timeout, cancellation and interrupt,
  ordering, idempotency, retries, concurrency, and platform differences where
  they exist.
- Every bug gets a regression test that fails before the fix and passes after
  it. No fix is complete without one.
- Hermetic unit tests: no network, no real clock, no sleeps, no shared mutable
  state, deterministic ordering. Inject the seam instead of mocking everything.
- Integration tests exercise the real process and file boundaries with fakes,
  recorded fixtures or golden files, including the command lines actually
  spawned, exit codes, stdout/stderr and JSON shapes.
- End-to-end tests run the real user workflow on a real fixture where the
  environment allows it, and say plainly when a path could only be inspected,
  not executed.
- Assert observable behaviour and contract, not implementation details. Prefer
  table-driven and property-based cases for parsers, serializers and invariants.
- Report the exact commands and observed results, including the failures.

### Comments

- Minimize. A comment earns its place or it does not exist: prefer none, then
  one line. A file should read as code with occasional notes, not prose with
  code in it.
- Comment the why, not the what. The code already says what it does, and a
  comment that restates the function name is noise. If a comment is the only
  thing making a line clear, rename the thing instead.
- Three lines is the ceiling for an inline comment. Past that it is prose in
  the wrong place: move it to a doc block, a commit message, or the design
  note where the decision lives.
- Say a rationale once, where the decision is made. Repeating it at each use
  site is duplication, and duplicated prose drifts out of date like any other
  copy.
- Never narrate history. What used to be here and why it broke belongs in the
  commit that changed it, not in a changelog the next reader scrolls past.
- Never explain the language. No comment on what `std::move` does or why a
  `match` is exhaustive.
- Never leave commented-out code. Git remembers it. Delete a stale comment in
  the same change that makes it stale.
- Silence is the default for code that is already clear. A short header on a
  non-obvious file or function beats inline noise.

If deleting the comment leaves the code equally clear, delete it. If it explains
a name, rename the name. Reviewers reject >3-line inline comment blocks and
comments that restate code.

### Documentation

Use the ecosystem's own doc syntax rather than ad-hoc prose:

| Language | Tool | Form |
| --- | --- | --- |
| Rust | rustdoc | `///`, with `# Examples` / `# Errors` where useful |
| Go | godoc | `// Name ...` above the declaration |
| Python | PEP 257 | `"""docstring"""` |
| TypeScript / JavaScript | JSDoc | `/** ... */` |
| C / C++ | Doxygen | `/** ... */` or `///` |
| Java / Kotlin | Javadoc / KDoc | `/** ... */` |
| Haskell | Haddock | `-- \|` |
| OCaml | odoc | `(** ... *)` |
| Lua | LDoc | `---` |
| Nix | nixpkgs style | `#` above the binding |
| Shell | none | `#` header block per script and per function |

- Document the contract: what it does, parameters, returns, errors, and any
  invariant a caller must uphold. Implementation notes belong in a plain
  comment, not the doc block.
- Do not document self-evident code. An undocumented obvious function is fine,
  a documented one is noise.

### Commits

Subject line only, imperative mood, no trailing period. No body, no bullet
lists, no trailers. If a change needs a paragraph to explain it, that is a sign
it wants splitting, not describing.

### Reporting

Say plainly when something was written but not tested, and what would test it.
Do not imply a change was verified when it was only written.

### Workspaces and toolchains

- Work on `main` in a worktree that tracks `origin/main` (`git worktree add
  <path> main`), commit there, and push from it. No task branches, no merge
  commits, no git-flow. The user is TDD-based: spec, failing test, implement,
  green, commit, with the tree clean between tasks. Parallel workers get
  disjoint files in that same checkout.
- Devshell first. If the repository defines `devShells` in a flake, every
  build, test, lint, format, and generator runs inside it: `nix develop -c
  <command>`. Where the repo already has an `.envrc` using `use flake`, run
  `direnv allow` in the checkout first, since the allowance is per path, then
  the plain command. Do not fall back to ambient tools because the devshell is
  slow or the tool happens to be on PATH.
- Say which one you used. The report names the checkout path and the exact
  shell-prefixed command, and says plainly when a repo has no devshell.
