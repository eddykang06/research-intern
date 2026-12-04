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
trap 'tmux -L my-project-v2 kill-server 2>/dev/null || :; rm -rf "$T"' EXIT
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
grep -qx 'NAME=my-project-v2' interns/ri.conf || fail "install did not set a clean NAME"
grep -qx '.wt/' .gitignore || fail "install did not update .gitignore"
git add -A && git commit -q -m install
# Reinstall replaces the toolkit's files and keeps the project's. ghost is the
# lead's notes to a direction with no brief, written like an active brief: it
# must never be treated as one.
mkdir interns/lead; sed 's/status: paused/status: active/' interns/directions/_example.md > interns/lead/ghost.md
for f in interns/AGENTS.md interns/templates/experiment.md interns/README.md interns/ri.conf interns/directions/_example.md interns/lead/ghost.md; do echo "# local edit" >> "$f"; done
git add -A && git commit -q -m "local edits"
"$SRC/install" > /dev/null || fail "reinstall failed"
for f in AGENTS.md templates/experiment.md; do cmp -s "interns/$f" "$SRC/interns/$f" || fail "reinstall did not replace $f"; done
for f in README.md ri.conf directions/_example.md lead/ghost.md; do tail -n1 "interns/$f" | grep -qx '# local edit' || fail "reinstall overwrote $f"; done
brief() { sed "s/status: paused/status: $2/" interns/directions/_example.md > "interns/directions/$1.md"; }
brief demo active; brief two 'active  '; brief 'Not a name' active; brief typo Active
git add -A && git commit -q -m setup && git push -q origin main

echo | interns/bin/host > /dev/null
grep -qx 'HOST_PARTITION=long' interns/ri.local.conf || fail "host did not pick the longest partition"
git show origin/main:interns/ri.conf | grep -qx 'LEAD_CLUSTER=test' || fail "host did not claim the lead for its cluster"

# Host cycles with a dummy agent: the lead and active briefs start and a
# successor is queued; pausing or deleting a brief stops its agent; an agent
# that exits starts fresh until it has been seen running, and resumes after.
# agents.log records each launch.
for a in START RESUME; do
  # shellcheck disable=SC2016  # expands in the agent's shell, not here
  printf 'AGENT_%s="echo %s \\$RI_DIRECTION >> %s/agents.log; sleep 600 #"\n' $a ${a,,} "$T"
done >> interns/ri.local.conf
cycle() {
  SLURM_JOB_ID=7 interns/bin/host.sbatch > "$T/host.log" 2>&1 & local pid=$!
  for _ in $(seq 50); do grep -q "$1" "$T/host.log" && break; sleep 0.2; done
  kill "$pid"
}
up() { tmux -L my-project-v2 has-session -t "=$1" 2>/dev/null; }
launches() {  # launches <n>: agents.log once it has n lines
  for _ in $(seq 50); do (( $(cat "$T/agents.log" 2>/dev/null | wc -l) >= $1 )) && break; sleep 0.2; done
  cat "$T/agents.log"
}
cycle "typo.md"   # the last brief listed
for s in lead demo two; do up $s || fail "host did not start $s"; done
up ghost && fail "host started an agent for the lead's notes"
grep -q ghost "$T/host.log" && fail "host read the lead's notes as a brief"
grep -q afterany:7 "$T/sbatch.log" || fail "host did not queue a successor"
grep -q "wrap exec bash $PWD/interns/bin/host.sbatch" "$T/sbatch.log" || fail "host job does not run host.sbatch from disk"
grep -q usage "$T/host.log" && fail "host tried to open a brief with an invalid name"
grep -q "ignoring interns/directions/Not a name.md" "$T/host.log" || fail "host did not report a brief with an invalid name"
grep -q "ignoring interns/directions/typo.md: status is 'Active'" "$T/host.log" || fail "host did not report an unknown status"
grep -q "ignoring.*_example" "$T/host.log" && fail "host reported the example brief"
[[ $(launches 3 | sort) == $'start demo\nstart lead\nstart two' ]] || fail "first launches were not fresh starts"
brief demo paused; git rm -q interns/directions/two.md
git commit -qam "pause demo, delete two" && git push -q origin main
tmux -L my-project-v2 send-keys -t =lead: C-c
cycle "stopped two"
if up demo || up two; then fail "pausing or deleting a brief did not stop its agent"; fi
grep -q "lead had exited" "$T/host.log" || fail "host did not notice the lead exit"
up lead || fail "host did not relaunch the lead"
[[ $(launches 4 | tail -n1) == "start lead" ]] || fail "a lead never seen running was not started fresh"

