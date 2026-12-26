---
name: task-visualizer
description: Use when asked to visualize or explain a programming task, plan, or issue before implementing.
version: 1
created: '2026-12-26'
updated: '2026-12-26'
---

# Task visualizer

Turn a programming task into an at-a-glance briefing that shows, before code
is written, what the goal is in code terms, where the reader should think,
and how the pieces fit.

## When to Use

- Before implementing or reviewing a programming task, to brief the operator
  or a fresh worker.
- Input is a task brief, issue, jcode todo lane, or design doc.

Not for: final design docs or arguing a decision (`write-design-docs`), task
tracking (the todo lane is the tracker), or postmortems.

## Input

Read the task text and the code it touches before drawing conclusions. Cite
real paths, symbols, and line ranges from the files; never invent APIs,
types, or files. If a symbol cannot be found, say so as an unknown.

## Output Shape

When the SilverBullet MCP tools are available, write a page `Task/<slug>` and
the diagrams as `diagrams/<slug>-*.svg` with the MCP `write` tool. Otherwise
write `Task.md` plus `diagrams/` next to the task.

Sections, in order:

1. **Goal in code terms** - inputs and outputs, the files, types, and
   functions involved, invariants that must hold, current versus target.
2. **Where to think** - decision points with concrete options, a
   recommendation, and unknowns naming who or what decides. Include the
   invariants and edge cases that bite (see checklist).
3. **Code map** - short fenced code blocks with language tags, symbol
   names, and file paths with line ranges.
4. **Diagram(s)** - SVG per `write-design-docs` "Diagrams as SVG". Reuse
   those rules by reference; do not restate them.
5. **Next steps / gates** - ordered actions and the check that proves each.

## Syntax Highlighting

SilverBullet highlights fenced code blocks by their language tag: `rust`,
`nix`, `cpp`, `lua`, `bash`, and so on. Keep excerpts short and focused:
show the before/after, the call chain, or the type signature, not walls of
code. Every excerpt must exist at the cited path.

## Diagrams

Follow the standalone SVG rules in `write-design-docs`. Embed with
`![[<slug>-flow.svg]]` or `![[<slug>-flow.svg|70%]]`; no mermaid (no plug
installed). Diagrams that typically earn a place for a programming task:
call or data flow, current versus target architecture, state machine,
dependency DAG. Verify XML well-formed and check the render in light and dark.

## Where to Think Checklist

Each item says why it matters in this code, or is dropped:

- Invariants that must hold, and what enforces them.
- Ownership, lifetimes, or error paths.
- Concurrency and ordering.
- Boundary inputs: empty, one, max, invalid.
- Failure modes and what the caller sees.
- Performance gates, if any; a number or "unverified".
- Explicitly out of scope.

## Keep It Visual-Friendly

Prefer short prose plus a table plus one diagram per idea. Do not restate
the task verbatim; the briefing adds the code-level view the task lacks.

## Verification

- A reader can state the goal, the files involved, and the top open decisions
  after one pass.
- Every code excerpt exists at the cited path; no invented symbols.
- Every diagram is well-formed, rendered, and readable in light and dark.
