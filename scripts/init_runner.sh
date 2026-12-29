#!/usr/bin/env bash
# init_runner.sh — One command that gives a repo a self-hosted runner that survives a reboot
#
# Registers the runner if the repo has none, pins its node, installs and starts the
# systemd unit, and checks the result (SERV-530). A runner that is registered but was
# started by hand is taken over: stopped, then started again as a service. Running it
# again on a finished runner changes nothing and exits 0.
#
#   - It runs under sudo, but only the systemd steps run as root. GitHub calls, the
#     download, registration and every file write run as the user who called sudo, with
#     that user's `gh` login. The registration token goes to config.sh in its
#     environment: never an argument, a file or a line of output.
#   - It never passes --replace or --labels (SERV-181; the `e2e` label belongs to one
#     runner, see ~/runners/POOL-README.md).
#   - It never stops a runner that has a job in progress.
#   - It refuses a public repo unless told otherwise (SERV-445).
#   - It does not set up the PR reviewer, webhooks, secrets or memory limits, and it does
#     not add a second runner to a repo that has one (~/runners/POOL-README.md).
#
# Usage:
#   sudo scripts/init_runner.sh <service> [--repo NAME|OWNER/NAME] [--allow-public]
#     <service>       names the folder: ~/runners/<service>-runner, or an existing
#                     ~/runners/<service>
#     --repo          the GitHub repo, when it is not Einlanzerous/<service>
#     --allow-public  register a runner for a public repo anyway
#
# Exit: 0 the runner is up (or already was) · 1 something failed, and the last line says
#       what · 2 wrong arguments · 3 a job is in progress, nothing was changed
set -euo pipefail

OWNER=Einlanzerous
WAIT_SECS="${INIT_RUNNER_WAIT_SECS:-300}" # GitHub can hold a stopped listener's session for minutes
STOP_SECS="${INIT_RUNNER_STOP_SECS:-20}"  # per signal, when stopping a hand-run listener
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
NODE_PATH_SCRIPT="$SCRIPT_DIR/runner-node-path.sh"

stopped_hint="" # set while this script has the runner stopped
say() { printf '%s\n' "$*"; }
die() {
  printf 'init_runner: %s\n' "$*" >&2
  [ -z "$stopped_hint" ] || printf 'init_runner: the runner is STOPPED now. %s\n' "$stopped_hint" >&2
  exit 1
}
usage() { sed -n '/^# Usage:/,/^set -euo/{/^set -euo/!s/^# \{0,1\}//p;}' "${BASH_SOURCE[0]}"; }
usage_error() { printf 'init_runner: %s\n\n' "$1" >&2; usage >&2; exit 2; }

# ── Arguments ────────────────────────────────────────────────────────────────
service="" repo="" allow_public=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --allow-public) allow_public=1 ;;
    --repo) [ $# -ge 2 ] || usage_error "--repo needs a name"; repo="$2"; shift ;;
    -*) usage_error "unknown option: $1" ;;
    *) [ -z "$service" ] || usage_error "one service at a time"; service="$1" ;;
  esac
  shift
