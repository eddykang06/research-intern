#!/usr/bin/env bash
# tests/smoke.sh: installs into a scratch project with a fake Slurm and checks
# the parts that need no cluster: install, host's first-run setup, open, submit
# and news. Run from anywhere; exits non-zero on the first failure.
set -euo pipefail

SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T PATH="$T/fake:$PATH"
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir "$T/fake"
printf '#!/bin/sh\necho 42\n' > "$T/fake/sbatch"
printf '#!/bin/sh\nprintf "short 12:00:00\\nlong* 7-00:00:00\\n"\n' > "$T/fake/sinfo"
printf '#!/bin/sh\n' > "$T/fake/squeue"
chmod +x "$T"/fake/*

git config --global user.name test; git config --global user.email test@example.com
git init -q --bare -b main "$T/origin.git"
git clone -q "$T/origin.git" "$T/My_Project" 2>/dev/null
cd "$T/My_Project"
git commit -q --allow-empty -m init && git push -q origin main

"$SRC/install" > /dev/null
grep -qx 'NAME=my-project' research/ri.conf || fail "install did not set NAME"
grep -qx '.wt/' .gitignore || fail "install did not update .gitignore"
sed 's/status: paused/status: active/' research/directions/_example.md > research/directions/demo.md
git add -A && git commit -q -m setup && git push -q origin main

echo | research/bin/host > /dev/null
grep -qx 'HOST_PARTITION=long' research/ri.local.conf || fail "host did not pick the longest partition"

research/bin/open demo > /dev/null
cd .wt/demo
[[ -f research/experiments/demo/README.md ]] || fail "open did not create the report"

job() { printf '#!/bin/bash\n'; printf '#SBATCH %s\n' "$@"; }
job --time=1:00:00 --mem=8G > ok.sbatch
DESC=ok research/bin/submit ok.sbatch | grep -q 'submitted 42' || fail "submit refused a valid job"
for bad in "--mem=8G" "--time=13:00:00 --mem=8G" "--time=60 --mem=100G" "--time=60 --mem=8G --array=1-2"; do
  # shellcheck disable=SC2086
  job $bad > bad.sbatch
  if DESC=x research/bin/submit bad.sbatch > /dev/null 2>&1; then fail "submit accepted: $bad"; fi
done
research/bin/news | grep -q 'full text' || fail "news printed nothing on first run"
[[ -z $(research/bin/news) ]] || fail "news repeated itself"

echo "smoke test passed"