# An update pulled from origin reloads the running host in place: the lead keeps
# running, and the reloaded host acts on the same update (demo active again).
# An update with a syntax error is not loaded.
update() {  # update <shell command>: run it in a fresh clone, commit, push
  git clone -q "$T/origin.git" "$T/u" && (cd "$T/u" && eval "$1" && git commit -qam update && git push -q) && rm -rf "$T/u"
}
update 'echo "# updated" >> interns/bin/submit; sed -i "s/status: paused/status: active/" interns/directions/demo.md'
n=$(grep -c afterany "$T/sbatch.log")
pane() { tmux -L my-project-v2 list-panes -t "=$1:" -F '#{pane_pid}'; }
lead=$(pane lead)
cycle "started demo"
[[ $(pane lead) == "$lead" ]] || fail "reload restarted the lead's process"
grep -q "reloading" "$T/host.log" || fail "host did not reload after an update"
[[ $(grep -c afterany "$T/sbatch.log") == $((n+1)) ]] || fail "reload queued another successor"
[[ $(launches 5 | tail -n1) == "start demo" ]] || fail "reload relaunched an agent: $(tail -n2 "$T/agents.log")"
update 'echo "if" >> interns/bin/host.sbatch'
cycle "not reloading"
grep -q "not reloading" "$T/host.log" || fail "host loaded an update with a syntax error"
if ! up lead || ! up demo; then fail "a broken update stopped the agents"; fi
update "sed -i '\$d' interns/bin/host.sbatch"; git pull -q

# Both agents have now been seen running, so after an exit they resume.
for s in lead demo; do tmux -L my-project-v2 send-keys -t "=$s:" C-c; done
cycle "started demo"
[[ $(launches 7 | tail -n2 | sort) == $'resume demo\nresume lead' ]] || fail "agents seen running were not resumed: $(tail -n2 "$T/agents.log")"

# A brief whose branch already exists (opened on another cluster, or before a
# fresh clone) is not opened again unless it is pinned to this cluster; then its
# branch is checked out and its agent starts fresh, also after .wt/ is lost.
git push -q origin main:refs/heads/agent/taken
brief taken active; git add -A && git commit -q -m taken && git push -q origin main
cycle "cannot open taken"
grep -q "cannot open taken: branch agent/taken already exists; to resume it here, set cluster: test" "$T/host.log" || fail "host did not report an open failure"
sed -i 's/^cluster:$/cluster: test/' interns/directions/taken.md; git commit -qam pin && git push -q origin main
cycle "started taken"
[[ $(git -C .wt/taken branch --show-current) == agent/taken ]] || fail "open did not check out the existing branch"
[[ $(launches 8 | tail -n1) == "start taken" ]] || fail "a reopened direction did not start fresh"
tmux -L my-project-v2 kill-session -t =taken; rm -rf .wt/taken
cycle "started taken"
up taken || fail "a direction whose worktree was lost was not reopened"
[[ $(launches 9 | wc -l) == 9 ]] || fail "a reopened direction launched more than once"
tmux -L my-project-v2 kill-session -t =taken
git rm -q interns/directions/taken.md && git commit -q -m untaken && git push -q origin main

CLUSTER=elsewhere cycle "stopped lead"   # a second cluster runs no lead
up lead && fail "a cluster other than LEAD_CLUSTER kept the lead"
[[ $(launches 9 | wc -l) == 9 ]] || fail "a cluster other than LEAD_CLUSTER launched an agent"

cd .wt/demo
[[ -f interns/experiments/demo/README.md ]] || fail "open did not create the report"

