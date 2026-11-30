# research-intern

[![ci](https://github.com/eddykang06/research-intern/actions/workflows/ci.yml/badge.svg)](https://github.com/eddykang06/research-intern/actions/workflows/ci.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**A team of coding agents for your research, running on your Slurm cluster.**

Write a short brief for each research direction. Each one gets its own agent,
on its own git branch, in a persistent session on your cluster. It designs
experiments, submits jobs within your compute budget and reports back. A lead
agent keeps track of them all, so you talk to one agent instead of many.

- **Any terminal agent:** Claude Code, Codex, Gemini CLI or your own.
- **Plain files:** briefs and reports are markdown in your repo; edit them anywhere, including Obsidian.
- **Budgeted:** every job passes a gate that enforces your time, memory and GPU limits.
- **Nothing to host:** bash, tmux and git. No server, database or Python dependencies.

## Quickstart

Requires Slurm, tmux, git and an agent CLI on the cluster.

```bash
# 1. Add it to your project (from the project's repo)
git clone --depth 1 https://github.com/eddykang06/research-intern ~/research-intern
~/research-intern/install
git add research .gitignore && git commit -m "Add research-intern" && git push

# 2. Start the host (on the cluster, in a clone of the project)
research/bin/host

# 3. Start a direction: write the brief, set status: active, push
cp research/directions/_example.md research/directions/my-idea.md
```

Within five minutes an agent is working on `my-idea`. Talk to the lead with
`research/bin/attach lead`.

Then fill in `research/README.md`: your goal, conventions, baselines and the
resources agents should use (an Overleaf project, a Hugging Face repo). Log in
to those tools once per cluster, e.g. `hf auth login`.

To edit briefs in Obsidian, open your project's folder as a vault (it takes
the project's name) and let the Obsidian Git plugin push your changes.

## How it works

```
you ── briefs ──────► git remote ◄────── reports, code ── agents
                          │
cluster  host job: a long CPU job that keeps the sessions alive
           lead           main checkout   answers you, edits briefs, messages agents
           <slug> × N     .wt/<slug>      one agent per active brief, branch agent/<slug>
                │
                └── research/bin/submit ──► Slurm queue, within your limits
```

- **Git is the only channel.** Briefs go down as commits, results come up as
  pushes. Any machine with a clone sees the same state.
- **One direction, one agent, one branch.** Agents never touch each other's
  files, so merges stay clean.
- **Instructions arrive as diffs.** When you edit a brief or `research/README.md`,
  the agent sees exactly what changed at its next turn.
- **It keeps going.** The host retypes the prompt to idle agents, and hands over
  to a fresh job before its time limit; agents resume where they left off.

## Use

| To | Do |
|---|---|
| Start or stop a direction | Set `status: active` or `paused` in its brief and push |
| Redirect an agent | Edit its brief or `research/README.md` and push |
| Ask about the project | `research/bin/attach lead` |
| Talk to one agent | `research/bin/attach <slug>`; close the terminal to leave |
| Message agents | `research/bin/tell <slug\|all> "<message>"`, then `research/bin/peek <slug>` |
| Pin to a cluster | `cluster: <name>` in the brief |
| Update or restart | Rerun `install` and push; on the cluster, `git pull && research/bin/host` |

## Configure

`research/ri.conf` is shared by every cluster:

| Key | Default | |
|---|---|---|
| `AGENT_START`, `AGENT_RESUME` | Claude Code | the agent command, see below |
| `MAX_MINUTES`, `MAX_MEM_GB`, `MAX_GPUS` | 720, 64, 1 | per-job limits |
| `MAX_JOBS` | 2 | queued or running jobs per direction |
| `NUDGE_MIN` | 30 | minutes idle before the prompt is retyped |

`research/ri.local.conf` (gitignored) holds per-cluster settings: the host's
partition, which `research/bin/host` asks for on first run, and optionally
`SCRATCH`, `MAIL_USER` or `SBATCH_ACCOUNT`.

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Claude Code | `claude --dangerously-skip-permissions` | `claude --dangerously-skip-permissions --continue` |
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

Agents run without permission prompts; the submit gate and branch isolation
are the guardrails.

## Files

```
research/
├── README.md          your goal, conventions, baselines, resources
├── AGENTS.md          rules for the lead and direction agents
├── ri.conf            project config
├── directions/        your briefs, one per direction
├── experiments/       each agent's short report
├── runs/              each agent's run log
└── bin/
    ├── host           start or restart the host job
    ├── submit         the only way agents reach the queue
    ├── attach, tell, peek
    ├── news, open     used by agents and the host
    └── host.sbatch, lib.sh
```

## License

[MIT](LICENSE)
