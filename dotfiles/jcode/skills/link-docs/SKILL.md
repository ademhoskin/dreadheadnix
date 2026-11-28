---
name: link-docs
description: Use when cross-linking notes for Obsidian backlinks without breaking generators.
version: 1
created: '2026-10-25'
updated: '2026-10-25'
---
# Linking documents together

Make a set of notes reference each other so the graph, backlinks, and
"outgoing links" panels in Obsidian are useful, without breaking whatever else
renders those same files.

## When to Use

Use when writing or reorganising documentation in a vault, or when asked to
"link these docs", "tie the notes together", "add cross-references", "make the
graph useful", or when a new doc is added beside existing ones and does not
reference them yet.

Not for: code comments (use the toolchain's reference syntax), README files
consumed only by a forge (plain markdown links), or link dumping for its own
sake — a note with twelve links and no argument is worse than one with three
that carry meaning.

## First: find the vault and its link mode

1. Walk up from the file to the nearest ancestor containing `.obsidian/`. That
   directory is the vault root, and links are resolved from there.
2. Read `<vault>/.obsidian/app.json`. If `"useMarkdownLinks": true`, the vault
   prefers `[text](note.md)`; otherwise (the key is absent, which is the
   default) it prefers `[[note]]`.
3. Ask what else consumes the same files. If a static generator (Doxygen,
   mkdocs, GitHub rendering) also builds them, wikilinks will appear as literal
   `[[text]]` there. That single fact decides the style.

## Choosing the link style

| Situation | Style | Why |
| --- | --- | --- |
| Vault only, nothing else renders it | `[[note]]` | native, auto-updated on rename, shortest form |
| Also rendered by Doxygen / GitHub / static site | `[text](note.md)` | renders everywhere; Obsidian still records the edge in the graph and backlinks |
| Link to a heading | `[[note#Heading]]` or `[text](note.md#heading)` | anchors work in both consumers |
| Link text that differs from the filename | `[[note\|the reader's words]]` or `[the reader's words](note.md)` | never expose a filename as prose |
| Embedding content | `![[note]]`, `![[image.png]]` | Obsidian-only; never embed in a doc that is also generated |

When a vault is mixed, markdown links are the safe default: they are the only
form that is correct in both worlds.

## Procedure

1. **Map the docs before linking.** List the vault's notes and what each one is
   for. Links that do not correspond to a reader's next question are noise.
2. **Link the first mention in prose**, where the reader would actually want to
   go. `Design decisions live in [design](design.md)` beats a footnote list.
3. **Do not add "See also" sections.** Obsidian's backlinks panel is the reverse
   index; a hand-written list duplicates it and then drifts.
4. **One link per target per section.** Repeating the same link in adjacent
   paragraphs adds edges nobody follows.
5. **Name the link by its role, not its path.** `[the system inventory](os-inventory.md)`,
   not `[os-inventory.md](os-inventory.md)`.
6. **Check the target exists** before linking. If the note is deliberately not
   written yet, say so in the text rather than creating a broken link.
7. **Never link build output** (`build/`, generated HTML, caches).
8. **Leave the reciprocal direction alone** unless the prose needs it: a link
   from A to B already gives B a backlink.
9. **Duplicate basenames are a trap**: two `notes.md` in different folders make
   `[[notes]]` ambiguous. Qualify with the path, or rename.
10. **Keep `.obsidian/` out of version control.** It is editor state; ignore
    `**/.obsidian/`.

## Pitfalls

- Wikilinks in a file that a static generator also renders: the graph looks
  right locally and the published site shows `[[design]]`. Check the consumer
  before choosing the style.
- Converting a link "for consistency" without knowing the vault's
  `useMarkdownLinks` setting, then half the notes use one style.
- Links added to a heading that later gets renamed: anchors break silently.
  Heading links cost maintenance; link the note unless the section is stable.
- Markdown links with absolute paths (`/docs/design.md`) break in the generator
  and in the vault. Relative only.
- A note that links to everything ranks like a hub and hides the real structure.
- Renaming a file: Obsidian updates wikilinks, and updates markdown links only
  when "Automatically update internal links" is on. In a vault that is also
  built by a generator, verify after a rename — the generator will not fix them.

## Verification

- Every link target resolves on disk. A three-line script over the vault is
  enough: extract `[[...]]` and `](...)`, strip anchors, test `-e`.
- No link contains `build/`, `.obsidian/`, or an absolute path.
- If the docs are also generated, the generator build emits no warnings and a
  rendered page contains a real `<a href>` — not literal brackets.
- In Obsidian, the target note's Backlinks panel lists the source, and the graph
  shows the edge. That is the whole point; check it once.