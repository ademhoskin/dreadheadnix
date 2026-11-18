# Council Mode Pass Contracts

Load this before launching council advisors. Jcode workers return text, not
structured output, so the shape is requested in the prompt and the parent parses
it. Keep the JSON shape in the prompt verbatim.

## Pass 1 report

Ask each advisor to return only JSON with this shape:

```json
{
  "recommendation": "string",
  "evidence": [
    { "claim": "string", "sources": ["string"] }
  ],
  "assumptions": [
    { "assumption": "string", "status": "verified|unverified" }
  ],
  "risks": ["string"],
  "confidence": { "level": "high|medium|low", "reason": "string" },
  "challengeClaims": ["string"],
  "ownerDecisions": ["string"],
  "changeMyMind": ["string"]
}
```

`challengeClaims` is capped at three. Task text to include in the spawn prompt:

- inspect the supplied evidence directly
- do not ask other advisors or read peer reports
- stay read-only: do not edit, commit, push, or change the worktree
- do not spawn children
- return only the JSON object, no Markdown fence
- keep the report under about 600 words

If an advisor cannot fit the shape, prefer its prose over a malformed object,
but mark it as unstructured in the aggregate. Do not fabricate missing fields.

## Pass 1 aggregate receipt

The parent records one receipt, not the advisor. Preserve the spawn order and
keep the session id as the stable key:

| Label | Session id | Status | Report |
| --- | --- | --- | --- |
| `council-<stance>` | `<id>` | completed / failed / fallback | pass-1 JSON or prose |

Tell the user: completed count, agreement count, dispute count, and whether
Pass 2 is needed. Do not include full transcripts in the receipt.

## Pass 2 challenge

A challenge packet contains only disputed claims, strong conflicting evidence,
missing proof, owner decisions, and high-impact risks. Attribute peer content as
"another advisor". Do not include full peer reports.

Ask each advisor to return only JSON with this shape:

```json
{
  "responses": [
    {
      "claimId": "string",
      "disposition": "accept|reject|refine|owner-decision",
      "reason": "string",
      "sources": ["string"]
    }
  ],
  "recommendationChanged": { "changed": false, "reason": "string" },
  "outOfScopeFindings": ["string"]
}
```

Send it to the same worker with the swarm message action:

```json
{
  "action": "message",
  "to_session": "<pass-1 session id>",
  "message": "<curated challenge packet + JSON shape + read-only rule>",
  "delivery": "wake"
}
```

Then await the same session ids again. If a worker cannot continue, spawn a
fresh worker with its Pass 1 report and the packet; label it
`council-<stance>-fallback` and say "fresh-context fallback" in the memo. Pass 3
uses the latest session ids and the same shape.

## Advisor prompt template

Jcode has no advisor profiles or per-agent model/thinking config. The stance and
constraints go in the spawn prompt:

```text
You are one advisor in a bounded council. Read-only: do not edit, commit, push,
change the worktree, contact peers, or spawn children.

Stance: <cost/operations | correctness/security | maintenance/simplicity | ...>
Question: <one sentence>
Scope: <what is in scope>
Non-goals: <what is out>
Evidence targets: <files, commands, URLs the advisor should inspect>
Pass cap: <1-3>

Inspect the evidence directly. Do not read another advisor's report. Return only
the JSON object described below, no Markdown fence, under about 600 words.

<Pass 1 JSON shape>
```

Do not set a `model` override unless the operator opted in and the route is
allowlisted. Do not use `spawn_mode` unless the operator asked for a specific
mode. The parent owns the roster and the memo; advisors only return reports.
