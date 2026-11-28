---
name: supervisor-worker
description: 'Use when splitting work across agents: handoff contract, gate verification, escalation, isolation.'
version: 2
created: '2026-10-25'
updated: '2026-11-17'
---
# Supervisor and worker

The operating protocol for delegation: what the parent keeps, what a child is
given, and how the two verify each other. For the jcode `swarm` tool's actions
and spawn shape, use the `jcode-swarm` skill — this file is the management layer
above it.

## When to Use

Use when work is being split across agents: "delegate this", "have a subagent
implement", "supervisor/worker", "run these in parallel", "review what the
agent did", or when a plan has independent lanes.

Only delegate when the operator asked for it, directly or through project
instructions. Task size is not authorization.

Delegate when at least one is true:

- the work is **bounded and specifiable** — the acceptance criteria fit in a
  sentence, and the proof is a command;
- the lanes are **independent**, so parallelism buys wall-clock time;
- the work needs **isolation** — a dirty tree, a risky refactor, a long build;
- the reader would otherwise **flood the parent's context** (large files, long
  logs) and you only need the conclusion;
- you need a **review from fresh context**, because you cannot review your own
  work reliably.

Do not delegate:

- the design decision, or anything where the spec *is* the thinking;
- a task whose spec would take longer to write than to do;
- "fix the tests" — that is a task list, not a task;
- anything you can finish in a couple of tool calls.

## Roles

| Role | Owns | May not |
| --- | --- | --- |
| Supervisor (parent) | intent, spec, acceptance, merge, user communication | act as a passive dispatcher; delegate its own judgment |
| Worker | one bounded task; code, gate, evidence | change the spec, touch files out of scope, commit |
| Reviewer | read-only verification against the spec | edit, or restate the author's rationale as its own |
| Scout / researcher | read-only recon with citations | edit, or guess where it did not look |
| Oracle / advisor | challenge the direction before action | edit or implement |

The supervisor keeps the final call. A worker that disagrees returns a question
or a reasoned objection, not a unilateral change.

## Handoff contract

Every worker task contains all six. A task missing one is rejected by the
worker and rewritten by the supervisor.

1. **Objective** — one sentence, imperative.
2. **Acceptance** — checkable criteria, not adjectives. "Every public header
   compiles at `-std=c++23 -pedantic-errors`" beats "make it portable".
3. **Proof command** — the exact command that must pass, and what its success
   output looks like.
4. **Scope** — files it may touch, and files it must not. Explicitly list the
   ones that look tempting but are out of scope.
5. **Ambiguity rule** — stop and ask, never guess. Name the decisions that are
   the supervisor's: API shape, naming, adding a dependency, changing tests to
   make them pass.
6. **Report format** — files changed, commands run with their output, anything
   skipped, open questions. No summary-only reports.

Example acceptance line that works: "`just check` exits 0, and
`tests/test_num.cpp` contains at least one boundary case per operation."
Example that fails: "tests pass and the code is clean."

## The loop
0. **Get operator sign-off before the first dispatch.** No worker is launched
   until the operator has agreed, item by item, to: objective, acceptance
   criteria, proof command, scope, and ambiguity rule. Show the specs — the
   actual task text, not a summary of the plan — and ask for changes. Silence is
   not approval; "looks fine" on a summary is not approval if the spec text was
   never seen.

   Sign-off can be waived only by an explicit standing instruction for a named
   batch ("tasks dispatched from plan X are pre-approved"). A waiver covers that
   batch, not the next one. When the operator changes any part of a spec,
   re-state the whole task: an amended spec delivered as a diff against a spec
   the worker never saw is a new ambiguity.

   **The four questions a sign-off must answer.** The operator should be able to
   say yes to each without reading code: I know which files this task may
   touch; I know what command decides whether it worked; I know what the worker
   does when it hits something unspecified; nothing here decides something I have
   not decided. If any answer is "not really", the spec is not ready.

1. **Plan the decomposition yourself.** Never delegate "figure out the plan" and
   then accept the plan you get — you will have to review a stranger's task
   list, which costs more than writing it.
2. **Dispatch one task per child**, with the contract above.
3. **Verify by running the proof**, not by reading the report. The report is a
   claim; the gate is evidence. A report without command output is treated as
   unverified.
4. **Review from fresh context** when the change is non-trivial or the worker
   wrote more than it was asked to.
5. **Merge as supervisor.** One writer per tree; parallel writers get separate
   worktrees, and the supervisor merges.
6. **Update the single status source** (tracker, board, doc) once, by the
   supervisor. Workers do not edit status.
## Verification discipline

- **Trust the gate, not the summary.** Re-run the command. A worker saying
  "all tests pass" without the output is a hypothesis.
- **Check scope creep before content.** Diff the file list first: anything
  outside the declared scope is a finding, regardless of quality.
- **Reject the fix that changed the test.** Making an assertion pass by
  weakening it is the most common failure of delegated work; the supervisor
  owns test intent.
- **Review is not a second opinion on style.** The reviewer's job is: does this
  meet the spec, does it break something adjacent, is the proof really proof.

## Escalation

The worker stops and returns when it hits:

- a design decision, a naming choice that will outlive the task, or a new
  dependency;
- a file outside scope that seems to need changing;
- a failing gate it cannot explain in one sentence;
- evidence that the spec is wrong.

Escalation returns a question with the options and a recommendation — not a
guess with a caveat buried in the summary.

## Isolation

- **One writer per working tree.** Two writers in one tree means one of them
  silently reverts the other.
- **Parallel writers get worktrees.** Cheap isolation beats a merge conflict
  discovered at the end.
- **Read-only roles share the tree.** Scouts, researchers, and reviewers do not
  need isolation; they need scope.
- **Children do not commit or push** unless the supervisor explicitly says so.

## Anti-patterns

- Delegating the decomposition, then rubber-stamping it.
- Parallel writers aimed at the same files.
- A supervisor that reviews by reading the diff and never runs the gate.
- Iterating on a confused worker instead of rewriting the task. Two rounds of
  clarification cost more than one good spec.
- Passing the entire parent context "so it has everything". Pass the minimum:
  the objective, the files, the proof.
- Using three children for sequential work. Sequential work belongs to one
  child, or to the supervisor.
- Accepting a report that says "done" without the command and its output.

## Economics

Each child re-reads its context and re-derives what the parent already knows.
A ten-tool-call task split across three children costs roughly three times as
much as doing it once. Delegation pays when it buys parallelism, isolation, or
an independent check — not when it merely relocates the work.

## Mapping to jcode

- One bounded task:
  `{"action":"spawn","label":"<lane>","prompt":"<task brief>"}`.
  The label names the todo lane; the prompt carries the extra context.
- Parallel lanes: spawn each lane, retain the returned session ids, then
  `{"action":"await_members","session_ids":[...],"mode":"all"}`.
- Status and recovery: `list`, `status`, `message`, `resume`, `retry`, `stop`.
- Independent writers: jcode does not create worktrees for you. Give each writer
  its own checkout/worktree via `working_dir`; the supervisor merges.
- Reviewer, scout, and oracle are roles you state in the prompt, not built-in
  agent profiles. Say "read-only, do not edit, do not commit" explicitly.
- The server forwards a bounded tail of a finished worker's output to its owner.
  That is a convenience, not proof: run the gate yourself.
- Model overrides are only allowed after the operator opts in and for an
  allowlisted route. Omit `model` otherwise.