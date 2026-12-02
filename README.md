# research-interns

[![ci](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml/badge.svg)](https://github.com/eddykang06/research-interns/actions/workflows/ci.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Run your research directions as coding agents on a Slurm cluster.

For each research direction, you write a short markdown file, a **brief**. Each
brief gets its own agent, in its own git worktree and branch, so agents never
touch your checkout or each other's files. The agents run in tmux sessions kept
alive by one long-running CPU job, the **host job**. Each agent writes the code
for its experiments, submits Slurm jobs through a gate that enforces your
compute limits, and keeps a short **note** on its branch with its status and
results. You talk to one **lead** agent, which follows every direction for you:
it reads their notes and steers them by editing their briefs.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/structure-dark.svg">
    <img src="docs/structure-light.svg" width="100%" alt="You write briefs and push them to GitHub. The host job pulls them every 30 seconds and runs a lead agent and one agent per direction, each in its own git worktree; the lead steers them through their briefs and reads their notes. Direction agents submit Slurm jobs through the submit gate and push notes to their branches. You attach to talk to the lead.">
  </picture>
</p>

It works with any terminal agent (Claude Code, Codex, Gemini CLI, ...) and
needs only bash, tmux, git and Slurm. It adds one folder, `interns/`, to your
project; the project itself is unchanged.

## Setup

In your project's repo:

```bash
git clone --depth 1 https://github.com/eddykang06/research-interns ~/research-interns
~/research-interns/install
git add interns .gitignore && git commit -m "Add research-interns" && git push
```

Fill in `interns/README.md`, the project notebook every agent follows: the
goal, conventions, baselines (optional), and resources such as an Overleaf
project or a Hugging Face repo, then commit and push it. Log in to those
services once per cluster (for example `hf auth login`).

Then, on the cluster, in an up-to-date clone of the project, run your agent
once (for example `claude`) and accept its first-run prompts, such as trusting
the folder; the agents run in this folder and its subfolders, and would stall
on them. Then start the host job:

```bash
interns/bin/host
```

The first run asks which partition the host job should use and saves it. The
first run for the project also makes this cluster the one that runs the lead.

## Usage

**Start a direction.** Copy `interns/directions/_example.md` to
`interns/directions/<direction>.md` (lowercase letters, digits and hyphens),
describe the question and the first experiment, set `status: active` and push.
Its agent starts within a minute. Set `status: paused` and push to stop it.

**Steer.** Edit a brief or `interns/README.md` and push. The agent gets the
change as a diff at its next turn.

**Talk to the agents.** On the cluster, run `interns/bin/attach` in the
project's clone. It opens the lead; `Ctrl-b s` switches to any other agent and
`Ctrl-b d` detaches. An agent that exits is restarted and resumes its
conversation.

**Several clusters.** Add `cluster: <name>` to a brief to run it on one cluster
only, and start a host job on each cluster. A project has a single lead, on the
cluster in `LEAD_CLUSTER` (`interns/ri.conf`); edit and push it to move the
lead. The lead follows directions on every cluster through git. To move a
direction, change its `cluster:` and push; the new cluster checks out its
branch, and a fresh agent picks up from its note.

**Update.** Pull `~/research-interns`, rerun `~/research-interns/install` in
your project, then commit and push. This replaces the toolkit's files
(`bin/`, `AGENTS.md`, `templates/`) and keeps yours (`README.md`, `ri.conf`,
`directions/`), so put project rules in `interns/README.md`, not `AGENTS.md`.
Within a minute the host job pulls the update and reloads itself; the agents
keep running.

**Restart or stop.** The host job keeps a successor queued, so it comes back on
its own after a time limit or node failure. Rerun `interns/bin/host` only to
change the host job's partition, time or resources; it replaces the job, and
the agents resume once the new one starts. To stop everything,
`scancel -n <NAME>-host`.

Briefs and the notebook are plain markdown, so any editor works as long as you
push. Obsidian works well: open the project folder as a vault, and the Obsidian
Git plugin pulls and pushes for you on a timer.

## Configs

`interns/ri.conf` is committed and shared by every cluster:

| Key | Default | Meaning |
|---|---|---|
| `NAME`, `BASE` | set by `install` | short project name; the branch you write briefs on |
| `AGENT_START`, `AGENT_RESUME` | Claude Code | how to start a new agent, or resume one |
| `MAX_MINUTES`, `MAX_MEM_GB`, `MAX_GPUS` | 720, 64, 1 | limits per job |
| `MAX_JOBS` | 2 | queued or running jobs per direction |
| `NUDGE_MIN` | 30 | idle minutes before an agent is prompted again |
| `LEAD_CLUSTER` | set by the first `interns/bin/host` | the one cluster that runs the lead |

Other agents:

| Agent | `AGENT_START` | `AGENT_RESUME` |
|---|---|---|
| Codex CLI | `codex --dangerously-bypass-approvals-and-sandbox` | `codex --dangerously-bypass-approvals-and-sandbox resume --last` |
| Gemini CLI | `gemini --yolo -i` | `gemini --yolo --resume latest -i` |

Agents run without permission prompts. The job gate and one branch per agent
keep them in bounds.

`interns/ri.local.conf` is gitignored and holds one cluster's settings: the
host job's partition and resources (saved by `interns/bin/host`), and
optionally `SCRATCH` for large outputs or any sbatch input variable such as
`SBATCH_ACCOUNT`.

## Layout

```
interns/
  README.md      project notebook: goal, conventions, optional baselines, resources
  AGENTS.md      rules every agent follows
  ri.conf        configuration
  directions/    your briefs
  templates/     the note template
  bin/           host, attach, submit, news, open
```

Each agent's branch adds its note, `interns/experiments/<direction>/README.md`,
and its run log, `interns/runs/<direction>.jsonl`, one line per run.

## License

MIT
