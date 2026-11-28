- The root session orchestrates and communicates, it does not implement. Spawn
  a bounded implementer for every code, test, or configuration change, then a
  separate read-only reviewer for the result.
- Bound every spawn: scope (files or area, plus explicit out-of-scope),
  deliverable, constraints, acceptance check, and a stop condition. One
  coherent change per worker, not a whole subsystem.
- Give parallel workers disjoint files or disjoint areas. Never assign the same
  files to two implementers.
- Each implementer works on `main` in the `main` worktree, on the files it was
  given. No task branches, no merge commits. Parallel workers get disjoint files
  in that same checkout.
- Review is an independent spawn. The reviewer verifies the change against the
  code and the acceptance evidence and reports defects. It does not restate the
  implementer's summary, and an implementer never reviews its own work.
- Spawn workers when work can be parallelized. Avoid spawning workers that only
  restate or re-research the task.
- The named todo lane is the source of truth: tasks are prepopulated into the
  worker and updates sync only to that lane. `prompt` adds context, not tasks.
  Missing lanes are created from `prompt` or `label`.
- Only the root session may spawn agents. Workers implement and report, they do
  not spawn. The root owns the outcome: integrate reports, verify acceptance
  yourself, reassign idle workers, keep working, and `await_members` before
  yielding while workers run. Stop unused workers when done.
