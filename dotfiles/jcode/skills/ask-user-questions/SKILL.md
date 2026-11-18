---
name: ask-user-questions
description: 'Use when a decision is the operator''s: ask in chat with numbered options, one message, then wait.'
version: 1
created: '2026-10-26'
updated: '2026-11-17'
---
## When to Use
Use when the next step depends on information only the operator has, or when a choice changes the shape of the work: two viable APIs, how far to widen scope, whether to keep a constraint, which of several approaches to take.

Also use it for spec sign-off: convert each spec item into one question whose options are "as proposed" and the specific alternatives, so approval is item-by-item instead of a summary that hides which part was accepted.

Do not use it when the repository can answer, when the operator has already decided, or when the question is really a request to explain something.

## Procedure
1. Decide whether the item is genuinely the operator's call: an API shape, a trade-off, scope, or a constraint that cannot be read out of the repo. If a read, grep, or test answers it, do that instead and do not ask.
2. Collect every open decision of the same kind before asking. One message with up to four questions beats four turns with one question each.
3. For each question write a header (a short noun, at most 12 characters), one sentence of question text, and 2-5 options. Each option gets a label of 1-5 words plus a one-line description of what choosing it commits to.
4. Put the options in a stable order that reflects the real alternatives, not a strawman ladder. Do not mark an option as recommended unless the operator asked for a recommendation.
5. Mark a question multi-select only when the choices genuinely compose (for example, which gates to keep). Mutually exclusive answers stay single-select.
6. Send the questions once, as a numbered list in chat, then stop and wait. Do not call any tool that starts work while the answer is outstanding, and do not also write a second copy of the questions in a tool call.
7. Read the reply, restate each answer in one line, and act on it. If the operator declines to answer one, ask whether to drop that decision or re-ask it rather than assuming a default.
8. When the decision is durable, write it where the project records decisions (design doc, ADR, spec) in the same turn, so the next session does not re-litigate it.

Jcode has no structured `ask_user` tool. The question block is the interface; there is no separate dialog, and a headless run cannot prompt interactively. If the answer is required before any further work, say so and end the turn rather than guessing.

## Pitfalls
- Do not ask for facts: a file, a test, a command, or the git history can answer those, and asking wastes the operator's attention.
- Do not ask permission the operator already granted; it reads as not having listened.
- Do not exceed four questions or five options by cramming; split into a second message instead of producing a wall of choices.
- Do not offer options that differ only in wording; if two options would produce the same work, merge them.
- Do not treat silence or a non-answer as agreement with the first option.
- Do not mix a decision question with unrelated status reporting in the same turn; the answer gets lost.

## Verification
1. Every question in the block has an answer or an explicit decline.
2. The answers are echoed back in one line each before the work continues.
3. No decision was silently defaulted after a decline.
4. Durable decisions are recorded in the project's decision register.
