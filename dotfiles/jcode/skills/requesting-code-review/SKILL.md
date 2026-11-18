---
name: requesting-code-review
description: Use when a task or feature needs an independent read-only review before merge.
---

# Requesting Code Review

Spawn a read-only reviewer with jcode swarm to catch issues before they cascade.

**Core principle:** Review early, review often.

## When to Request Review

**Mandatory:**
- After each task in subagent-driven development
- After completing major feature
- Before merge to main

**Optional but valuable:**
- When stuck (fresh perspective)
- Before refactoring (baseline check)
- After fixing complex bug

## How to Request

**1. Get git SHAs:**
```bash
BASE_SHA=$(git rev-parse HEAD~1)  # or origin/main
HEAD_SHA=$(git rev-parse HEAD)
```

**2. Spawn the code reviewer:**

Fill the template at `code-reviewer.md`, then spawn one worker. The label is the
todo lane; the filled template goes in `prompt`:

```json
{"action":"spawn","label":"review-<task>","prompt":"<filled code-reviewer.md>"}
```

Then wait for it and read its forwarded output:

```json
{"action":"await_members","session_ids":["<returned session id>"],"mode":"all"}
```

The prompt must say **read-only: do not edit, do not commit**. Jcode permissions
are not a sandbox; the instruction is what keeps a reviewer from writing.

**Placeholders:**
- `{WHAT_WAS_IMPLEMENTED}` - What you just built
- `{PLAN_OR_REQUIREMENTS}` - What it should do
- `{BASE_SHA}` - Starting commit
- `{HEAD_SHA}` - Ending commit
- `{DESCRIPTION}` - Brief summary

**3. Act on feedback:**
- Fix Critical issues immediately
- Fix Important issues before proceeding
- Note Minor issues for later
- Push back if reviewer is wrong (with reasoning)

## Example

```
[Just completed Task 2: Add verification function]

You: Let me request code review before proceeding.

BASE_SHA=$(git log --oneline | grep "Task 1" | head -1 | awk '{print $1}')
HEAD_SHA=$(git rev-parse HEAD)

[swarm spawn: label="review-conversation-index", prompt=<filled template>]
  WHAT_WAS_IMPLEMENTED: Verification and repair functions for conversation index
  PLAN_OR_REQUIREMENTS: Task 2 from docs/plans/deployment-plan.md
  BASE_SHA: a7981ec
  HEAD_SHA: 3df7661
  DESCRIPTION: Added verifyIndex() and repairIndex() with 4 issue types

[Worker output is forwarded to the parent]:
  Strengths: Clean architecture, real tests
  Issues:
    Important: Missing progress indicators
    Minor: Magic number (100) for reporting interval
  Assessment: Ready to proceed

You: [Fix progress indicators]
[Continue to Task 3]
```

## Integration with Workflows

**Swarm lanes:**
- Review after EACH task
- Catch issues before they compound
- Fix before moving to next task

**Executing Plans:**
- Review after each batch (3 tasks)
- Get feedback, apply, continue

**Ad-Hoc Development:**
- Review before merge
- Review when stuck

## Red Flags

**Never:**
- Skip review because "it's simple"
- Ignore Critical issues
- Proceed with unfixed Important issues
- Argue with valid technical feedback

**If reviewer wrong:**
- Push back with technical reasoning
- Show code/tests that prove it works
- Request clarification

See `code-reviewer.md` next to this file.

---

Source: https://github.com/CommandCodeAI/agent-skills/tree/main/skills/requesting-code-review (MIT, (c) 2025 Mengxin Zhu). Adapted: review-subagent references instead of provider-specific ones.
