#!/usr/bin/env bash
# host.sbatch: the host job. Submit it with research/bin/host, which sets its
# name, partition, time and resources from the config.
#
# It keeps the lead agent in tmux session $NAME-lead, in the main checkout, and
# relaunches any agent that has exited to its shell.
# Every 30 seconds it fast-forwards the main checkout to origin/$BASE, then for
# each brief research/directions/<slug>.md with `status: active` meant for this
# cluster, makes sure tmux session $NAME-<slug> runs the agent in .wt/<slug>
# (opening the direction first if needed), and retypes $PROMPT if the agent's
# screen has not changed for NUDGE_MIN minutes. Any other agent is stopped:
# its brief was paused, deleted, renamed or moved to another cluster.
# On start it queues its own successor, which runs once this job ends for any
# reason (time limit, node failure, cancellation); agents resume with
# $AGENT_RESUME. `scancel -n $NAME-host` stops both.
set -uo pipefail
unset TMUX
. research/bin/lib.sh
CYCLE=30   # seconds
: "${CLUSTER:=$(scontrol show config | awk '$1 == "ClusterName" {print $3}')}"

others=$(squeue -h -u "$USER" -n "$NAME-host" -t RUNNING -o %i | grep -vx "$SLURM_JOB_ID" || true)
[[ -z $others ]] || die "another $NAME-host is already running: $others"
mkdir -p "$(dirname "$HOSTFILE")" && hostname > "$HOSTFILE"
[[ -n $(squeue -h -u "$USER" -n "$NAME-host" -t PENDING -o %i) ]] || host_job "$SLURM_JOB_ID" >/dev/null

field() {  # field <slug> <key>: a frontmatter value of the brief on origin/$BASE
  git show "origin/$BASE:research/directions/$1.md" 2>/dev/null \
    | sed -n "s/^$2:[[:space:]]*//p" | head -n1 | tr -d '\r"'"'" | sed 's/[[:space:]]*$//'
}

launch() {  # launch <slug> <dir> <prompt>: run the agent in tmux session $NAME-<slug>
  local env p
  env="export CLUSTER=$CLUSTER RI_SLUG=$1 RI_MAIN=$(printf %q "$MAIN") RI_SCRATCH=$(printf %q "${SCRATCH:+$SCRATCH/$1}")"
  p=$(printf %q "$3")
  tmux new-session -d -s "$NAME-$1" -n agent -c "$2"
  tmux send-keys -t "=$NAME-$1:agent" "$env; $AGENT_RESUME $p || $AGENT_START $p" C-m
  echo "$(date -u +%FT%TZ) started $NAME-$1"
}

alive() {  # alive <slug>: its agent is running; a session left at a bare shell is removed
  local cmd; cmd=$(tmux list-panes -t "=$NAME-$1:agent" -F '#{pane_current_command}' 2>/dev/null) || return 1
  [[ $cmd != "$(basename "$(tmux show -gv default-shell)")" ]] && return
  tmux kill-session -t "=$NAME-$1"; echo "$(date -u +%FT%TZ) $NAME-$1 had exited"; return 1
}

start() {
  local s=$1 wt="$WT/$1"
  alive "$s" && return
  [[ -d $wt ]] || "$RI_BIN/open" "$s" || return
  git -C "$wt" merge -q --no-edit "origin/$BASE" || git -C "$wt" merge --abort
  launch "$s" "$wt" "$PROMPT"
}

nudge() {
  local s=$1 f="$WT/.idle-$1" now old="" n=0
  (( NUDGE_MIN > 0 )) || return
  now=$(tmux capture-pane -p -t "=$NAME-$s:agent" | cksum | tr ' ' _)
  [[ -f $f ]] && read -r old n < "$f"
  if [[ $now == "$old" ]]; then n=$(( n + CYCLE )); else n=0; fi
  if (( n >= NUDGE_MIN * 60 )); then "$RI_BIN/tell" "$s" "$PROMPT" >/dev/null; n=0; echo "$(date -u +%FT%TZ) nudged $s"; fi
  echo "$now $n" > "$f"
}

while true; do
  alive lead || launch lead "$MAIN" "You are the lead agent. Read research/AGENTS.md and follow it."
  timeout 60 git fetch -q origin   # a hung fetch must not stall the loop
  git merge -q --ff-only "origin/$BASE" 2>/dev/null
  active=" lead "
  while read -r f; do
    s=$(basename "$f" .md)
    [[ $f == *.md && $s =~ ^[a-z0-9][a-z0-9-]*$ ]] || continue
    c=$(field "$s" cluster)
    [[ (-z $c || $c == "$CLUSTER") && $(field "$s" status) == active ]] || continue
    active+="$s "
    start "$s" && nudge "$s"
  done < <(git ls-tree --name-only "origin/$BASE" research/directions/)
  for s in $(tmux ls -F '#S' 2>/dev/null | sed -n "s/^$NAME-//p"); do
    [[ $active == *" $s "* ]] || { tmux kill-session -t "=$NAME-$s"; echo "$(date -u +%FT%TZ) stopped $NAME-$s"; }
  done
  sleep "$CYCLE" & wait $!
done
