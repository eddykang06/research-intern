#!/usr/bin/env bash
# tests/smoke.sh: installs into a scratch project with a fake Slurm and a dummy
# agent, and checks install, host's first-run setup, one cycle of the host job
# (lead, start, successor, pause), open, submit and news. Run from anywhere;
# exits non-zero on the first failure.
set -euo pipefail

SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
unset TMUX   # else tmux ignores TMUX_TMPDIR and uses the caller's server
export HOME=$T PATH="$T/fake:$PATH" TMUX_TMPDIR=$T
trap 'tmux -L my-project-v2 kill-server 2>/dev/null; rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir "$T/fake"
# shellcheck disable=SC2016  # expands in the fake, not here
printf '#!/bin/sh\necho "$@" "${SBATCH_TIMELIMIT:-}" >> "$HOME/sbatch.log"; echo 42\n' > "$T/fake/sbatch"
printf '#!/bin/sh\necho "ClusterName = test"\n' > "$T/fake/scontrol"
printf '#!/bin/sh\nprintf "short 12:00:00\\nlong* 7-00:00:00\\n"\n' > "$T/fake/sinfo"
printf '#!/bin/sh\n' > "$T/fake/squeue"
chmod +x "$T"/fake/*

git config --global user.name test; git config --global user.email test@example.com
git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/My_Project.v2" 2>/dev/null
cd "$T/My_Project.v2"
git commit -q --allow-empty -m init && git push -q origin main

"$SRC/install" > /dev/null
grep -qx 'NAME=my-project-v2' research/ri.conf || fail "install did not set a clean NAME"
grep -qx '.wt/' .gitignore || fail "install did not update .gitignore"
"$SRC/install" > /dev/null || fail "reinstall failed"
brief() { sed "s/status: paused/status: $2/" research/directions/_example.md > "research/directions/$1.md"; }
brief demo active; brief two 'active  '; brief 'Not a slug' active
git add -A && git commit -q -m setup && git push -q origin main

echo | research/bin/host > /dev/null
grep -qx 'HOST_PARTITION=long' research/ri.local.conf || fail "host did not pick the longest partition"

# Host cycles with a dummy agent: the lead and active briefs start and a
# successor is queued; pausing or deleting a brief stops its agent; an agent
# that exits is relaunched.
printf 'AGENT_START="sleep 600 #"\nAGENT_RESUME=false\n' >> research/ri.local.conf
cycle() {
  SLURM_JOB_ID=7 research/bin/host.sbatch > "$T/host.log" 2>&1 & local pid=$!
  for _ in $(seq 50); do grep -q "$1" "$T/host.log" && break; sleep 0.2; done
  kill "$pid"
}
up() { tmux -L my-project-v2 has-session -t "=my-project-v2-$1" 2>/dev/null; }
cycle "started my-project-v2-two"
for s in lead demo two; do up $s || fail "host did not start $s"; done
grep -q afterany:7 "$T/sbatch.log" || fail "host did not queue a successor"
grep -q usage "$T/host.log" && fail "host tried to open a brief whose name is not a slug"
brief demo paused; git rm -q research/directions/two.md
git commit -qam "pause demo, delete two" && git push -q origin main
tmux -L my-project-v2 send-keys -t =my-project-v2-lead:agent C-c
cycle "stopped my-project-v2-two"
if up demo || up two; then fail "pausing or deleting a brief did not stop its agent"; fi
grep -q "lead had exited" "$T/host.log" || fail "host did not notice the lead exit"
up lead || fail "host did not relaunch the lead"
research/bin/tell lead "hello lead" > /dev/null && sleep 0.5
research/bin/peek lead | grep -q "hello lead" || fail "tell or peek did not reach the lead"

cd .wt/demo
[[ -f research/experiments/demo/README.md ]] || fail "open did not create the report"

job() { printf '#!/bin/bash\n'; tr '|' '\n' <<< "$1" | sed 's/^/#SBATCH /'; }   # | separates header lines
job "--time=1:00:00|--mem=8G" > ok.sbatch
DESC=ok research/bin/submit ok.sbatch | grep -q 'submitted 42' || fail "submit refused a valid job"
SBATCH_TIMELIMIT=13:00:00 DESC=ok research/bin/submit ok.sbatch > /dev/null
grep -q 13:00:00 "$T/sbatch.log" && fail "submit passed SBATCH_TIMELIMIT through"
bad() { if DESC=x research/bin/submit bad.sbatch > /dev/null 2>&1; then fail "submit accepted: $1"; fi; }
for h in "--mem=8G" "--time=13:00:00|--mem=8G" "--time=60|--mem=100G" "--time=60|--mem=8G|--array=1-2" \
         "--time=0|--mem=8G" "--time=60|--mem=0" "--time=60|--mem=8G --time=13:00:00"; do
  job "$h" > bad.sbatch; bad "$h"
done
{ job "--time=13:00:00|--mem=8G"; echo hostname; echo "#SBATCH --time=60"; } > bad.sbatch; bad "#SBATCH after a command"
research/bin/news | grep -q 'full text' || fail "news printed nothing on first run"
[[ -z $(research/bin/news) ]] || fail "news repeated itself"

echo "smoke test passed"
