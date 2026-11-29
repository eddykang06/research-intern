# research-intern

Run ML research with coding agents on Slurm clusters, steered from markdown
notes.

You write one brief per research direction. Each active brief gets its own
agent, on its own branch and git worktree, in a tmux session kept alive by a
long CPU job (the host). A lead agent oversees them all and is the one you
talk to. Agents submit jobs through a gate that enforces your compute budget.
Any terminal agent works.

## Install

Needs Slurm, tmux, git and an agent CLI on the cluster.

1. From your project's repo:
   ```bash
   path/to/research-intern/install
   git add research .gitignore && git commit -m "Add research-intern" && git push
   ```
2. On the cluster, in a clone of the project: `research/bin/host`. The first
   run asks which partition to use.
3. Fill in `research/README.md`: goal, conventions, baselines, resources.
   Log in to the tools agents use there once per cluster, e.g. `hf auth login`
   and a git credential helper for Overleaf.

Rerun `install` to update `research/bin/`.

## Use

Talk to the lead: `ssh -t <cluster> 'cd <project> && research/bin/attach lead'`.
It can report on every direction, edit briefs, message agents and edit the paper.

| To | Do |
|---|---|
| Start a direction | Copy `research/directions/_example.md` to `<slug>.md`, set `status: active`, push |
| Redirect an agent | Edit its brief or `research/README.md` and push; it sees the diff next turn |
| Talk to one agent | `research/bin/attach <slug>`; close the terminal to leave, never exit the agent |
| Message agents | `research/bin/tell <slug\|all> "<message>"`; `research/bin/peek <slug>` shows the reply |
| Stop an agent | Set its brief to `status: paused` and push; `active` resumes it |
| Pin to a cluster | `cluster: <name>` in the brief |
| Apply changes to `research/bin/` | `research/bin/host` |

Briefs are plain markdown, so keep them in Obsidian: open `research/` as a
vault and let the Obsidian Git plugin push your edits.

## Layout

```
research/
  ri.conf               project config: agent command, job limits
  ri.local.conf         per-cluster overrides (gitignored)
  AGENTS.md             rules for the lead and direction agents
  README.md             goal, conventions, baselines, resources (Overleaf, HF)
  directions/<slug>.md  your briefs
  experiments/<slug>/   each agent's short report
  runs/<slug>.jsonl     each agent's run log
  bin/  host     submit or restart the host job
        open     create a direction's branch, worktree and report
        submit   the only way agents reach the queue
        news     show an agent what changed in its instructions
        tell, peek, attach   talk to agents
paper/                  Overleaf clone, managed by the lead (gitignored)
```

## Agents

The host runs `$AGENT_RESUME "$PROMPT" || $AGENT_START "$PROMPT"` in each
session and retypes `$PROMPT` to a direction agent idle for `NUDGE_MIN`
minutes. Set these in `ri.conf`:

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Claude Code | `claude --dangerously-skip-permissions` | `claude --dangerously-skip-permissions --continue` |
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

## Design

- Git is the only channel: briefs go down as commits, reports come up as pushes.
- One agent, one branch, one worktree. The remote branch is the lock between
  clusters.
- Agents run without permission prompts, so `submit` is the guard: it refuses
  jobs without `--time` and `--mem`, over the limits, arrays and multi-node.
- The host hands over to a fresh job before its time limit; agents resume.
