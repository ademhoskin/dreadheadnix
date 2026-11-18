# jcode skills

These are the operator's personal skills, ported from the pi collections at
`~/.pi/agent/pi-hermes-memory/skills/` and
`~/.pi/agent/npm/node_modules/pi-subagents/skills/`, then adapted for jcode.
Home-manager symlinks this directory to `~/.jcode/skills`.

`attribution/SKILL.md` records the provenance and licence notes. The short
version:

- `writing-skills`, `writing-plans`, `receiving-code-review`,
  `requesting-code-review`, and `using-git-worktrees` are adapted from
  CommandCodeAI/agent-skills (MIT).
- `pi-subagents` became `jcode-swarm`, written for jcode's `swarm` tool.
- `council-mode` was rewritten for swarm: no advisor profiles, no structured
  output schema.
- `ask-user-questions` now asks in chat; jcode has no `ask_user` tool.

`reverse-engineer-anything` is from `rea-agents@6.8.0` (MIT,
<https://github.com/morluto/rea>), copied with its references. It supplies
instructions only; the REA MCP server and engines are separate installs, and
`rea doctor` handles registration.

To add a skill, create `dotfiles/jcode/skills/<name>/SKILL.md` with YAML
frontmatter containing `name` and `description`, then rebuild. jcode loads
`~/.jcode/skills` directly; no sync step is required.
