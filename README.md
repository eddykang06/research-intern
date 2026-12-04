<h1 align="center">research-interns</h1>

<p align="center">Run your research ideas as coding agents on a Slurm cluster.</p>

<p align="center">
  <a href="https://github.com/eddykang06/research-interns/releases"><img src="https://img.shields.io/github/v/release/eddykang06/research-interns" alt="release"></a>
  <a href="https://github.com/eddykang06/research-interns/actions/workflows/ci.yml"><img src="https://github.com/eddykang06/research-interns/actions/workflows/ci.yml/badge.svg" alt="ci"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="license: MIT"></a>
</p>

<p align="center">
  <img src="docs/demo.webp" width="100%" alt="Demo: a brief is written in a markdown editor and pushed. On the cluster, interns/bin/host starts the host job. The direction agent writes its first experiment and submits it. The lead suggests two fixes to the brief and makes them, then reports how the direction turned out and checks the result against the run log and the code.">
</p>

For each research direction, you write a short markdown file, a **brief**. Each
brief gets its own agent, in its own git worktree and branch, so agents never
touch your checkout or each other's files. The agents run in tmux sessions kept
alive by one long-running CPU job, the **host job**. Each agent writes the code
for its experiments, submits Slurm jobs through a gate that enforces your
compute limits, and keeps a short **note** on its branch with its status and
results. You talk to one **lead** agent, which follows every direction for you:
it reads their notes and steers them through notes of its own, never by
editing your briefs.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/structure-dark.svg">
    <img src="docs/structure-light.svg" width="100%" alt="You write briefs and push them to GitHub. The host job pulls them every 30 seconds and runs a lead agent and one agent per direction, each in its own git worktree; the lead steers them through their briefs and reads their notes. Direction agents submit Slurm jobs through the submit gate and push notes to their branches. You attach to talk to the lead.">
  </picture>
</p>

The setup works with any terminal agent (Claude Code, Codex, Gemini CLI, ...) and
needs only Slurm, git 2.31+ and [tmux](https://github.com/tmux/tmux/wiki/Installing)
on the cluster. It adds a single folder, `interns/`, to your project repo, while
keeping the project itself unchanged.

## Setup

In your project repo:

```bash
git clone --depth 1 --branch v0.2.0 https://github.com/eddykang06/research-interns ~/research-interns
~/research-interns/install
git add interns .gitignore && git commit -m "Add research-interns" && git push
```

Fill in `interns/README.md`. This is the project notebook every agent follows: the
goal, conventions, and resources (e.g. an Overleaf project, a Hugging Face repo).
Commit and push it. Log in to those services once per cluster (e.g. `hf auth login`).

Then, on the cluster, in an up-to-date clone of the project, run your agent
once (for example `claude`) and accept its first-run prompts, such as trusting
the folder. Log it in with a long-lived token in your shell profile (for Claude
Code, `claude setup-token`), since interactive logins expire. Then start the
host job:

```bash
interns/bin/host
```

The first run asks which partition the host job should use and saves it. The
first run for the project also makes this cluster the one that runs the lead.

## Usage

**Start a direction.** Copy `interns/directions/_example.md` to
`interns/directions/<direction>.md` and describe the question and the first
experiment. Set `status: active` and push. An agent picks up the direction
within a minute. To stop it, set `status: paused`.

**Steer.** Edit a direction's brief or `interns/README.md` and push. The agent
receives the change as a diff at its next turn. The lead steers through
`interns/lead/<direction>.md` instead, and where the two conflict, the agent
follows you.

**Talk to the agents.** On the cluster, run `interns/bin/attach` in the
project's clone to talk to the lead agent. `Ctrl-b s` switches to any other
agent and `Ctrl-b d` detaches. An agent that exits is restarted and resumes its
conversation.

**Several clusters.** Add `cluster: <name>` to a brief to run it on one cluster
only, and start a host job on each cluster. Each project has a single lead, on
the cluster set in `LEAD_CLUSTER` (`interns/ri.conf`). Edit and push it to move
the lead. The lead follows directions on every cluster through git. To move a
direction, change its `cluster:` and push. The new cluster checks out its
branch, and a fresh agent picks up exactly from its note.

**Update.** Pick a version from
[Releases](https://github.com/eddykang06/research-interns/releases), read its
upgrade notes, then run this in your project:

```bash
git -C ~/research-interns fetch -q --depth 1 origin tag <version>
git -C ~/research-interns checkout -q <version>
~/research-interns/install
```

`install` refuses to run over uncommitted changes in `interns/`. It replaces
the toolkit's files (`bin/`, `AGENTS.md`, `templates/`) and keeps yours
(`README.md`, `ri.conf`, `directions/`, `lead/`), so put project rules in
`interns/README.md`, not `AGENTS.md`. Commit and push what it changed: within
a minute each host job reloads itself, and the agents keep running. To undo an
update, revert that commit.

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
  VERSION        the installed release, written by install
  directions/    your briefs
  lead/          the lead's notes to each direction
  templates/     the note template
  bin/           host, attach, submit, news, open
```

Each agent's branch adds its note, `interns/experiments/<direction>/README.md`,
and its run log, `interns/runs/<direction>.jsonl`, one line per run.

## License

MIT
