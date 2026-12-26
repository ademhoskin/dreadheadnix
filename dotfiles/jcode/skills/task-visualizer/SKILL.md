---
name: task-visualizer
description: Use when asked to visualize or explain a programming task, plan, or issue before implementing.
version: 2
created: '2026-12-26'
updated: '2026-12-26'
---

# Task visualizer

Turn a task into a briefing showing, before code exists, the goal
in code terms, where to think, and how the pieces fit.

## When to Use

- Before implementing or reviewing a task, to brief the operator or a fresh
  worker.
- Input is a brief, issue, jcode todo lane, or design doc.

Not for: final design docs or arguing a decision (`write-design-docs`), task
tracking (use the todo lane), or postmortems.

## Input

Read the task and its code first. Cite real paths, symbols, line
ranges; never invent APIs, types, or files. If a symbol is missing, say so
as unknown.

## Output Shape

When SilverBullet MCP tools exist, write page `Task/<slug>` plus diagrams
`diagrams/<slug>-*.svg` with MCP `write`. It creates files and refuses to
overwrite one without its revision (the error explains recovery); adjust
existing ones with `edit` or a re-read revision. `read` gives SVG as a generic
binary document, not an image with bytes, so `edit` is the practical revision
path. Otherwise write `Task.md` plus `diagrams/` beside the task.

Sections, in order:

1. **Goal in code terms** - inputs/outputs, files, types, functions,
   invariants, current versus target.
2. **Where to think** - decision points, options, recommendation, unknowns
   naming their decider, checklist edge cases.
3. **Code map** - short fenced blocks with language tags, symbols, file:line
   ranges.
4. **Diagram(s)** - SVG per `write-design-docs` "Diagrams as SVG"; do not
   restate its rules.
5. **Next steps / gates** - ordered actions and the check proving each.

## Syntax Highlighting

SilverBullet highlights fenced blocks by language tag (`rust`, `nix`, `cpp`,
`lua`, `bash`, ...). Keep excerpts short: before/after, call chain, or type
signature, not walls. Every excerpt must exist at the cited path.

## Diagrams

Follow `write-design-docs` standalone SVG rules. Embed with
`![[<slug>-flow.svg]]` or `![[<slug>-flow.svg|70%]]`; no mermaid (no plug
installed). Earn a place with: call or data flow, current versus target
architecture, state machine, dependency DAG. Verify XML and light/dark
render.

## Where to Think Checklist

Each item says why it matters here, or is dropped:

- Invariants that must hold, and what enforces them.
- Ownership, lifetimes, or error paths.
- Concurrency and ordering.
- Boundary inputs: empty, one, max, invalid.
- Failure modes and what the caller sees.
- Performance gates, if any; a number or "unverified".
- Explicitly out of scope.

## Keep It Visual-Friendly

Prefer short prose, a table, one diagram per idea. Do not restate the task;
the briefing adds the code-level view it lacks.

## Verification

- A reader can state the goal, files, and top open decisions after one pass.
- Every code excerpt exists at the cited path; no invented symbols.
- Every diagram is well-formed, rendered, and readable in light and dark. MCP
  `screenshot` needs the space's runtime API; if off or unavailable, open the
  page in a browser, otherwise say the render was unverified.
