# research-intern

A portable toolkit for running ML research directions with coding agents on
Slurm clusters, steered from a markdown knowledge base. `install` copies
`research/` into a project; README.md documents it. `dev/` only keeps this
session alive.

Rules for changes here:

- Agent-agnostic: nothing beyond `AGENT_START`/`AGENT_RESUME` in `ri.conf` may
  assume a particular agent. Slurm is the only scheduler.
- Minimal: plain bash and stdlib python3, no dependencies; every script short
  and direct. Add a config key or script only when a real workflow needs it.
- Nothing user-, lab- or cluster-specific in committed files; that belongs in
  `CLAUDE.local.md` (gitignored) here, and in `ri.local.conf` in projects.
- Commits carry no Claude attribution.
- Test changes end to end in a scratch repo with a bare origin, running
  `host.sbatch` directly with `SLURM_JOB_ID` set and a dummy agent command.
