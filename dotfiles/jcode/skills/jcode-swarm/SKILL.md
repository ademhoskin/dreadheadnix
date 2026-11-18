---
name: jcode-swarm
description: 'Use when delegating to jcode swarm: spawn, await, message, stop, review fanout, worktrees.'
version: 1
created: '2026-11-17'
updated: '2026-11-17'
---
# Jcode swarm

Jcode has one delegation tool: `swarm`. There is no `subagent` tool, no workflow
script language, and no agent registry file. The parent works directly by
default. Delegate only when the operator asked for it, directly or through
project instructions — task size alone is not authorization.

This skill is the launch layer. The management protocol (splitting, handoff
contract, verification, escalation, isolation) is `supervisor-worker`.

## Shape of the tool

All actions take `action`; the common fields are `label`, `prompt`,
`working_dir`, `phase`, `spawn_mode`, `to_session`, `message`, `session_ids`,
`mode`, `timeout_minutes`, `force`, and `model`.

```json
{"action":"spawn","label":"fix-parser","prompt":"..."}
```

`label` is required and names the todo lane; the server creates and owns that
lane. `prompt` is extra context, not a task dump. Fan out by spawning each lane,
retaining the returned session ids, then waiting:

```json
{"action":"spawn","label":"review-ownership","prompt":"Read-only. ..."}
{"action":"spawn","label":"review-encoding","prompt":"Read-only. ..."}
{"action":"await_members","session_ids":["<id1>","<id2>"],"mode":"all"}
```

These are tool-call arguments, not a separate scripting API. Do not invent
`subagent(...)`, `runs.all`, `outputSchema`, or workflow blocks in this harness.

## Actions

| Action | Use |
| --- | --- |
| `spawn` | Create a worker for one todo lane. Requires `label`; `prompt` is optional context. |
| `list` | Current swarm members and their status. |
| `status` | Detailed status for one member or the swarm. |
| `summary` | Bounded summary of member activity. |
| `await_members` | Block until listed members reach the target statuses; returns an ID usable in `todo.waiting_on`. |
| `message` | Send to `to_session`, a channel, or the spawned subtree; `delivery` is `notify`, `interrupt`, or `wake`. |
| `stop` | Stop an owned member. `force` is only for sessions outside your subtree. |
| `resume` | Continue a completed or paused worker. |
| `retry` | Re-run a failed worker. |
| `list_models` | Show the spawn-default model and allowed routes. |
| `list_swarms` | List swarms; use `to_swarm` for a cross-swarm DM. |

Plan and task-graph actions still execute for old transcripts but are not
advertised. Worker-owned todo lanes are the current model: the spawn `label`
names the lane, and the server dispatches it. Do not use the shared plan unless
the operator explicitly asks for it.

## Spawn contract

Before spawning, the parent writes the brief and keeps the judgment:

1. **Objective** — one sentence.
2. **Acceptance** — a checkable command and its success output, not adjectives.
3. **Scope** — files the worker may touch and files it must not.
4. **Ambiguity rule** — stop and ask rather than guess; name the decisions that
   are the parent's.
5. **Report** — files changed, commands run with output, anything skipped, open
   questions.

Give the lane one bounded task. Use `working_dir` only when isolation is real;
jcode does not create worktrees for you. One writer per working tree. Parallel
writers get separate checkouts or worktrees and the parent merges.

Spawn modes (`visible`, `headless`, `inline`, `auto`) are configured by the
user. Omit `spawn_mode` unless the operator asked for a specific one. Model
overrides are allowed only when the operator opted in and the model is on the
allowlist; omit `model` otherwise.

## Roles

- **Coordinator / parent** — spec, acceptance, merge, user communication. Never
  delegates its own judgment.
- **Worker** — one bounded task, code and evidence.
- **Reviewer / scout / oracle** — read-only. Say "read-only, do not edit, do not
  commit" in the prompt; jcode permissions are not a sandbox and a worker can
  still write unless told not to.

Only the root session may spawn. Workers cannot spawn children. You may stop
any session in your own subtree; stopping a user-created peer requires `force`.

## Verification

- **The gate decides, not the report.** The server forwards a bounded tail of a
  finished worker's output to its owner, but that is still a claim. Re-run the
  proof command in the parent.
- Check `list`/`status` before assuming a worker is still alive.
- Diff the file list before reading the diff: anything outside scope is a
  finding regardless of quality.
- Reject a fix that weakens the test; the parent owns test intent.
- A reviewer that cannot name what it verified as correct is not a review.

## When not to use it

- Design decisions, API shape, naming that outlives the task.
- Sequential work: one worker or the parent does it.
- A task you can finish in a couple of tool calls.
- "Fix the tests" without a spec: that is a task list, not a task.
- Unrequested fanout. Parallel agents multiply context cost, not just wall-clock
  savings.

## Pitfalls

- Spawning without a `label` fails; the label is the lane, not a cosmetic name.
- Repeating the lane task in both the label and the prompt is redundant. Put the
  task in the lane (label/metadata) and only extra context in `prompt`.
- `await_members` without retaining the session ids leaves you unable to collect
  or stop the workers.
- `stop` on a worker outside your subtree fails unless `force` is set; do not
  reach for `force` to clean up peers you did not create.
- A headless worker cannot ask the operator a question. If a decision is still
  open, settle it before spawning, or the worker will guess.
- Do not use swarm as a way to avoid writing the plan. The decomposition is the
  parent's work.
