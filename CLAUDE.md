# research-intern

This repo will hold the agent orchestration workflow: briefs written by the
human, one agent per direction on its own branch and worktree, a submit gate
for Slurm jobs, heartbeats and a dashboard. It starts bare: `bin/` only keeps
this session alive.

The working reference implementation is `research/` in
`/n/data1/hms/dbmi/zitnik/lab/users/edk005/noise-robust-flowmaps` (also in
`robot-distillation` and `big_things`); `research/bin/README.md` there documents
it. Read it, but never edit those repos or touch their agent sessions or jobs.
Keep code small and direct.
