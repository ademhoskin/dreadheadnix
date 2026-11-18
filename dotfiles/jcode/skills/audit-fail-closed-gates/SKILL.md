---
name: audit-fail-closed-gates
description: 'Use when auditing a blocking gate for fail-open paths: pre-commit, CI check, permission gate, review bot.'
version: 2
created: '2026-11-08'
updated: '2026-11-08'
---
## When to Use
Use when reviewing or writing any artifact whose purpose is to BLOCK (pre-commit/pre-push hook, CI required check, permission gate, approval bot, denylist). Not for ordinary feature review: the failure mode here is unique — a gate that allows everything still looks like it works, so exit codes and green tests are not evidence.

## Procedure
1. Enumerate every path that exits 0 (or reports success) and justify each one. Anything that reaches success without the check having run is a defect, no matter how it got there: `|| exit 0`, an unset variable, a lookup that failed, a skipped branch, an empty list interpreted as 'nothing to complain about'.
2. Treat aggregator output as attacker-adjacent: if a second stage (mediator, summariser, triage model) can copy, merge, drop, or rewrite the first stage's findings, require exact-match proof against the original and fail closed on mismatch. Dedup keys built from mutable fields (title+file) let an edited copy shadow the verified original.
3. Never cache a partial run. If any worker failed, timed out, or returned malformed output, the result is uncacheable and must fail closed; otherwise a 1-of-N run replays forever as a full pass.
4. Reproduce each reported finding yourself before accepting it. Run the minimal repro (temp repo, fake binary, crafted payload) and record the observed exit code. Reviewers do fabricate, and a fix built on an invented finding corrupts the gate.
5. Fix only fail-opens when time is bounded; list report-only defects separately and say they are unshipped. Re-review after fixing: shims, exit-code plumbing, and cache layers are where fixes introduce new allow paths.
6. For every defect, add a regression test that asserts the REASON text, not just the exit code, and that distinguishes 'blocked by the check' from 'failed closed because the check could not run'.
7. Verify end-to-end once with the real dependency (real model, real binary), not only stubs: stub suites prove the harness, never the integration. Record the real latency, because a gate on every commit is a tax the user feels.

## Pitfalls
- `cmd=$(subst) || exit 0` on a lookup failure: the gate exits successfully before checking anything. Fail closed with a message instead; only explicit user intent (env var, --no-verify) may allow.
- Shell guards that treat 'cannot determine X' as 'nothing to check'. Distinguish 'not a repository' from 'git broke'.
- Caching keyed on content that is not the reviewed content (tree sha without HEAD, without the patch, without the reviewer binary hash) replays verdicts for different input.
- Report-only fields that the exit code never reads: a verdict of 'fail' that computed no blocking finding exits 0. Assert protocol consistency, not just finding severity.
- Diff/patch generation without `--no-ext-diff --no-textconv --no-color`: the reviewed bytes come from a user-configured external program.
- Prompts or payloads above ~128 KiB per argv string die with E2BIG; pass large payloads on stdin rather than lowering the size cap that keeps reviews honest.
- Snapshots: `git archive` omits `export-ignore` paths and `tar -x` recreates symlinks, so a 'snapshot' can both miss files and point at host files. Materialise with a temp index + `checkout-index`, then stub external symlinks.
- In linked worktrees, `git rev-parse --absolute-git-dir` is not where hooks live; use `git rev-parse --git-path hooks/<name>`.
- When a hook is installed via core.hooksPath it shadows every repo's own hook; chain to the repo hook explicitly or silently disable people's tooling.
- Sandboxing the reviewer by binding credentials alone breaks the model call: the CLI also resolves provider/model from its settings and model store, so a partial config dir returns 401 while every stub test stays green. Copy the whole resolved config, and run ONE real call after any confinement change — stubs cannot catch this.
- A strict schema with additionalProperties:false plus 'any failed reviewer fails the panel' turns one model emitting a stray field into a commit outage. Drop unknown finding-level keys with a warning; keep required fields, types and enums strict.
## Verification
1. Reproduce each fail-open with a concrete command and record exit 0 where exit 1 was required; re-run the same command after the fix.
2. Every regression test asserts both exit code and reason text.
3. One real end-to-end run with the production dependency succeeds or blocks for the stated reason.
4. State the measured latency of the gate on the common path and the cache-hit path.
5. List the intentional bypasses explicitly (they exist) and confirm they are printed when the gate blocks.