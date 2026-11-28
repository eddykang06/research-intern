#!/usr/bin/env bash
#SBATCH --job-name=ri-agent-host
#SBATCH --cpus-per-task=2
#SBATCH --mem=3G
#SBATCH --output=ri-agent-host-%j.out
#SBATCH --signal=B:USR1@600
#
# ri-agent-host: keeps one tmux session, ri, running Claude in this repo, for
# developing research-intern itself; not part of the toolkit.
# Submit from the repo root:
#   sbatch --partition=<long> --time=<limit> dev/host.sbatch
# Ten minutes before the time limit it queues its successor, which starts once
# this job ends, with the same partition and time limit; Claude resumes its
# conversation with `claude --continue`.
# `scancel` stops it for good.
set -uo pipefail
unset TMUX
cd "$SLURM_SUBMIT_DIR"

others=$(squeue -h -u "$USER" -n ri-agent-host -t RUNNING -o %i | grep -vx "$SLURM_JOB_ID" || true)
[[ -z "$others" ]] || { echo "another ri-agent-host is already running: $others" >&2; exit 1; }
hostname > "$HOME/.ri-agent-host"
limit=$(squeue -h -j "$SLURM_JOB_ID" -o %l)
trap 'sbatch --partition="$SLURM_JOB_PARTITION" --time="$limit" --dependency=afterany:$SLURM_JOB_ID dev/host.sbatch; exit 0' USR1

CLAUDE="claude --dangerously-skip-permissions"
while true; do
  if ! tmux has-session -t =ri 2>/dev/null; then
    pane=$(tmux new-session -d -P -F '#{pane_id}' -s ri -c "$PWD")
    tmux send-keys -t "$pane" "$CLAUDE --continue || $CLAUDE" C-m
  fi
  sleep 300 & wait $!
done
