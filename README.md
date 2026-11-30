# research-interns

[![ci](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml/badge.svg)](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Run your research directions as coding agents on a Slurm cluster.

You write a short markdown file for each research direction you want to explore. Each
file gets an agent on its own git branch, running in a persistent tmux session that stays
alive on a CPU job. The agent writes code for your experiments, submits jobs through a gate
that enforces your compute limit, and keeps a short status report on its branch. You talk to a
single lead agent that tracks each direction.

The setup works with any terminal agent (Claude Code, Codex, Gemini CLI, etc) and
needs only bash, tmux, git and Slurm.

## Install

From your project's repo:

```bash
git clone --depth 1 https://github.com/eddykang06/research-interns ~/research-interns
~/research-interns/install
git add research .gitignore && git commit -m "Add research-interns" && git push
```

Then, on the cluster, in a clone of the project:

```bash
research/bin/host
```

The first run asks which partition the host job should use and remembers it.

Fill in `research/README.md` with your goal, conventions, baselines and any
resources the agents should use, such as an Overleaf project or a Hugging Face
repo (log in to those once per cluster, e.g. `hf auth login`).

## Usage

To start a direction, copy `research/directions/_example.md` to
`research/directions/<slug>.md`, write the brief, set `status: active` and
push. An agent picks it up within a minute. Set `status: paused` to stop
it. Edits to a brief or to `research/README.md` reach the agent as a diff at
its next turn.

```bash
research/bin/attach lead               # talk to the lead
research/bin/attach <slug>             # talk to one agent
research/bin/tell <slug|all> "<msg>"   # send a message
research/bin/peek <slug>               # read the end of its screen
```

To leave a session, detach with `Ctrl-b d`; an agent that exits is restarted. Add
`cluster: <name>` to a brief to run it on one cluster only.

To update, rerun `install` and push, then run `git pull && research/bin/host`
on the cluster. That replaces the host job; agents resume where they left off.
The host job keeps a successor queued, so it comes back after a time limit or a
node failure. To stop it, `scancel -n <NAME>-host`.

Briefs and notes are plain markdown, so any editor works as long as you push
your edits. Obsidian works well: open the project folder as a vault, and the
Obsidian Git plugin pulls and pushes for you on a timer.

## Configuration

`research/ri.conf` is committed and shared by every cluster:

| Key | Default | Meaning |
|---|---|---|
| `AGENT_START`, `AGENT_RESUME` | Claude Code | how to start or resume an agent |
| `MAX_MINUTES`, `MAX_MEM_GB`, `MAX_GPUS` | 720, 64, 1 | limits per job |
| `MAX_JOBS` | 2 | queued or running jobs per direction |
| `NUDGE_MIN` | 30 | idle minutes before an agent is prompted again |

Other agents:

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

Agents run without permission prompts. The job gate and the one-branch-per-agent
layout are what keep them in bounds.

`research/ri.local.conf` is gitignored and holds settings for one cluster: the
host partition, and optionally `SCRATCH` or any sbatch input variable such as
`SBATCH_ACCOUNT`.

## Layout

```
research/
  README.md      goal, conventions, baselines, resources
  AGENTS.md      rules the agents follow
  ri.conf        configuration
  directions/    your briefs
  experiments/   the agents' reports
  runs/          the agents' run logs
  bin/           host, submit, attach, tell, peek, news, open
```

## License

MIT
