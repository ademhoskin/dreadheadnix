---
name: council-mode
description: Use when asked for council mode, advisors, debate, cross-exam, or /council.
---

# Council Mode

Council mode is parent-supervised advice for a material decision with real
tradeoffs. It is not free-form agent chat, implementation work, a transcript
dump, mutation authority, or a council UI.

The parent selects the roster, writes each advisor's stance, relays only curated
claims, decides validity, and writes the memo. Advisors are read-only and do not
see peer transcripts by default.

Read `references/pass-contracts.md` before launching the first pass.

## Roster

Jcode has no `council-*` agent profiles. You create the roster by spawning
workers with jcode swarm and putting the stance in the prompt:

```json
{"action":"spawn","label":"council-skeptic","prompt":"<brief + stance + pass contract>"}
```

Pick 2-3 advisors, never more than four. Choose stances that can actually
disagree on this decision — for example: cost/operations, correctness/security,
maintenance/simplicity, or the affected user's workflow. A roster of three
advisors with the same stance is one advisor with three invoices.

If a spawn fails or an advisor returns unusable output, run one fresh worker
with the same label suffix `-fallback` and the same prompt plus its previous
report. Label it a fresh-context fallback, not a cross-exam. If fewer than two
usable advisors remain, fall back to a normal one-oracle consultation and say
"degraded mode" in the memo.

Capture every returned session id; without it you cannot await, message, or stop
the advisor.

## Passes

Pass 1 is independent reports. Pass 2 is one cross-exam. Run Pass 3 only when
the operator asked for three passes and a material dispute can still be settled
by evidence. Never run an unbounded loop.

## Protocol

1. Write the council brief: question, scope, non-goals, evidence targets,
   roster with a stance per advisor, and the pass cap.
2. Tell the user the roster and pass cap before spending tokens.
3. Spawn every Pass 1 advisor, one worker per stance. Each prompt contains:
   the brief, the advisor's stance, the read-only rule, the Pass 1 report shape
   from `references/pass-contracts.md`, the word cap, and "do not spawn
   children; do not read peer reports."
4. Await all Pass 1 workers:
   `{"action":"await_members","session_ids":["<id1>","<id2>"],"mode":"all"}`.
   The server forwards each finished worker's output to you.
5. Return one aggregate receipt to the user: completed count, agreement count,
   dispute count, and whether Pass 2 is warranted.
6. Synthesize the claim matrix in the parent: agreements, disputed claims,
   missing proof, owner decisions, and at most five material relay claims per
   advisor. Do not paste full transcripts.
7. For Pass 2, tell the user which claims are relayed and why they matter. Send
   each advisor a curated challenge packet:
   `{"action":"message","to_session":"<id>","message":"<packet>","delivery":"wake"}`.
   Then await the same session ids again. If an advisor cannot continue, spawn a
   fresh fallback with its Pass 1 report and the packet.
8. Stop at convergence, the pass cap, a failed fallback, or user interruption.
   Stop the advisors with `{"action":"stop","session_ids":[...]}`. The parent
   writes the final memo.

Do not set `model` overrides, worktrees, or tool budgets on advisors unless the
operator explicitly asked. Bound the work through the roster, the pass cap, and
the report length.

## Memo

Converged means no disputed claim remains that both affects the recommendation
and can plausibly be settled by advisor evidence. Put unresolved disputes in
owner decisions. Do not add a round for polish or symmetry.

The memo states:

- question and scope
- recommendation and rationale
- accepted and rejected feedback with reasons
- owner decisions
- evidence and session ids
- confidence and what would change the decision
- roster, passes, fallbacks, and any degraded-mode note

Identify advisors by stance/label. The parent writes the memo; a writer is only
spawned after the memo and only when the user asks for implementation.

## Pitfalls

- Advisors are workers, not a panel of clones. If they cannot disagree, the
  council is theater.
- A worker can edit unless told not to. Put "read-only: do not edit, do not
  commit, do not spawn" in every advisor prompt.
- Do not relay a claim you have not checked against the evidence the advisor
  cited. The parent is the mediator, not a stenographer.
- Do not ask an advisor to review its own recommendation in Pass 2 without the
  challenge packet; that is a second monologue, not a cross-exam.
- Do not let the pass count float. Two passes is the default; three only on
  request or when a specific dispute needs a third data point.
- Do not summarize a disagreement into false consensus. If the evidence does
  not settle it, it is an owner decision.
- Jcode is not a sandbox. Read-only is an instruction, and the parent still
  verifies that no advisor wrote.

## Verification

1. Every advisor has a session id, a pass number, and a status.
2. Pass 1 reports are independent: no advisor saw a peer report.
3. Every material claim in the memo has a source or is marked unverified.
4. Disputes that remain are listed as owner decisions, not averaged away.
5. Advisors are stopped when the council ends; no orphaned workers.
6. The memo names roster, passes, fallbacks, and confidence.