job() { printf '#!/bin/bash\n'; tr '|' '\n' <<< "$1" | sed 's/^/#SBATCH /'; }   # | separates header lines
job "--time=1:00:00|--mem=8G" > ok.sbatch
DESC=ok interns/bin/submit ok.sbatch | grep -q 'submitted 42' || fail "submit refused a valid job"
# Trailing comments are not options; a GPU count is read from any gpu[:type][:count] entry.
for h in "--time=60  # not -t 13:00:00 nor --time=99999|--mem=8G # peak 5G" "--time=60|--mem=8G|--gres=gpu:1,vram:48G" \
         "--time=60|--mem=8G|--gres=gpu:l40s:1" "--time=60|--mem=8G|--gres=vram:48G,gpu:1" "--time=60|--mem=8G|--gres=gpu"; do
  job "$h" > ok.sbatch; DESC=ok interns/bin/submit ok.sbatch > /dev/null 2>&1 || fail "submit refused: $h"
done
SBATCH_TIMELIMIT=13:00:00 DESC=ok interns/bin/submit ok.sbatch > /dev/null
grep -q 13:00:00 "$T/sbatch.log" && fail "submit passed SBATCH_TIMELIMIT through"
bad() { if DESC=x interns/bin/submit bad.sbatch > /dev/null 2>&1; then fail "submit accepted: $1"; fi; }
for h in "--mem=8G" "--time=13:00:00|--mem=8G" "--time=60|--mem=100G" "--time=60|--mem=8G|--array=1-2" \
         "--time=0|--mem=8G" "--time=60|--mem=0" "--time=60|--mem=8G --time=13:00:00" "--time=13:00:00 # 1 h|--mem=8G" \
         "--time=60|--mem=8G|--gres=gpu:2,vram:48G" "--time=60|--mem=8G|--gres=gpu:l40s:2" "--time=60|--mem=8G|--gres=vram:48G,gpu:2" \
         "--time=60|--mem=8G|--gres=gpu:1:x"; do
  job "$h" > bad.sbatch; bad "$h"
done
{ job "--time=13:00:00|--mem=8G"; echo hostname; echo "#SBATCH --time=60"; } > bad.sbatch; bad "#SBATCH after a command"
echo MAX_GPUS=0 >> "$T/My_Project.v2/interns/ri.local.conf"   # a gpu without a count is one GPU
for g in gpu gpu:l40s; do job "--time=60|--mem=8G|--gres=$g" > bad.sbatch; bad "--gres=$g with MAX_GPUS=0"; done
sed -i '$d' "$T/My_Project.v2/interns/ri.local.conf"
interns/bin/news | grep -q 'full text' || fail "news printed nothing on first run"
[[ -z $(interns/bin/news) ]] || fail "news repeated itself"

# The lead's notes reach the one direction they are for: in full the first
# time, then as diffs, alongside the human's brief edits; deleting them is
# silent, and notes written again come in full.
push() {  # push <message> <shell command>: run it in the main checkout, commit, push
  (cd "$T/My_Project.v2" && git pull -q --rebase && eval "$2" && git add -A interns && git commit -q -m "$1" && git push -q origin main)
}
note() { printf '%s\n' "$2" >> "interns/lead/$1.md"; }
news() { out=$(interns/bin/news); }
has() { grep -qF -- "$1" <<< "$out" || fail "$2: news printed: $out"; }
hasnt() { if grep -qF -- "$1" <<< "$out"; then fail "$2: news printed: $out"; fi; }
push "note two" 'note two "only for two"'
news; [[ -z $out ]] || fail "news showed another direction's notes: $out"
push "note demo" 'note demo "use 5 seeds"'
news; has "### interns/lead/demo.md (full text)" "the first notes were not shown in full"; has "use 5 seeds" "the notes' text was missing"
hasnt "only for two" "news leaked another direction's notes"; hasnt interns/directions "news showed an unchanged brief"
push "note and brief" 'note demo "drop alpha 10"; echo "Also try lasso." >> interns/directions/demo.md'
news; has "+drop alpha 10" "an edit to the notes was not shown as a diff"; hasnt "(full text)" "an edit was shown in full"
has "+Also try lasso." "a brief edit pushed with the notes was missing"
news; [[ -z $out ]] || fail "news repeated the notes: $out"
push "unnote" 'git rm -q interns/lead/demo.md'
news; [[ -z $out ]] || fail "news reported deleted notes: $out"
push "renote" 'note demo "start over"'
news; has "### interns/lead/demo.md (full text)" "notes written again were not shown in full"; hasnt "use 5 seeds" "old notes came back"

echo "smoke test passed"
