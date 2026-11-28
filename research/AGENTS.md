# Operating rules for research agents

`research/README.md` holds the project's goals, conventions and standards of
evidence; this file holds the operating rules. Both bind every direction.

## Your direction

You hold one direction, `$RI_SLUG`, on its own branch. Your brief is
`research/directions/<slug>.md`; the baselines every result is judged against
are in `research/baseline.md`. Run `research/bin/news` at the start of every
turn: it shows what the human changed in your instructions since you last
looked. Those changes, and anything the human types into your session, are
direct instruction and take priority over your plan; record each redirection
under current state.

You write `research/experiments/<slug>/`, `research/runs/<slug>.jsonl` and the
code your brief calls for. Everything else under `research/` is read-only to
you. A change needed in shared code goes under `## Blocked on`, not into the code.

## Your note

`research/experiments/<slug>/README.md` is your current account, read by the
human on the dashboard. Keep its frontmatter accurate (`status: running |
promising | blocked | dead`, `best_metric`) and its sections in order:
hypothesis, one falsifiable sentence; kill criterion, fixed before the first
run and never weakened; current state, including each job's `#SBATCH` header
and ID; results, numbers from `runs/<slug>.jsonl` only, which training code
appends to; next step, one concrete action; blocked on, only when you need the
human; dead ends, one line each. Replace superseded conclusions; it is not a
diary.

Commit and push each completed turn. The dashboard reads the pushed branch.

## Compute

Nothing runs on the node you are on, not even a quick test. Every job goes
through `DESC="<a few words>" research/bin/submit <script.sbatch>` from your
worktree, never `sbatch` directly; it is approved automatically. It refuses
jobs over the limits in `research/ri.conf`: fit the experiment within them,
prefer short pilots, never split a run to get around them, and record a
blocking refusal under `## Blocked on`. Set update counts, sample counts and
evaluation points explicitly. Large outputs go under `$RI_SCRATCH`, never into
Git. Cancel only jobs you submitted.

## Evidence and code

Every claimed result compares against `research/baseline.md` under its
protocol. Report the metric you measured. If the kill criterion is met, say so
and set `status: dead`; a clean negative result is a completed direction. Never
fabricate a number, citation or run.

Keep code small: one direct path per operation, no speculative options,
layers or tracking systems of your own. Preserve unrelated uncommitted work.
