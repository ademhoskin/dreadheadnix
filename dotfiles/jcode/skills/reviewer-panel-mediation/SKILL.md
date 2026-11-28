---
name: reviewer-panel-mediation
description: Use when a batch needs independent reviewers plus one mediator to verify and rank findings.
version: 1
created: '2026-10-26'
updated: '2026-10-26'
---
## When to Use
Use when a batch of work is claimed complete and needs independent scrutiny, when the owner asks for many reviewers at once, or when a single reviewer is not enough because the risk is spread across subsystems (memory ordering, bounds, encoding, ownership, docs).

The pattern is: several read-only reviewers in disjoint scopes, one central mediator that verifies and ranks, then one writer. It exists to stop three failure modes in parallel review: invented findings, conflicting fixes, and reviewers patching each other's work.

Do not use it for a single-file change, for a quick second opinion (one reviewer suffices), or when no gate exists to close findings against -- without a gate the panel cannot verify anything, and the review becomes prose.

## Procedure
1. Write the mission in one paragraph: what is being reviewed, which revision, and what a blocking finding is. Split the codebase into disjoint scopes so no two reviewers read the same files -- for a systems library: ownership and lifetime; arithmetic and encoding; concurrency and memory model; API, docs, tests and gates.
2. Spawn the reviewers in parallel with jcode swarm (`{"action":"spawn","label":"review-<scope>","prompt":"..."}`), read-only, one per scope. Give each: the repository path, the exact files or headers in scope, the build/gate commands, the house rules file (AGENTS.md), and the evidence bar. State "read-only: do not edit, do not commit"; jcode is not a sandbox.
3. State the evidence bar explicitly. Every finding carries: severity (P1 blocks, P2 should fix, P3 preference), file:line, the claim, and one of (a) a command and its output, (b) a compiler or disassembly result, (c) a test that exists and does not catch the defect, named. Findings that are only prose are rejected by the mediator.
4. Require the positive half too: each reviewer names what it verified as correct, with the reasoning or command, so the panel produces a record of what was checked rather than only complaints.
5. Collect all reports, then run a single central mediator, read-only. The mediator: deduplicates by root cause, re-runs or re-reads the evidence for each finding, downgrades or rejects what does not reproduce, resolves contradictions between reviewers, merges overlapping findings, and emits one ranked ledger with a disposition per item (accept, reject with reason, needs owner decision).
6. Send the accepted ledger to exactly one writer. The writer fixes in the order the mediator ranked, one change at a time, and after each change re-runs that finding's own evidence command plus the project gate. The writer does not re-rank or add findings.
7. Have the mediator re-verify: for each accepted finding, confirm the evidence command now passes and the gate is green. A finding is closed by its evidence, not by a diff.
8. Record the ledger: accepted and rejected findings with reasons, and any decision that changes a recorded design decision goes into the decision register in the same change. Then remove scratch artifacts and report what remains open.

## Pitfalls
- Parallel reviewers that also edit produce patchwork: two fixes for one finding, or fixes that conflict silently. Reviewers are read-only; exactly one writer applies accepted findings, after mediation.
- A finding without evidence is an opinion. Require file:line plus either a command that was run (with its output), a compile/asm result, or a test that would fail on the defect. Unproven findings are dropped, not softened into "consider".
- Reviewers invent findings to look useful. Require each to also state what it verified as correct, and have the mediator spot-check a correct claim -- a reviewer that cannot name anything correct is not reading carefully.
- A reviewer can be confidently wrong (a plausible claim about the compiler, the standard, or the hardware that was never executed). The mediator must reproduce the claim before accepting it, and record the contradiction when it does not reproduce.
- The mediator must not become a second writer. It validates and ranks; the writer implements. If the mediator edits, there is no independent check on what changed.
- Fixing before deduplication is patchwork: the same root cause appears as three findings and gets three conflicting fixes. Deduplicate and rank first, then write once.
- Do not accept a style preference as a defect. Separate defects, claim-versus-gate gaps, and preferences; only the first two block, and preferences need a decision from the owner.
- Do not trust a fix because the diff looks right. Re-run the finding's own evidence command after the fix; a fix without its evidence re-run is unverified.
- Do not let the panel drift outside its scope split. Overlapping scopes produce duplicate findings and wasted review budget; disjoint scopes with a mediation pass find more.

## Verification
1. Every accepted finding has a file:line, a severity, and an evidence command that the mediator re-ran.
2. Exactly one writer touched the tree after mediation; reviewers left no edits.
3. For each accepted finding, its evidence command fails before the fix and passes after it.
4. The project gate is green after the writer's changes, not just the individual fixes.
5. The ledger records rejected findings with reasons, including any reviewer claim that did not reproduce.