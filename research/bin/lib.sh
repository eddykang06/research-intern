# Sourced by every script in research/bin. Finds the main checkout and loads
# research/ri.conf, then research/ri.local.conf (per cluster, gitignored).

RI_BIN=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MAIN=$(cd "$RI_BIN/../.." && cd "$(git rev-parse --git-common-dir)/.." && pwd)

set -a
. "$MAIN/research/ri.conf"
[[ -f "$MAIN/research/ri.local.conf" ]] && . "$MAIN/research/ri.local.conf"
set +a

# ri.conf sets the project keys; these are the per-cluster ones it may omit.
: "${CLUSTER:=}" "${SCRATCH:=}" "${MAIL_USER:=}"
: "${HOST_PARTITION:=}" "${HOST_TIME:=7-00:00:00}" "${HOST_CPUS:=2}" "${HOST_MEM:=8G}"

WT="$MAIN/.wt"                      # one worktree per direction: .wt/<slug>
HOSTFILE="$HOME/.ri/$NAME.host"     # node running this project's host job

die() { echo "$*" >&2; exit 1; }

# Slug of the direction whose worktree holds the current directory, if any.
here_slug() {
  local b; b=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || return 0
  [[ $b == "$BRANCH_PREFIX"* ]] && echo "${b#"$BRANCH_PREFIX"}"
  return 0
}

# Re-run this script on the host node if we are somewhere else.
on_host() {
  local host; host=$(cat "$HOSTFILE" 2>/dev/null) || die "no $HOSTFILE; is the host running? (research/bin/host status)"
  [[ $(hostname) == "$host" ]] && return
  local args=() a; for a in "$@"; do args+=("$(printf %q "$a")"); done
  exec ssh -qt "$host" "cd $(printf %q "$PWD") && $(printf %q "$0") ${args[*]}"
}
