#!/usr/bin/env bash
# tests/upgrade.sh: updates a project installed by each earlier release (git
# tags; CI needs fetch-depth: 0) to this checkout, with a fake Slurm and a dummy
# agent, and checks that the update loses nothing of the project's: install
# refuses uncommitted changes, keeps the project's files, replaces the
# toolkit's, migrates old layouts, is idempotent and revertible, and the host
# then runs the project's directions, keeping each agent's work. For the latest
# release it also updates under a running host, whose agents must keep running.
set -euo pipefail

SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
unset TMUX   # else tmux ignores TMUX_TMPDIR and uses the caller's server
export HOME=$T PATH="$T/fake:$PATH" TMUX_TMPDIR=$T
cleanup() {  # host jobs and every tmux server of the test, then its files
  local s; pkill -f "$T/" || :
  for s in "$T"/tmux-*/*; do tmux -S "$s" kill-server 2>/dev/null || :; done
  rm -rf "$T"
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir "$T/fake" "$T/rel"
# shellcheck disable=SC2016  # expands in the fake, not here
printf '#!/bin/sh\necho "$@" >> "$HOME/sbatch.log"; echo 42\n' > "$T/fake/sbatch"
printf '#!/bin/sh\necho "ClusterName = test"\n' > "$T/fake/scontrol"
printf '#!/bin/sh\nprintf "long 7-00:00:00\\n"\n' > "$T/fake/sinfo"
printf '#!/bin/sh\n' > "$T/fake/squeue"
chmod +x "$T"/fake/*
git config --global user.name test; git config --global user.email test@example.com
git config --global advice.detachedHead false

VERSION=$(git -C "$SRC" describe --tags --always --dirty)
RELEASES=$(git -C "$SRC" tag -l 'v*' --no-contains HEAD --sort=v:refname)
[[ -n $RELEASES ]] || fail "no earlier release tags (in CI, check out with fetch-depth: 0)"

wait_for() {  # wait_for <file> <pattern>: up to 80s, past one 30s host cycle
  for _ in $(seq 400); do grep -q -- "$2" "$1" 2>/dev/null && return; sleep 0.2; done
  fail "timed out waiting for '$2' in $1: $(tail -n5 "$1" 2>/dev/null)"
}
sums() { (cd "$1" && find . -path ./.git -prune -o -type f -print0 | sort -z | xargs -0 cksum); }  # every file, with content
project() {  # project <name>: a bare origin and a clone with some code of its own; cd into it
  git init -q --bare -b main "$T/$1.git"
  git clone -q "$T/$1.git" "$T/$1" 2>/dev/null && cd "$T/$1"
  mkdir src && echo "print('train')" > src/train.py && echo "data/" > .gitignore
  git add -A && git commit -q -m init && git push -q origin main
}
agents() {  # agents <dir>: dummy agent commands that log each launch, for ri.local.conf
  local a
  # shellcheck disable=SC2016  # expands in the agent's shell, not here
  for a in START RESUME; do printf 'AGENT_%s="echo %s \\$RI_DIRECTION >> %s/agents.log; sleep 600 #"\n' $a "${a,,}" "$T"; done >> "$1/ri.local.conf"
}
pane() { tmux -L "$1" list-panes -t "=$2:" -F '#{pane_pid}' 2>/dev/null; }   # pane <server> <session>

# Install each release, live with it, then update to this checkout.
for rel in $RELEASES; do
  git -C "$SRC" archive --prefix="$rel/" "$rel" | tar -x -C "$T/rel"
  D=interns; [[ -d $T/rel/$rel/interns ]] || D=research   # where the release installs
  project "p-$rel"; P=$PWD
  "$T/rel/$rel/install" > /dev/null
  NAME=$(sed -n 's/^NAME=//p' "$D/ri.conf")
  sed 's/status: paused/status: active/' "$D/directions/_example.md" > "$D/directions/demo.md"
  mkdir -p "$D/lead" && echo "use 5 seeds" > "$D/lead/demo.md"
  echo "Goal: our own." >> "$D/README.md"
  sed -i 's/^MAX_JOBS=.*/MAX_JOBS=5/' "$D/ri.conf"
  echo "SCRATCH=$T/scratch" > "$D/ri.local.conf"; agents "$D"
  git add -A && git commit -q -m "project setup" && git push -q origin main
  git check-ignore -q "$D/ri.local.conf" || fail "$rel: ri.local.conf is not ignored"

  # The release opens a direction and its agent commits work on its branch.
  "$D/bin/open" demo > /dev/null
  (cd .wt/demo && echo '{"seed": 1, "loss": 0.5}' >> "$D/runs/demo.jsonl" && echo "x = 1" > src/agent.py \
    && git add -A && git commit -q -m "demo: first run" && git push -q)
  work=$(git -C .wt/demo rev-parse HEAD)

  # Uncommitted changes in the toolkit's folder block the update and are left as they were.
  for dirt in "echo x >> $D/AGENTS.md" "echo x > $D/directions/new.md" "echo x >> $D/README.md && git add $D/README.md" \
              "git rm -q $D/templates/experiment.md" "rm $D/directions/demo.md"; do
    eval "$dirt"; before=$(sums .)
    if out=$("$SRC/install" 2>&1); then fail "$rel: install ran over uncommitted changes ($dirt)"; fi
    grep -q "commit or stash" <<< "$out" || fail "$rel: unclear refusal: $out"
    [[ $(sums .) == "$before" ]] || fail "$rel: a refused install changed files ($dirt)"
    git reset -q --hard && git clean -qfd -- "$D"
  done
  echo "# mine" >> src/train.py   # outside interns/: never blocks, never touched
  before=$(git rev-parse 'HEAD^{tree}')
  keep() { for f in README.md directions/demo.md lead/demo.md ri.local.conf; do cksum < "$D/$f"; done; cksum < src/train.py; }
  kept=$(keep); conf=$(sed 's#research/#interns/#g' "$D/ri.conf")

  out=$("$SRC/install") || fail "$rel: update failed: $out"
  grep -qF "from an earlier version to $VERSION" <<< "$out" || fail "$rel: update did not report versions: $out"
  grep -qF "interns/VERSION" <<< "$out" || fail "$rel: update did not list what changed: $out"
  D=interns
  [[ ! -e research ]] || fail "$rel: research/ is left over"
  [[ $(keep) == "$kept" ]] || fail "$rel: update changed the project's files"
  [[ $(cat "$D/ri.conf") == "$conf" ]] || fail "$rel: update changed ri.conf beyond its paths: $(diff <(echo "$conf") "$D/ri.conf")"
  grep -q '^MAX_JOBS=5$' "$D/ri.conf" || fail "$rel: lost a config value"
  for f in bin AGENTS.md templates; do diff -r "$SRC/interns/$f" "$D/$f" > /dev/null || fail "$rel: $f is not this version's"; done
  [[ $(cat "$D/VERSION") == "$VERSION" ]] || fail "$rel: VERSION is $(cat "$D/VERSION")"
  git check-ignore -q "$D/ri.local.conf" || fail "$rel: ri.local.conf is no longer ignored"
  grep -q research .gitignore && fail "$rel: .gitignore still names research/"
  [[ $(git status --porcelain -- src) == " M src/train.py" ]] || fail "$rel: update touched the project's code"

  git checkout -q src/train.py && git add -A && git commit -q -m update
  out=$("$SRC/install") || fail "$rel: a second install failed: $out"
  grep -qF "from $VERSION to $VERSION" <<< "$out" || fail "$rel: a second install did not read VERSION: $out"
  [[ -z $(git status --porcelain -- interns .gitignore) ]] || fail "$rel: a second install changed: $(git status --short)"
  git revert --no-edit HEAD > /dev/null
  [[ $(git rev-parse 'HEAD^{tree}') == "$before" ]] || fail "$rel: reverting the update did not restore the project"
  git revert --no-edit HEAD > /dev/null; git push -q origin main   # update again, and share it

  # A new host job, started after the update, runs the release's direction: the
  # agent's branch takes the update, old toolkit files gone, and keeps all its
  # work (a v0.1 agent's note and runs stay under research/: git moves no new subfolders).
  (SLURM_JOB_ID=7 "$P/interns/bin/host.sbatch" > "$T/host.log" 2>&1 &)
  wait_for "$T/host.log" "started demo"
  pkill -f "$P/interns/bin/host.sbatch" || true
  git -C .wt/demo merge-base --is-ancestor "$work" HEAD || fail "$rel: the agent's commits were lost"
  diff -r "$SRC/interns/bin" .wt/demo/interns/bin > /dev/null || fail "$rel: the agent's worktree did not take the update"
  [[ ! -e .wt/demo/research/bin ]] || fail "$rel: the agent's worktree kept the old toolkit"
  A=.wt/demo/$( [[ -d $T/rel/$rel/interns ]] && echo interns || echo research )
  [[ -f $A/experiments/demo/README.md && -f .wt/demo/src/agent.py ]] || fail "$rel: the agent's files were lost"
  grep -q '"seed": 1' "$A/runs/demo.jsonl" || fail "$rel: the agent's run log was lost"
  tmux -L "$NAME" kill-server
  cd "$T"
done

# Under a running host: the latest release's host, with its lead and a direction
# running, pulls an update pushed from another clone and reloads into this
# version; the agents keep running and the new host starts new directions.
rel=$(tail -n1 <<< "$RELEASES")
if [[ -d $T/rel/$rel/interns ]]; then
  project live; P=$PWD
  "$T/rel/$rel/install" > /dev/null
  NAME=$(sed -n 's/^NAME=//p' interns/ri.conf)
  sed 's/status: paused/status: active/' interns/directions/_example.md > interns/directions/demo.md
  git add -A && git commit -q -m setup && git push -q origin main
  echo | interns/bin/host > /dev/null; agents interns
  : > "$T/agents.log"
  (SLURM_JOB_ID=7 "$P/interns/bin/host.sbatch" > "$T/host.log" 2>&1 &)
  wait_for "$T/host.log" "started demo"; wait_for "$T/agents.log" "start demo"
  lead=$(pane "$NAME" lead) demo=$(pane "$NAME" demo)
  [[ -n $lead && -n $demo ]] || fail "live: the release's host did not start its agents"

  git clone -q "$T/live.git" "$T/live2" && cd "$T/live2"
  "$SRC/install" > /dev/null
  sed 's/status: paused/status: active/' interns/directions/_example.md > interns/directions/two.md
  git add -A && git commit -q -m "update, and a new direction" && git push -q
  wait_for "$T/host.log" "reloading"; wait_for "$T/host.log" "started two"; wait_for "$T/agents.log" "start two"
  [[ $(pane "$NAME" lead) == "$lead" && $(pane "$NAME" demo) == "$demo" ]] || fail "live: the update restarted running agents"
  [[ $(grep -c "start\|resume" "$T/agents.log") == 3 ]] || fail "live: agents relaunched: $(cat "$T/agents.log")"
  [[ $(cat "$P/interns/VERSION") == "$VERSION" ]] || fail "live: the host's checkout did not take the update"
  grep -q "not reloading" "$T/host.log" && fail "live: the host refused the update"
  pkill -f "$P/interns/bin/host.sbatch" || true
  tmux -L "$NAME" kill-server
  cd "$T"
fi

# Fresh installs: a folder named research/ that is not v0.1's is left alone, as
# is v0.1's research/ once interns/ exists; a copy without git reports its version as unknown.
project fresh
mkdir research && echo "notes" > research/ri.conf && echo "# research-intern project config" > research/other
git add -A && git commit -q -m "our research folder"
out=$("$SRC/install") || fail "fresh install failed: $out"
grep -qF "Installed research-interns $VERSION" <<< "$out" || fail "fresh install did not report its version: $out"
[[ $(cat research/ri.conf) == notes && -f research/other ]] || fail "install touched a research/ folder of the project's"
git add -A && git commit -q -m install
rm -rf research && "$T/rel/$(head -n1 <<< "$RELEASES")/install" > /dev/null 2>&1 || true
if [[ -d research ]]; then
  git add -A && git commit -q -m "an old install too"
  "$SRC/install" > /dev/null || fail "update with both research/ and interns/ failed"
  [[ -d research ]] || fail "install moved research/ although interns/ exists"
fi
mkdir "$T/copy" && cp -R "$SRC/install" "$SRC/interns" "$T/copy/"
project nogit; "$T/copy/install" > /dev/null
[[ $(cat interns/VERSION) == unknown ]] || fail "a copy without git did not report an unknown version"

echo "upgrade test passed ($(wc -w <<< "$RELEASES") releases)"
