---
name: attribution
description: Use when checking skill provenance, licences, or what was adapted before redistributing.
version: 1
created: '2026-10-25'
updated: '2026-10-25'
---
# Skill provenance

Skills in this directory are either written here or adapted from another
collection. Adapted files carry a `Source:` footer; this file records the terms.

## CommandCodeAI/agent-skills

Source: https://github.com/CommandCodeAI/agent-skills (MIT, Copyright (c) 2025
Mengxin Zhu). Skills copied from it: `writing-skills`, `writing-plans`,
`receiving-code-review`, `requesting-code-review`, `using-git-worktrees`.

Adaptations applied on copy: provider-specific `superpowers:*` cross-references
removed, since that collection is not installed here. No logic or instruction
content was changed beyond those references.

## Jcode port (2026-11-17)

Source: the operator's pi skill collections at
`~/.pi/agent/pi-hermes-memory/skills/` and
`~/.pi/agent/npm/node_modules/pi-subagents/skills/`.

- Fifteen pi-hermes skills were copied to `~/.jcode/skills/` with their
  supporting files.
- `pi-subagents` was replaced by `jcode-swarm`, which documents jcode's
  `swarm` tool rather than pi's `subagent`/workflow API.
- `council-mode` was rewritten for jcode swarm: no advisor profiles, no
  structured-output schema, prompts carry the stance and report shape.
- `ask-user-questions` now asks in chat; jcode has no `ask_user` tool.
- `writing-skills` paths and pressure-test instructions were updated for
  `~/.jcode/skills/` and `swarm`.
- `reverse-engineer-anything` comes from `rea-agents@6.8.0` (MIT,
  <https://github.com/morluto/rea>) and is copied with its references.