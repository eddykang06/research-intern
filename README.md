# research-intern

A reusable workflow for running ML experiments on compute clusters, driven by
your own knowledge base.

You keep notes and research directions as markdown (for example in an Obsidian
vault that lives in the project repo). Each direction gets its own Claude agent,
on its own branch and git worktree, running in a persistent tmux session on a
cluster node. Agents read their brief every turn, submit Slurm jobs through a
gate that enforces your compute budget, and report status back into the notes,
so you can launch, steer and collect results for every experiment from one
place. You can run agent hosts on more than one cluster.

```
Laptop                                      Cluster (one or more)
  notes/directions/<slug>.md ──push──► origin/<base> ◄── agents read their brief each turn
  notes/dashboard/           ◄─sync─── origin: agent branches + heartbeat refs
  editor ══ SSH via login node ═══════► agent-host node (long CPU job)
                                          tmux session per direction: claude + heartbeat
                                          worktree per direction, branch off <base>
```

## Status

| Piece | State |
|---|---|
| Persistent host job and tmux session (`bin/agent-host.sbatch`, `bin/attach`) | done |
| One agent per brief, each on its own branch and worktree | planned |
| Submit gate for Slurm jobs (time, memory, GPU and queue limits) | planned |
| Heartbeats on their own refs | planned |
| Dashboard synced into the knowledge base | planned |
| Instruction refresh: agents see brief changes at their next prompt | planned |

## Setup

Today the host keeps one Claude session, `ri`, alive inside a long CPU job,
`ri-agent-host`. Requirements on the cluster: Slurm, tmux, git, and the
`claude` CLI on `PATH`.

**On the cluster (once).** From the repo root, using your cluster's longest
CPU partition and its time limit:

```bash
git pull && sbatch --partition=<partition> --time=<limit> bin/agent-host.sbatch
```

The host writes its node name to `~/.ri-agent-host` and restarts the session
every 5 minutes if it is gone. Ten minutes before its limit it queues a
successor with the same partition and limit; Claude resumes with
`claude --continue`. A second copy refuses to start. Its log is
`ri-agent-host-<jobid>.out`.

**On your laptop (once).** Add an SSH alias that reaches the current host node
through the login node (`<cluster>` is your existing alias for the login node):

```
Host <cluster>-ri
    User <user>
    ProxyCommand ssh <cluster> xargs -a .ri-agent-host -I{} nc {} 22
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
```

On Windows use `UserKnownHostsFile NUL`. Host-key checking is off for that hop
only, because the node changes with each restart; the login node is still
verified. With several clusters, add one alias per cluster.

**Work session.** Connect your editor over SSH, e.g. VS Code Remote-SSH:

```bash
code --folder-uri "vscode-remote://ssh-remote+<cluster>-ri/<path-to-repo>"
```

In a terminal, run `bin/attach`. `Ctrl-b [` scrolls, `q` stops scrolling. To
leave, close the terminal tab; never type `/exit`, which stops Claude.

**Restart the host** (after changing its script), on the cluster in the repo:

```bash
git pull; old=$(squeue -h -u $USER -n ri-agent-host -o %i)
sbatch --partition=<partition> --time=<limit> --dependency=afterany:$old bin/agent-host.sbatch && scancel $old
```

## Local configuration

Anything specific to you, your lab or your cluster (paths, partitions,
pointers to other projects) goes in `CLAUDE.local.md`, which Claude reads
alongside `CLAUDE.md` and which git ignores.
