#!/usr/bin/env bash
# test-assert-healthy.sh — assert-healthy.sh against a scripted docker and a virtual clock.
#
# Each scenario describes what the daemon shows at a given second. `sleep` advances the
# clock and `date +%s` reads it, so a 300s wait takes no real time. No daemon is needed.
#
# Usage: ./scripts/test/test-assert-healthy.sh
#   SCRIPT=/path/to/assert-healthy.sh  run the same scenarios against another copy

set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${SCRIPT:-$here/../assert-healthy.sh}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/root"
: > "$work/root/docker-compose.yml"
: > "$work/root/docker-compose.dev.yml"
REAL_DATE="$(command -v date)"
export REAL_DATE

cat > "$work/bin/date" <<'MOCK'
#!/usr/bin/env bash
if [ "$*" = "+%s" ]; then cat "$MOCK_STATE/clock"; else exec "$REAL_DATE" "$@"; fi
MOCK

cat > "$work/bin/sleep" <<'MOCK'
#!/usr/bin/env bash
echo $(( $(cat "$MOCK_STATE/clock") + $1 )) > "$MOCK_STATE/clock"
MOCK

# The frame in force is the newest one whose second has arrived. A listed id with no file
# in that frame is a container removed between the listing and the inspect. `inspect -f` is
# answered by filling the template expressions in the format asked for, so the script is
# free to ask for fields in any order, and an older copy of it can be run here too.
cat > "$work/bin/docker" <<'MOCK'
#!/usr/bin/env bash
elapsed=$(( $(cat "$MOCK_STATE/clock") - T0 ))
frame=0
for f in "$MOCK_STATE"/frames/*; do
  n="${f##*/}"
  [ "$n" -le "$elapsed" ] && [ "$n" -gt "$frame" ] && frame="$n"
done
dir="$MOCK_STATE/frames/$frame"

render() { # <format> <container file>
  local out="$1" probes=""
  # shellcheck disable=SC1090
  . "$2"
  if [ "$c_health" = none ]; then
    out="${out/'{{if .State.Health}}'*'{{else}}'/}"
    out="${out/'{{end}}'/}"
  else
    out="${out/'{{if .State.Health}}'/}"
    out="${out/'{{else}}none 0 0{{end}}'/}"
    [ "$c_probe" = 0 ] || probes=" $c_probe"
    out="${out/'{{range .State.Health.Log}} {{.End.Unix}}{{end}}'/"$probes"}"
    out="${out/'{{range .State.Health.Log}}{{.Output}}{{end}}'/"probe output of $c_name"}"
    out="${out/'{{.State.Health.Status}}'/"$c_health"}"
    out="${out/'{{.State.Health.FailingStreak}}'/"$c_streak"}"
  fi
  out="${out/'{{.Name}}'/"/$c_name"}"
  out="${out/'{{.State.Status}}'/"$c_state"}"
  out="${out/'{{.State.ExitCode}}'/"$c_exit"}"
  out="${out/'{{.RestartCount}}'/"$c_restarts"}"
  out="${out/'{{.State.StartedAt}}'/"$c_started"}"
  local pair
  for pair in construct.oneshot="$c_oneshot" com.docker.compose.service="$c_service" \
    com.docker.compose.oneoff="$c_oneoff" com.docker.compose.project="$c_project"; do
    local label="${pair%%=*}" value="${pair#*=}"
    out="${out/"{{or (index .Config.Labels \"$label\") \"-\"}}"/"$value"}"
    out="${out/"{{index .Config.Labels \"$label\"}}"/"${value#-}"}"
  done
  case "$out" in *'{{'*) echo "mock docker: unhandled template: $out" >&2; exit 94 ;; esac
  printf '%s\n' "$out"
}

case "$1" in
  compose) cat "$dir/ps" ;;
  inspect)
    id="${*: -1}"
    file="$dir/$id"
    # By name, as `docker inspect <name>` resolves it.
    [ -f "$file" ] || file="$(grep -lx "c_name=$id" "$dir"/* 2>/dev/null | head -1)"
    [ -f "$file" ] || { printf '\n'; echo "error: no such object: $id" >&2; exit 1; }
    render "$3" "$file"
    ;;
  logs) echo "log line of $2" ;;
  *) echo "mock docker: unhandled '$*'" >&2; exit 94 ;;
esac
MOCK
chmod +x "$work/bin/"*

