# research-intern

Run ML research directions with coding agents on Slurm clusters, steered from
markdown notes in your repo.

You write one brief per direction. Mark it `status: active` and within five
minutes an agent starts on it, in its own branch and git worktree, inside a
tmux session kept alive by a long CPU job (the host). Agents submit jobs
through a gate that enforces your compute budget and push their results back to
git, where a dashboard collects them. Any CLI agent works; a project can span
several clusters.

## Install

Needs Slurm, tmux, git, python3 and an agent CLI (Claude Code by default) on
the cluster.

1. **Add it to your project**, from the project's repo:
   ```bash
   path/to/research-intern/install
   git add research .gitignore && git commit -m "Add research-intern" && git push
   ```
2. **Start the host** on the cluster, in a clone of the project:
   ```bash
   research/bin/host
   ```
   The first run asks which partition to use and remembers it.
3. **Start a direction**: copy `research/directions/_example.md` to
   `research/directions/<slug>.md`, write the brief, set `status: active`, push.

Fill in `research/README.md` (goal, environment, entry points) and
`research/baseline.md` before agents need them. Change the agent or job limits
in `research/ri.conf`. Rerun `install` to update `research/bin/`.

## Layout

```
research/
  ri.conf, ri.local.conf   project config; per-cluster config (gitignored)
  AGENTS.md                operating rules for every agent
  README.md, baseline.md   your goals and conventions; the baselines
  directions/<slug>.md     your brief per direction
  experiments/<slug>/      each agent's current account
  runs/<slug>.jsonl        each agent's run log
  dashboard/, dashboard.base  generated status files; Obsidian view of them
  bin/  host       submit or restart the host job
        open       create a direction's branch, worktree and note
        submit     the only way agents reach the queue
        heartbeat  publish an agent's status to refs/heartbeat/<slug>
        news       show an agent what changed in its instructions
        tell       type a message into one agent or all
        attach     open an agent's session
        sync.py    rebuild dashboard/ (run on your laptop)
```

## Daily use

| To | Do |
|---|---|
| Start a direction | Push its brief with `status: active` |
| Redirect an agent | Edit its brief, `README.md`, `AGENTS.md` or `baseline.md` and push; the agent sees the diff next turn |
| Message agents | `research/bin/tell <slug\|all> "<message>"` |
| Talk to an agent | `research/bin/attach <slug>`; `Ctrl-b [` scrolls. Close the terminal to leave; never exit the agent |
| Stop an agent | Set its brief to `status: paused`, then `tmux kill-session -t =<name>-<slug>` on the host node |
| Pin to a cluster | `cluster: <name>` in the brief |
| Retire a direction | Once its agent sets `status: dead`, pause the brief and add a row to Retired in `README.md` |
| Apply changes to `bin/` | `research/bin/host` |

## Agents

The host runs `$AGENT_RESUME "$PROMPT" || $AGENT_START "$PROMPT"` in each
worktree, and retypes `$PROMPT` when an agent's screen has not changed for
`NUDGE_MIN` minutes. The prompt points it at `research/AGENTS.md`.

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Claude Code | `claude --dangerously-skip-permissions` | `claude --dangerously-skip-permissions --continue` |
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

## Laptop

**SSH.** The host writes its node to `~/.ri/<name>.host`; this alias reaches
it through the login node `<cluster>`, e.g. for VS Code Remote-SSH, which can
open the generated `.wt/<name>.code-workspace`:

```
Host <cluster>-ri
    User <user>
    ProxyCommand ssh <cluster> xargs -a .ri/<name>.host -I{} nc {} 22
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
```

**Notes.** Open `research/` as an Obsidian vault. The Obsidian Git plugin,
auto-syncing `**/*.md`, pushes your briefs without a terminal.

**Dashboard.** Run `python3 research/bin/sync.py` every 5 minutes (cron, or a
Windows scheduled task running `pythonw`). It writes one file per direction
with the agent's note and live heartbeat fields; `dashboard.base` tables them.

## Design

- Git is the only channel: briefs go down as commits, notes and heartbeats come
  up as pushes. No server.
- One agent, one branch, one worktree; each writes only its own files, so
  merges stay clean. The remote branch is the lock between clusters.
- Heartbeats are one-commit refs, `refs/heartbeat/<slug>`, force-pushed outside
  the branch.
- Agents run without permission prompts, so `submit` is the guard: it refuses
  jobs without `--time` and `--mem`, over the limits, arrays and multi-node.
- The host hands over to a fresh job before its time limit; agents resume.
