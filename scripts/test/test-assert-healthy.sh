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
# in that frame is a container removed between the listing and the inspect.
cat > "$work/bin/docker" <<'MOCK'
#!/usr/bin/env bash
elapsed=$(( $(cat "$MOCK_STATE/clock") - T0 ))
frame=0
for f in "$MOCK_STATE"/frames/*; do
  n="${f##*/}"
  [ "$n" -le "$elapsed" ] && [ "$n" -gt "$frame" ] && frame="$n"
done
dir="$MOCK_STATE/frames/$frame"
case "$1" in
  compose) cat "$dir/ps" ;;
  inspect)
    id="${*: -1}"
    [ -f "$dir/$id" ] || { echo "error: no such object: $id" >&2; exit 1; }
    case "$3" in
      '{{.Name}}'*) cat "$dir/$id" ;;
      *) echo "probe output of $id" ;;
    esac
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
  shift 3
  local "$@"
  case "$health" in
    none) probe=0 ;;
    *) [ "$probe" != 0 ] || probe=$(( T0 + at + 5 )) ;;
  esac
  printf '/%s %s %s %s %s %s %s %s %s\n' "$name" "$state" "$exit" "$oneshot" "$service" "$oneoff" \
    "$health" "$streak" "$probe" > "$MOCK_STATE/frames/$at/$id"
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
expect 1 300 'UNHEALTHY:' 'probe output of a'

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

printf '\n%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
