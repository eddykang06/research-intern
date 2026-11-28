# research-intern

A reusable workflow for running ML experiments on compute clusters, driven by a
user-managed knowledge base. The human writes notes and one markdown brief per
research direction (e.g. in an Obsidian vault backed by the project repo). Each
direction gets one agent on its own branch and git worktree, running in a
persistent tmux session on a cluster node; the human may use several clusters.
Planned pieces: brief-driven agent launch, a submit gate for Slurm jobs,
heartbeats, and a dashboard synced back into the knowledge base.

It starts bare: `bin/` only keeps this session alive. Keep code small and
direct, and keep everything committed free of user-, lab- or cluster-specific
details (names, paths, partitions, hostnames); those go in `CLAUDE.local.md`,
which is gitignored.
