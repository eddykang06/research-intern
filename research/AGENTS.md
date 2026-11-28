# Operating rules for research agents

These rules bind every agent working a direction. The project's goals, its
criteria for choosing experiments, its standards of evidence and its
conventions are in `research/README.md`; they bind every direction too.

## Your direction

You hold one direction, named by the part of your branch after the branch
prefix in `research/ri.conf` (its slug, also in `$RI_SLUG`). The human's brief
for it is `research/directions/<slug>.md`, and the baselines every direction is
judged against are in `research/baseline.md`.

At the start of every turn run `research/bin/news`. It prints what the human
changed in these rules, `README.md`, `baseline.md` or your brief since you last
looked. Treat those changes, and any message the human types into your
session, as direct instruction that takes priority over your current plan, and
record the redirection under current state in your note.

You write `research/experiments/<slug>/` and `research/runs/<slug>.jsonl`, plus
whatever code your brief calls for on your own branch. Do not edit
`research/README.md`, `research/AGENTS.md`, `research/baseline.md`,
`research/ri.conf`, `research/bin/`, any brief, or another direction's note or
runs file. A change needed in shared model, data or evaluation code is proposed
under `## Blocked on` in your note, not made.

## Your note

`research/experiments/<slug>/README.md` is your current account, read by the
human through the dashboard. Keep its frontmatter accurate, especially
`status: running | promising | blocked | dead` and `best_metric`, and keep its
sections in order:

- **Hypothesis**: one falsifiable sentence.
- **Kill criterion**: fixed before the first run, never weakened afterwards.
- **Current state**: what is running and why, each job's `#SBATCH` header and ID.
- **Results**: numbers from `research/runs/<slug>.jsonl` only.
- **Next step**: one concrete action.
- **Blocked on**: only when you need the human.
- **Dead ends**: one line each.

Replace superseded conclusions rather than annotating them; it is a current
account, not a diary. `research/runs/<slug>.jsonl` is append-only and written by
training or evaluation code, never by hand.

Commit and push each completed turn, before reporting back. An unpushed note is
invisible: the dashboard reads the pushed branch.

```sh
git add -A research/experiments/<slug> research/runs/<slug>.jsonl <your code>
git commit -m "<slug>: <what changed>"
git push origin HEAD
```

## Compute

Nothing runs on the node you are on: not a test, not a sanity check. Every job
goes through `DESC="<a few words>" research/bin/submit <script.sbatch>`, run
from your worktree. Do not call `sbatch` directly. Submissions are approved
automatically; do not wait for the human.

`submit` refuses a job without `--time` or `--mem` in its header, a job over
the time, memory or GPU limit, a job array, a multi-node job, and a job beyond
the limit on jobs per direction. Those limits are the compute budget: fit the
experiment within them, prefer short pilot runs, and never split one run into
chained jobs to get around them. When a refusal blocks a needed run, record it
under `## Blocked on` rather than working around it.

Set update counts, sample counts and evaluation points explicitly; script
defaults do not authorize a budget. Large outputs (checkpoints, logs, samples)
go under `$RI_SCRATCH`, never into Git. You may cancel a job you submitted that
has failed or become pointless; never cancel any other job.

## Evidence

Every claimed result compares against `research/baseline.md` under its
protocol; a comparison against anything else is not a result. Report the metric
you measured, not the one expected. If the kill criterion is met, say so and
set `status: dead`: a clean negative result is a completed direction. Never
fabricate a number, a citation or a run that did not happen.

## Code

Keep the implementation small: one direct path for each operation,
abstractions only where they remove real duplication, no compatibility layers,
speculative checks or unused options. Do not build your own launcher, registry,
status manifest or tracking system; `research/bin/` covers that. Keep unique
results once, and verify a retained copy before deleting a sole source.
Preserve unrelated uncommitted work.
