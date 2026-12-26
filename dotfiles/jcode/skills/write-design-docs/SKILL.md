---
name: write-design-docs
description: Use when writing or reviewing a design doc, RFC, six-pager, or PR/FAQ, including its diagrams.
version: 4
created: '2026-10-25'
updated: '2026-12-26'
---
# Writing design docs

Two sources shape this skill: Eric Clemmons, *Write Design Docs Like Amazon*
(https://ericclemmons.com/blog/write-design-docs-like-amazon/), which adapts
Amazon's six-pager and PR/FAQ discipline, and Grant Slatton, *How to design
document* (https://grantslatton.com/how-to-design-document), which insists the
document *is* the design work, written for a reviewer rather than for the
author.

Both converge on the same shape: **problem, goals and non-goals, design as
prose, alternatives, risks, open questions, detail in appendices.**

## When to Use

Use when a decision needs to be argued to reviewers before code exists, or when
an existing design doc has drifted into a task list, a spec dump, or bullet
soup.

Not for: implementation plans with no open decisions (write a task list), API
reference documentation (write doc comments), or postmortems (different shape:
timeline, then causes).

## Procedure

1. Write the doc before the code. The doc is the design; code written first
   turns the doc into archaeology. If code exists, the doc must say what was
   built, what was rejected, and what is still undecided.
2. Name the reader and the decision. One sentence at the top: who approves
   this, and what they are approving. A doc with no decision has no reviewer.
3. Open with the problem in prose, one to two paragraphs, without naming the
   solution. If the problem paragraph could describe any project, it is not the
   problem.
4. State goals as checkable claims, and non-goals as the boundary that makes
   the thing finishable. A non-goal nobody would propose is noise.
5. Write the design as narrative. Full sentences, terms defined on first use,
   one diagram only if structure, flow, or state is the argument (see Diagrams
   as SVG). Prose exposes gaps that bullets hide.
6. List alternatives actually considered, at least three, including doing
   nothing. For each: what it is, why it was rejected, and what evidence would
   revive it.
7. Separate risks from open questions. Every open question names who decides
   and what it blocks. Every risk names the mitigation or the measurement that
   would detect it.
8. Attach a number or a gate to every performance or safety claim. If it cannot
   be measured, write "unverified" and say what would verify it.
9. Move inventories, API listings, tables, and derivations to appendices. The
   body stays readable in one sitting; detail is for the reader who returns.
10. Review silently, then discuss. Record the decision, the dissent, and the
    date. Update the doc when the design changes, or mark it superseded; never
    leave two live versions.
11. Trim the body last. If the body is long, the design is not decided — move
    detail to an appendix rather than deleting the thinking.

## Diagrams as SVG

A diagram earns its place only when structure, flow, or state is the argument,
replacing prose the reviewer would otherwise reconstruct. No decorative
diagrams, and none that merely restate bullets or a short sentence.

Author a standalone, self-contained SVG:

- A `viewBox`; no scripts, no external fonts, images, or CSS fetches.
- A generic font stack (`system-ui, sans-serif`). An `<img>` cannot inherit
  the page theme, so pick a palette readable in both light and dark.
- Text as `<text>`, sized to fit inside its shape; an overflowing label is a
  bug.
- `role="img"` with `<title>` and `<desc>`.
- Keep the source editable rather than rasterizing it.

Place it in a SilverBullet page:

- Save it next to the page or under `diagrams/` with a descriptive
  kebab-case name, written with the MCP `write` tool. MCP `write` creates a
  file and refuses to overwrite an existing one unless given its revision (the
  error explains recovery); to adjust an existing SVG use `edit` or re-read
  the revision. MCP `read` returns SVG as a generic binary document, not an
  image with bytes, so `edit` is the practical way to revise an SVG.
- Embed with `![[name.svg|60%]]` (wiki) or `![alt|60%](name.svg)` (Markdown,
  dimension in the alt/title, not after the URL); `|60%x200` sets width x
  height.
- Do not paste inline `<svg>` into the page: it is sanitized (scripts and
  handlers stripped), and still not an editing target.
- Reference the figure from the prose with a caption, so the argument still
  reads without the image.

Verify:

- The XML is well-formed (`python3 -c` with `xml.etree`, or `xmllint --noout`
  if present).
- Render the page in light and dark; labels are not clipped. MCP `screenshot`
  requires the space's runtime API to be enabled; if off or unavailable, open
  the page in a browser, and if neither is possible say the render was
  unverified.

## Pitfalls

- Bullet soup: a page of fragments reads as decided when it is not.
- Leading with the solution, so reviewers argue about details of a design that
  may not be needed.
- No alternatives, which makes the doc advocacy rather than information.
- Claims without gates: "fast", "safe", "proven", "zero cost".
- Mixing status with capability. Keep one status source (task board or tracker)
  and let the design doc describe what exists and why; duplicated status drifts
  within a week.
- Appendices in the body.
- Docs that outlive their design: if the code diverged, update the doc or mark
  the divergence explicitly.
- Writing for yourself. The reviewer has thirty minutes and no memory of
  yesterday's reasoning.
- Decorative diagrams, screenshots of text, or a diagram that restates a
  short prose sentence.
- Mermaid fences: SilverBullet has no mermaid plug by default, so they do
  not render.
- Tiny text that cannot be read at the embedded size.

## Verification

- A reviewer who read once can state the problem, the chosen design, and the
  strongest rejected alternative.
- Every goal has a proof: a gate, a benchmark, a test, or an explicit
  "unverified".
- Every open question names its decision owner and what it blocks.
- The body is short enough to read in one sitting; detail lives in appendices.
- Status and ownership appear in one place, and the task board is linked rather
  than duplicated.
- Revision history shows the last change and who made it.
- Every diagram is a well-formed standalone SVG, renders cleanly in light
  and dark, and has a caption referenced from the prose.

## Adapting the PR/FAQ half

For a product or org decision, write two artifacts before the design:

1. **Press release** — one page, past tense, as if it shipped. Who the customer
   is, what changed for them, why they care.
2. **FAQ** — external questions (why this, why now, what does it cost) and
   internal ones (dependencies, headcount, what breaks).

For a pure engineering design (a library, a protocol, a subsystem), the
press-release half is usually replaced by the problem statement. The FAQ
survives: it is where the reviewer's real objections get answered before they
are asked.

## Body versus appendix

The body is the argument; the appendix is the evidence. If a reviewer needs the
inventory tables to follow the argument, the argument is not written yet.

| Body | Appendix |
| --- | --- |
| Problem, one to two paragraphs | Full inventories and API listings |
| Goals with proof hooks; non-goals | Derivation of target numbers |
| Design narrative | Detailed data structures and layouts |
| Alternatives with rejection reasons | Benchmarks and raw measurements |
| Risks, open questions | Related documents and prior art |

## Where docs go wrong

The most common failure is not length, it is **status duplication**: the doc
claims what is done, the tracker claims something else, and within a week
neither is trusted. Keep capability in the design doc and status in one
tracker; link rather than copy.