export T0=1800000000
passed=0
failed=0

scenario() { # <name>
  name="$1"
  export MOCK_STATE="$work/s$(( passed + failed ))-${RANDOM}"
  mkdir -p "$MOCK_STATE/frames/0"
  : > "$MOCK_STATE/frames/0/ps"
}

# frame <second> [listed ids...]: what `compose ps -aq` answers from that second on.
frame() {
  at="$1"; shift
  mkdir -p "$MOCK_STATE/frames/$at"
  printf '%s\n' "$@" > "$MOCK_STATE/frames/$at/ps"
}

# c <second> <id> <name> [key=value...]: one container, as inspect shows it.
c() {
  local at="$1" id="$2" name="$3"
  local state=running exit=0 oneshot=- service="$3" oneoff=False health=none streak=0 probe=0
  # Up long before the run unless a scenario says otherwise: seconds from its start.
  local restarts=0 up=-3600 project=construct-server
  shift 3
  local "$@"
  case "$health" in
    none) probe=0 ;;
    *) [ "$probe" != 0 ] || probe=$(( T0 + at + 5 )) ;;
  esac
  printf 'c_%s=%s\n' name "$name" state "$state" exit "$exit" restarts "$restarts" \
    started "$("$REAL_DATE" -u -d "@$(( T0 + up ))" +%Y-%m-%dT%H:%M:%S.000000000Z)" \
    oneshot "$oneshot" service "$service" oneoff "$oneoff" project "$project" \
    health "$health" streak "$streak" probe "$probe" > "$MOCK_STATE/frames/$at/$id"
}

# expect <exit code> <timeout> [text that must appear...]; `!text` must not appear.
expect() {
  local want="$1" timeout="$2" got=0 ok=1 text
  shift 2
  echo "$T0" > "$MOCK_STATE/clock"
  out="$(PATH="$work/bin:$PATH" DEPLOY_ROOT="$work/root" COMPOSE_FILE="${FILE:-docker-compose.yml}" \
    COMPOSE_PROJECT="" bash "$SCRIPT" --timeout "$timeout" ${ARGS:-} 2>&1)" || got=$?
  [ "$got" -eq "$want" ] || ok=0
  for text in "$@"; do
    case "$text" in
      '!'*) grep -qF -- "${text#!}" <<< "$out" && ok=0 ;;
      *) grep -qF -- "$text" <<< "$out" || ok=0 ;;
    esac
  done
  if [ "$ok" -eq 1 ]; then
    passed=$(( passed + 1 )); printf 'ok   %s\n' "$name"
  else
    failed=$(( failed + 1 )); printf 'FAIL %s (exit %s, wanted %s)\n' "$name" "$got" "$want"
    sed 's/^/     | /' <<< "$out"
  fi
}

# ---- the gate still passes and still goes red ----------------------------------------

scenario "a healthy stack passes"
frame 0 a b
c 0 a web health=healthy
c 0 b db health=healthy
expect 0 300 'healthy: 2' 'nothing is unhealthy'

scenario "an unhealthy container fails"
frame 0 a
c 0 a web health=unhealthy streak=3
expect 1 300 'UNHEALTHY:' 'probe output of web'

scenario "an exited container fails"
frame 0 a
c 0 a web state=exited exit=1
expect 1 300 'NOT RUNNING:' 'web (exited)'

scenario "a one-shot that exited 0 passes"
frame 0 a b
c 0 a init state=exited oneshot=true
c 0 b web health=healthy
expect 0 300 'not running: 0'

scenario "a one-shot that exited non-zero fails"
frame 0 a
c 0 a init state=exited exit=1 oneshot=true
expect 1 300 'init (exited)'

scenario "--warn-only reports and exits 0"
frame 0 a
c 0 a web health=unhealthy streak=3
ARGS=--warn-only expect 0 300 'UNHEALTHY:' 'not failing'

scenario "amber still starting at the deadline passes (start_period 15m)"
frame 0 a
c 0 a amber health=starting
expect 0 300 'Gave up waiting after 300s on: amber' 'starting: 1'

# ---- SERV-298: a container that goes away mid-check ----------------------------------

scenario "a container replaced mid-check (new id) passes"
frame 0 old
c 0 old web health=starting
frame 10 new
c 10 new web health=healthy
expect 0 300 'healthy: 1' '!bad array subscript'

