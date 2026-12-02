# research-interns

[![ci](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml/badge.svg)](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Run your research directions as coding agents on a Slurm cluster.

You write a short markdown file for each research direction you want to explore. Each
file gets an agent on its own git branch, running in a persistent tmux session that stays
alive on a CPU job. The agent writes code for your experiments, submits jobs through a gate
that enforces your compute limit, and keeps a short status report on its branch. You talk to a
single lead agent that tracks each direction.

The setup works with any terminal agent (Claude Code, Codex, Gemini CLI, etc.) and
needs only bash, tmux, git and Slurm.

## Setup

From your project's repo:

```bash
git clone --depth 1 https://github.com/eddykang06/research-interns ~/research-interns
~/research-interns/install
git add interns .gitignore && git commit -m "Add research-interns" && git push
```

Then, on the cluster, in a clone of the project:

```bash
interns/bin/host
```

The first run asks which partition the host job should use and remembers it.

Fill in `interns/README.md` with overarching goals, conventions, baselines (optional),
and any resources the agents should reference, such as an Overleaf project or a Hugging Face
repo (log in to these once per cluster, e.g. `hf auth login`).

## Usage

To begin a new direction for your project, copy `interns/directions/_example.md` to
`interns/directions/<direction>.md`. Describe the specific goals of this direction, as well
as the experiments you want the agent to run. Then, set `status: active` and
push. An agent will come to life within a minute. Set `status: paused` to stop
it. Edits to a brief or to `interns/README.md` reach the agent as a diff at
its next turn.

To talk to the agents, run `interns/bin/attach` on the cluster. It opens the
lead. `Ctrl-b s` switches to any other agent and `Ctrl-b d` detaches. An agent
that exits is restarted. Add `cluster: <name>` to a brief to run it on one
cluster only. A project has a single lead, on the cluster where you first ran
`interns/bin/host` (`LEAD_CLUSTER` in `interns/ri.conf`; edit and push it to
move the lead). It coordinates the directions on every cluster through git.

To update, rerun `install` and push. Within a minute the host job pulls the
update and reloads itself; the agents keep running. Rerun `interns/bin/host`
only to change the host job's partition, time or resources: that replaces the
job, and the agents resume where they left off once the new one starts.
The host job keeps a successor queued, so it comes back after a time limit or a
node failure. To stop it, `scancel -n <NAME>-host`.

Notes are plain markdown, so any editor works as long as you push
your edits. Obsidian works well. Open the project folder as a vault, and the
Obsidian Git plugin pulls and pushes for you on a timer.

## Configs

`interns/ri.conf` is committed and shared by every cluster:

| Key | Default | Meaning |
|---|---|---|
| `AGENT_START`, `AGENT_RESUME` | Claude Code | how to start or resume an agent |
| `MAX_MINUTES`, `MAX_MEM_GB`, `MAX_GPUS` | 720, 64, 1 | limits per job |
| `MAX_JOBS` | 2 | queued or running jobs per direction |
| `NUDGE_MIN` | 30 | idle minutes before an agent is prompted again |
| `LEAD_CLUSTER` | set by the first `interns/bin/host` | the one cluster that runs the lead |

Other agents:

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

Agents run without permission prompts. The job gate and the one-branch-per-agent
layout are what keep them in bounds.

`interns/ri.local.conf` is gitignored and holds settings for one cluster: the
host partition, and optionally `SCRATCH` or any sbatch input variable such as
`SBATCH_ACCOUNT`.

## Layout

```
interns/
  README.md      goal, conventions, optional baselines, resources
  AGENTS.md      rules the agents follow
  ri.conf        configuration
  directions/    your briefs
  experiments/   the agents' reports
  runs/          the agents' run logs
  bin/           host, submit, attach, news, open
```

## License

MIT