done
[ -n "$service" ] || usage_error "which service? The name is missing"
[[ "$service" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] || usage_error "not a service name: $service"
repo="${repo:-$service}"
[[ "$repo" == */* ]] || repo="$OWNER/$repo"
[[ "$repo" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] || usage_error "not a repo name: $repo"

# ── Who is running this ──────────────────────────────────────────────────────
[ "$(id -u)" = 0 ] || die "needs root for systemd. Run: sudo $0 $service"
user="${SUDO_USER:-}"
if [ -z "$user" ] || [ "$user" = root ]; then
  die "run it with sudo from your own account, not from a root shell: the runner must not run as root"
fi
home=$(getent passwd "$user" | cut -d: -f6)
[ -d "$home" ] || die "no home directory for $user"
root=$(readlink -f "${RUNNERS_ROOT:-$home/runners}") || true
[ -d "$root" ] || die "no runners folder at ${RUNNERS_ROOT:-$home/runners}"
node_bin="${NODE_BIN_DIR:-$home/.local/share/fnm/aliases/default/bin}"
[ -x "$node_bin/node" ] || die "no node at $node_bin/node to pin the runner to (docs/runner.md)"
[ -x "$NODE_PATH_SCRIPT" ] || die "$NODE_PATH_SCRIPT is missing"
cd /

# A clean environment, not sudo's. config.sh saves this PATH as the runner's `.path`, so
# it is a chosen one: the pinned node, then the system directories.
as_user() {
  runuser -u "$user" -- env -i HOME="$home" USER="$user" LOGNAME="$user" \
    LANG="${LANG:-C.UTF-8}" RUNNERS_ROOT="$root" NODE_BIN_DIR="$node_bin" \
    PATH="$node_bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" "$@"
}

exec 9<"$root"
flock -n 9 || die "another init_runner is running"

# ── The repo, at GitHub ──────────────────────────────────────────────────────
info=$(as_user gh api "repos/$repo" --jq '[.full_name, (.private | tostring)] | @tsv') ||
  die "cannot read $repo at GitHub as $user. Check the name (--repo) and \`gh auth status\`"
IFS=$'\t' read -r repo private <<<"$info"
if [ "$private" != true ] && [ "$allow_public" = 0 ]; then
  die "$repo is public. A pull request from a fork could run its code on this machine, so public repos use GitHub's own runners (SERV-445). Use --allow-public if you mean it"
fi
url="https://github.com/$repo"

github_runners() { # name, status, busy
  as_user gh api --paginate "repos/$repo/actions/runners?per_page=100" \
    --jq '.runners[] | [.name, .status, (.busy | tostring)] | @tsv'
}
github_field() { # <status|busy> of this runner; empty if GitHub does not list it
  local list col=2
  [ "$1" = status ] || col=3
  list=$(github_runners) || return 1
  awk -F'\t' -v n="$runner" -v c="$col" '$1 == n { print $c }' <<<"$list"
}

# ── The folder ───────────────────────────────────────────────────────────────
registered() { [ -f "$1/.runner" ]; }
setting() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" "$dir/.runner" | head -n 1; }

dir="$root/$service-runner"
if registered "$dir" && registered "$root/$service"; then
  die "both $dir and $root/$service hold a registered runner. Not guessing which one you mean"
fi
if registered "$root/$service"; then dir="$root/$service"; fi
[ ! -L "$dir" ] || die "$dir is a symlink"
if [ -e "$dir" ] && [ "$(stat -c %U "$dir")" != "$user" ]; then
  die "$dir belongs to $(stat -c %U "$dir"), not $user"
fi

listeners() { # pids of this folder's processes named $1
  local pid
  for pid in $(pgrep -x "$1" || true); do
    [[ "$(readlink "/proc/$pid/exe" 2>/dev/null)" != "$dir"/bin* ]] || printf '%s\n' "$pid"
  done
}
job_running() {
  [ -z "$(listeners Runner.Worker)" ] || return 0
  local busy
  busy=$(github_field busy) || die "cannot ask GitHub whether $runner is busy"
  [ "$busy" = true ]
}
stop_if_busy() {
  if job_running; then
    say "$runner has a job in progress. Skipped, nothing was changed. Run this again when it is idle."
    exit 3
  fi
}

# ── Register, if it is not yet ───────────────────────────────────────────────
download_runner() {
  local arch
  case "$(uname -m)" in
    x86_64) arch=x64 ;;
    aarch64) arch=arm64 ;;
    *) die "no runner package for $(uname -m)" ;;
  esac
  say "Downloading GitHub's runner into $dir"
  # shellcheck disable=SC2016 # expands in the user's shell
  as_user bash -c '
    set -euo pipefail
    root=$1 dir=$2 arch=$3
    tmp=$(mktemp -d "$root/.init-runner.XXXXXX")
    trap '\''rm -rf "$tmp"'\'' EXIT
    release=$(gh api repos/actions/runner/releases/latest --jq "
      .tag_name as \$tag | .assets[]
      | select(.name == \"actions-runner-linux-$arch-\" + (\$tag | ltrimstr(\"v\")) + \".tar.gz\")
      | [\$tag, .name, .digest] | @tsv")
    IFS=$'\''\t'\'' read -r tag asset digest <<<"$release"
    [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "GitHub gives no checksum for the runner package" >&2; exit 1; }
    gh release download "$tag" --repo actions/runner --pattern "$asset" --dir "$tmp"
    echo "${digest#sha256:}  $tmp/$asset" | sha256sum --check --quiet
    mkdir "$tmp/runner"
    tar -xzf "$tmp/$asset" -C "$tmp/runner"
    [ ! -d "$dir" ] || rmdir "$dir"
    mv -T "$tmp/runner" "$dir"
  ' _ "$root" "$dir" "$arch" || die "could not download the runner package"
}

register() {
  say "Registering $runner for $repo"
  # The token lives only in this child shell and config.sh's environment. The runner reads
  # ACTIONS_RUNNER_INPUT_*, masks it in its own logs and drops it. Output is still filtered.
  # shellcheck disable=SC2016 # expands in the user's shell
  as_user bash -c '
    set -euo pipefail
    cd "$1"
    token=$(gh api -X POST "repos/$2/actions/runners/registration-token" --jq .token) && [ -n "$token" ] ||
      { echo "GitHub gave no registration token" >&2; exit 1; }
    rc=0
    out=$(ACTIONS_RUNNER_INPUT_TOKEN="$token" ./config.sh --unattended \
      --url "$3" --name "$4" --work _work </dev/null 2>&1) || rc=$?
    printf "%s\n" "${out//"$token"/***}"
    exit "$rc"
  ' _ "$dir" "$repo" "$url" "$runner" || die "registration failed. Nothing was installed; run this again"
  registered "$dir" || die "config.sh finished but left no $dir/.runner"
}

changed=0
list=$(github_runners) || die "cannot list the runners of $repo. $user's gh login needs admin on it"
if registered "$dir"; then
  at=$(setting gitHubUrl) runner=$(setting agentName)
  [ "${at,,}" = "${url,,}" ] || die "$dir is registered to ${at:-an unknown address}, not $url. Use --repo if that is the repo you mean"
  grep -Fxq -- "$runner" < <(cut -f1 <<<"$list") ||
    die "$dir says it is $runner, but GitHub does not list that runner for $repo. It was probably removed there. Move the folder aside and run this again to register a new one"
else
  runner="${repo#*/}-runner"
  [ -z "$list" ] ||
    die "$repo already has a runner at GitHub ($(cut -f1 <<<"$list" | paste -sd' ')), but $dir is not registered. If that is a leftover, remove it in the repo's Actions settings; for a second runner see $root/POOL-README.md"
  if [ ! -e "$dir/config.sh" ]; then
    if [ -e "$dir" ] && { [ ! -d "$dir" ] || [ -n "$(ls -A "$dir")" ]; }; then
      die "$dir exists and is not a runner. Move it aside first"
    fi
    download_runner
  fi
  register
  changed=1
fi

# ── What is left to do ───────────────────────────────────────────────────────
unit=$(cat "$dir/.service" 2>/dev/null || sed -n 's/^SVC_NAME="\(.*\)"$/\1/p' "$dir/svc.sh" | head -n 1) || true
[[ "$unit" =~ ^actions\.runner\.[^/[:space:]]+$ ]] || die "cannot tell the service name of $dir"

svc() { (cd "$dir" && env -u GITHUB_ACTIONS_RUNNER_SERVICE_TEMPLATE ./svc.sh "$@"); }
unit_exists() { systemctl cat "$unit" >/dev/null 2>&1; }
installed() { [ -s "$dir/.service" ] && unit_exists; }
enabled() { [ "$(systemctl is-enabled "$unit" 2>/dev/null)" = enabled ]; }
active() { [ "$(systemctl is-active "$unit" 2>/dev/null)" = active ]; }
node_path() { as_user "$NODE_PATH_SCRIPT" --only "$(basename "$dir")" "$@"; }
node_ok() { [ -s "$dir/.path" ] && node_path >/dev/null 2>&1; }

if installed; then
  runs_as=$(systemctl show -p User --value "$unit")
  [ "$runs_as" = "$user" ] || die "$unit runs as ${runs_as:-root}, not $user. Not touching it"
  runs_in=$(systemctl show -p WorkingDirectory --value "$unit")
  [ "$(readlink -f "$runs_in")" = "$dir" ] || die "$unit runs from ${runs_in:-another folder}, not $dir. Not touching it"
fi

started_at=""
if ! { installed && enabled && active && node_ok; }; then
  stop_if_busy
  changed=1

  # Stop it first where it must be stopped: a hand-run listener always, a service only
  # when its `.path` is wrong, because runsvc.sh reads that once at start.
  if active; then
    if ! node_ok || ! installed; then
      say "Stopping $unit"
      stopped_hint="Run this again, or start it with: sudo systemctl start $unit"
      systemctl stop "$unit" || die "could not stop $unit"
    fi
  elif [ -n "$(listeners Runner.Listener)" ]; then
    say "Stopping the $runner that was started by hand"
    # One started in the background ignores SIGINT, so SIGTERM follows. Never SIGKILL.
    for signal in INT TERM; do
      mapfile -t pids < <(listeners Runner.Listener)
      [ "${#pids[@]}" -gt 0 ] || break
      kill -s "$signal" "${pids[@]}" 2>/dev/null || true
      for ((i = 0; i < STOP_SECS; i++)); do
        [ -n "$(listeners Runner.Listener)" ] || break
        sleep 1
      done
    done
    sleep 2 # run.sh starts a new listener after some exits
    [ -z "$(listeners Runner.Listener)" ] || die "the hand-run $runner would not stop. Stop it yourself, then run this again"
    stopped_hint="Run this again, or start it by hand: cd $dir && ./run.sh"
  fi

  if ! node_ok; then
    say "Pinning node to $node_bin"
    # shellcheck disable=SC2016 # expands in the user's shell
    [ -s "$dir/.path" ] || as_user bash -c 'printf "%s\n" "$PATH" >"$1/.path"' _ "$dir"
    node_path --fix >/dev/null || die "could not pin node: $NODE_PATH_SCRIPT --only $(basename "$dir") shows why"
  fi

  if ! installed; then
    if unit_exists; then
      say "Removing a half-installed $unit"
      svc uninstall >/dev/null || die "could not remove the half-installed $unit"
    fi
    say "Installing $unit"
    svc install "$user" || die "could not install $unit"
  fi
  enabled || systemctl enable "$unit" || die "could not enable $unit"
  if ! active; then
    say "Starting $unit"
    started_at=$(date +%s)
    out=$(svc start 2>&1) || { printf '%s\n' "$out" >&2; die "could not start $unit"; }
  fi
  stopped_hint=""
fi

# ── Check the result ─────────────────────────────────────────────────────────
# GitHub can still show the old session as online just after a restart, so a service this
# script started must also say it is listening.
listening() {
  [ -n "$(listeners Runner.Listener)" ] || return 1
  [ -n "$started_at" ] || return 0
  local log
  log=$(journalctl -u "$unit" --since "@$started_at" -o cat --no-pager 2>/dev/null) || return 1
  [[ "$log" == *"Listening for Jobs"* ]]
}
online() { [ "$(github_field status 2>/dev/null)" = online ]; }

is_listening=no is_online=no
deadline=$((SECONDS + WAIT_SECS))
[ -z "$started_at" ] || say "Waiting for GitHub to see it (up to $WAIT_SECS seconds)"
while :; do
  ! listening || is_listening=yes
  ! online || is_online=yes
  [ "$is_listening$is_online" != yesyes ] || break
  [ "$SECONDS" -lt "$deadline" ] || break
  is_online=no
  sleep 3
done

failures=0
report() { # <what> <ok?> <value>
  local mark=ok
  if [ "$2" != yes ]; then mark=FAILED failures=$((failures + 1)); fi
  printf '  %-7s %-28s %s\n' "$mark" "$1" "$3"
}
yes_if() { if "$@"; then echo yes; else echo no; fi; }
say ""
say "$runner for $repo, in $dir"
report "starts at boot" "$(yes_if enabled)" "$unit"
report "running as a service" "$(yes_if active)" "as $(systemctl show -p User --value "$unit")"
report "listening for jobs" "$is_listening" ""
report "online at GitHub" "$is_online" "$url/settings/actions/runners"
report "node" "$(yes_if node_ok)" "$node_bin/node"
say ""
[ "$failures" = 0 ] || die "$failures check(s) failed. See: journalctl -u $unit -n 50"
if [ "$changed" = 1 ]; then say "Done."; else say "Already set up. Nothing was changed."; fi
