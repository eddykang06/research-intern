#!/usr/bin/env bash
# host.sbatch: the host job. Submit it with `research/bin/host start`, which sets
# its name, partition, time and resources from the config.
#
# Every 5 minutes it fast-forwards the main checkout to origin/$BASE, then for
# each brief research/directions/<slug>.md meant for this cluster:
#   status: active  -> make sure tmux session $NAME-<slug> runs the agent in
#                      .wt/<slug> (opening the direction first if needed), and
#                      nudge the agent if its screen has sat unchanged for
#                      NUDGE_MIN minutes
#   anything else   -> stop that session if it exists
# Ten minutes before its time limit it queues its successor; agents resume
# with $AGENT_RESUME.
set -uo pipefail
unset TMUX
. research/bin/lib.sh
CYCLE=5   # minutes

others=$(squeue -h -u "$USER" -n "$NAME-host" -t RUNNING -o %i | grep -vx "$SLURM_JOB_ID" || true)
[[ -z $others ]] || die "another $NAME-host is already running: $others"
mkdir -p "$(dirname "$HOSTFILE")" && hostname > "$HOSTFILE"
trap '"$RI_BIN/host" successor "$SLURM_JOB_ID"; exit 0' USR1

field() {  # field <slug> <key>: a frontmatter value of the brief on origin/$BASE
  git show "origin/$BASE:research/directions/$1.md" 2>/dev/null \
    | sed -n "s/^$2:[[:space:]]*//p" | head -n1 | tr -d '\r"'"'"
}

send() {  # send <slug> <text>: type a line into the agent
  tmux send-keys -t "=$NAME-$1:agent" -l "$2" && tmux send-keys -t "=$NAME-$1:agent" Enter
}

start() {
  local s=$1 wt="$WT/$1" sess="$NAME-$1" p env
  tmux has-session -t "=$sess" 2>/dev/null && return
  [[ -d $wt ]] || "$RI_BIN/open" "$s" || return
  git -C "$wt" merge -q --no-edit "origin/$BASE" || git -C "$wt" merge --abort
  tmux new-session -d -s "$sess" -n agent -c "$wt"
  tmux new-window -d -t "=$sess:" -n heartbeat -c "$wt"
  env="export RI_SLUG=$s RI_SCRATCH=$(printf %q "${SCRATCH:+$SCRATCH/$s}")"
  tmux send-keys -t "=$sess:heartbeat" "$env; $(printf %q "$RI_BIN/heartbeat") $s" C-m
  p=$(printf %q "$PROMPT")
  tmux send-keys -t "=$sess:agent" "$env; $AGENT_RESUME $p || $AGENT_START $p" C-m
  echo "$(date -u +%FT%TZ) started $sess"
}

nudge() {  # count minutes the agent's screen has not changed; nudge when idle
  local s=$1 f="$WT/.idle-$1" now old= n=0
  (( NUDGE_MIN > 0 )) || return
  now=$(tmux capture-pane -p -t "=$NAME-$s:agent" | cksum | tr ' ' _)
  [[ -f $f ]] && read -r old n < "$f"
  if [[ $now == "$old" ]]; then n=$(( n + CYCLE )); else n=0; fi
  if (( n >= NUDGE_MIN )); then send "$s" "$PROMPT"; n=0; echo "$(date -u +%FT%TZ) nudged $s"; fi
  echo "$now $n" > "$f"
}

workspace() {  # a VS Code workspace with the main checkout and every worktree
  local out="$WT/$NAME.code-workspace" d
  {
    printf '{"folders": [{"name": "%s", "path": "%s"}' "$BASE" "$MAIN"
    for d in "$WT"/*/; do printf ', {"name": "%s", "path": "%s"}' "$(basename "$d")" "${d%/}"; done
    printf '], "settings": {"files.exclude": {".wt": true}}}\n'
  } > "$out.tmp" && mv "$out.tmp" "$out"
}

shopt -s nullglob
while true; do
  git fetch -q origin
  git merge -q --ff-only "origin/$BASE" 2>/dev/null
  for f in $(git ls-tree --name-only "origin/$BASE" research/directions/); do
    s=$(basename "$f" .md)
    [[ $f == *.md && $s != _* ]] || continue
    c=$(field "$s" cluster)
    [[ -z $c || $c == "$CLUSTER" ]] || continue
    if [[ $(field "$s" status) == active ]]; then
      start "$s" && nudge "$s"
    elif tmux has-session -t "=$NAME-$s" 2>/dev/null; then
      tmux kill-session -t "=$NAME-$s" && echo "$(date -u +%FT%TZ) stopped $NAME-$s"
    fi
  done
  workspace
  sleep $(( CYCLE * 60 )) & wait $!
done