scenario "listed, then removed before inspect, then replaced: passes"
frame 0 old b
c 0 b db health=healthy
frame 10 new b
c 10 new web health=healthy
c 10 b db health=healthy
expect 0 300 'healthy: 2' '!bad array subscript' '!no such object'

scenario "a replacement still being created is waited for"
frame 0 old new
c 0 old web state=exited
c 0 new web state=created health=starting
frame 20 new
c 20 new web health=healthy
expect 0 300 'healthy: 1' 'not running: 0'

scenario "a replacement that is unhealthy fails"
frame 0 old
c 0 old web health=starting
frame 10 new
c 10 new web health=unhealthy streak=3
expect 1 300 'UNHEALTHY:' '  - web'

scenario "a service removed and not replaced fails"
frame 0 a b
c 0 a web health=starting
c 0 b db health=healthy
frame 10 b
c 10 b db health=healthy
expect 1 60 'GONE' '  - web'

scenario "every container removed fails"
frame 0 a
c 0 a web health=starting
frame 10
expect 1 60 'GONE' '  - web'

scenario "a one-off run container that goes away passes"
frame 0 a b
c 0 a web health=starting
c 0 b job service=web oneoff=True
frame 10 a
c 10 a web health=healthy
expect 0 300 'healthy: 1' '!GONE'

scenario "a container that can never be inspected fails"
frame 0 a b
c 0 a web health=healthy
expect 1 30 'UNREADABLE: 1'

# ---- SERV-402: a crash loop --------------------------------------------------------

scenario "a loop sampled in starting at the deadline fails"
frame 0 a
c 0 a crowdsec health=starting restarts=3 up=-5
frame 60 a
c 60 a crowdsec health=starting restarts=5 up=55
expect 1 150 'RESTARTED' 'crowdsec (3 -> 5)' 'log line of crowdsec'

scenario "a loop with no healthcheck, sampled running right after recreate, fails"
frame 0 a
c 0 a cloudflared up=-1
frame 10 a
c 10 a cloudflared restarts=1 up=9
frame 20 a
c 20 a cloudflared restarts=2 up=19
expect 1 300 'cloudflared (0 -> 2)'

scenario "a loop that shows healthy between crashes fails"
frame 0 a
c 0 a web health=healthy restarts=4 up=-2
frame 30 a
c 30 a web health=healthy restarts=5 up=25
expect 1 300 'web (4 -> 5)'

scenario "restarts from before the run are the baseline, and pass"
frame 0 a b
c 0 a web health=healthy restarts=10
c 0 b cloudflared restarts=10
expect 0 300 'nothing is unhealthy' '!RESTARTED'

scenario "a restart just before the run is watched, then passes"
frame 0 a
c 0 a cloudflared state=restarting restarts=1 up=-20
frame 10 a
c 10 a cloudflared restarts=1 up=8
expect 0 300 'Seen restarting' '!RESTARTED' '!Gave up'

scenario "a replacement that restarts fails: a new container starts from zero"
frame 0 old
c 0 old web health=starting restarts=7
frame 10 new
c 10 new web health=healthy restarts=1 up=5
expect 1 300 'web (0 -> 1)'

scenario "amber with old restarts, still starting at the deadline, passes"
frame 0 a
c 0 a amber health=starting restarts=2
expect 0 300 'Gave up waiting after 300s on: amber' '!RESTARTED'

scenario "a new container with no healthcheck passes once it has stayed up"
frame 0 a
c 0 a cloudflared up=-1
expect 0 300 'nothing is unhealthy' '!Gave up'

# ---- SERV-396: the recovery hint follows the project asserted on ----------------------

scenario "prod is told to use make force-recreate"
frame 0 a
c 0 a web state=exited exit=1
expect 1 300 'make force-recreate svc=<name>' '!dev-force-recreate'

scenario "dev is told to use make dev-force-recreate"
frame 0 a
c 0 a web-dev state=exited exit=1 project=construct-server-dev
FILE=docker-compose.dev.yml expect 1 300 'make dev-force-recreate svc=<name>'

scenario "another project with a docker-compose.yml is not sent to prod"
frame 0 a
c 0 a sonarr state=exited exit=1 project=argosy-acquisition
expect 1 300 "(cd $work/root && docker compose -f docker-compose.yml up -d --no-deps --force-recreate <service>)" \
  '!make force-recreate' '!make dev-force-recreate'

printf '\n%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
