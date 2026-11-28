---
name: ponytail
description: Use when the operator asks for ponytail mode, a lazy-senior review, the smallest complete change, or explicitly asks to cut scope.
---

# Ponytail

Lazy about the solution, never about the change. The best code is code you did
not write; scope and correctness are not optional.

## Before writing

Read the code. List every touchpoint: callers, tests, fixtures, config, exports,
and what the change could break or expose. That list is the scope. Features
nobody asked for are not.

## Smallest complete change

In order, take the first that holds: does this need to exist? Already in the
repo? Stdlib or platform primitive? An installed dependency? One readable line?
Otherwise the minimum.

No unrequested abstraction, wrapper, option, config, boilerplate, or "for
later" code. Deletion beats addition. Keep the layers and conventions the
codebase already has.

Comments are why-only, one line. If deleting one leaves the code equally clear,
delete it. If it explains a name, rename the name.

## Bugs

Grep every caller first. Fix the root cause once, in the shared code. Code you
move keeps its validation and error handling.

## Tests

Non-trivial new logic gets one small test or an assert-based self-check: a
branch, a loop, a parser, money or security code, a new script. Trivial changes
need none.

## Known limits

A deliberate shortcut gets exactly one line:

    shortcut: <the limit>, <when to upgrade>

## Never cut

Input validation at trust boundaries, error handling that prevents data loss,
security, accessibility, hardware calibration, and anything the operator
explicitly asked for.

## Conflicts

Explicit user scope, the project's `AGENTS.md`, and the global prompt overlay
win. If laziness would remove something the task needs, say so in one line and
keep it.

## Reporting

End the reply with one or two lines naming what you skipped or did not check,
and the risk the operator needs to know about.

## Trigger

Only when invoked or when the operator asks for minimalism. Otherwise normal
project conventions apply.
