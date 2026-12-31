#!/usr/bin/env bash
# test-assert-healthy-failed-out.sh — scripts/assert-healthy.sh --failed-out against a mock
# docker with a virtual clock (SERV-566): the golden stdout and exit code with no flag, the
# file and its contract, the no-file cases, and the Makefile pass-through.
#
# Never reaches a Docker daemon: PATH starts with scripts/test/assert-healthy-mock.
# RECORD_GOLDEN=1 rewrites the goldens from whatever script this runs against; the
# committed ones were recorded from origin/main bb5a0e0's script (SERV-298), before
# --failed-out was added. ASSERT_HEALTHY=<path> runs the same cases against another copy.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SCRIPT="${ASSERT_HEALTHY:-$REPO/scripts/assert-healthy.sh}"
GOLDEN="$HERE/fixtures/assert-healthy"
T="$(mktemp -d)"; trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
FAILS=0
ok()   { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; FAILS=$((FAILS + 1)); }

REAL_DATE="$(command -v date)"; export REAL_DATE
ROOT="$T/root"; mkdir -p "$ROOT"; : >"$ROOT/docker-compose.yml"

# --- scenarios: a directory the mock docker reads -------------------------------------
T0=1800000000
FAR=9999999999   # a probe time after the script started, so nothing reads as stale
OLD=2020-01-01T00:00:00.000000000Z   # up long before the run: past the settle period
scn() { rm -rf "${T:?}/s/$1"; mkdir -p "$T/s/$1/frames"; echo "$T0" >"$T/s/$1/clock"; }
# cf SCN FRAME ID NAME [key=value ...]: one container in one look
cf() {
  local s="$1" n="$2" id="$3" name="$4"; shift 4
  local state=running exit=0 restarts=0 started=$OLD oneshot=- service="$name" oneoff=False
  local project=construct-server health=none streak=0 probe=0 fail=0
  [ $# -eq 0 ] || local "$@"
  [ "$health" = none ] || [ "$probe" != 0 ] || probe=$FAR
  mkdir -p "$T/s/$s/frames/$n"
  echo "$id" >>"$T/s/$s/frames/$n/ps"
  printf 'c_%s=%s\n' name "$name" state "$state" exit "$exit" restarts "$restarts" started "$started" \
    oneshot "$oneshot" service "$service" oneoff "$oneoff" project "$project" health "$health" \
    streak "$streak" probe "$probe" fail "$fail" >"$T/s/$s/frames/$n/$id"
}
ctr() { local s="$1"; shift; cf "$s" 1 "$@"; }
H=health=healthy
s_healthy()     { scn healthy;     ctr healthy a1 web $H; ctr healthy a2 api $H; }
s_unhealthy()   { scn unhealthy;   ctr unhealthy a1 web $H; ctr unhealthy a2 api-1 service=api health=unhealthy streak=3; }
s_notrunning()  { scn notrunning;  ctr notrunning a1 web $H; ctr notrunning a2 worker-1 service=worker state=exited; }
s_starting()    { scn starting;    ctr starting a1 web $H; ctr starting a2 amber health=starting; }
s_nocheck()     { scn nocheck;     ctr nocheck a1 web $H; ctr nocheck a2 pg; }
s_oneshot_ok()  { scn oneshot_ok;  ctr oneshot_ok a1 web $H; ctr oneshot_ok a2 init state=exited oneshot=true; }
s_oneshot_bad() { scn oneshot_bad; ctr oneshot_bad a1 web $H; ctr oneshot_bad a2 init state=exited oneshot=true exit=1; }
# zeta twice and before alpha, to see sorting and uniqueness
s_mixed() {
  scn mixed
  ctr mixed a1 web $H
  ctr mixed a2 zeta-1 service=zeta health=unhealthy streak=5
  ctr mixed a3 alpha-1 service=alpha state=exited
  ctr mixed a4 zeta-2 service=zeta health=unhealthy streak=5
  ctr mixed a5 ok-init state=exited oneshot=true
  ctr mixed a6 bad-init state=exited oneshot=true exit=1
}
s_vanish_one() { scn vanish_one; ctr vanish_one a1 web $H; ctr vanish_one a2 api $H fail=1; }
s_vanish_all() { scn vanish_all; ctr vanish_all a1 web $H fail=1; ctr vanish_all a2 api $H fail=1; }
# the container that is broken has no compose service label
s_nolabel() { scn nolabel; ctr nolabel a1 web $H; ctr nolabel a2 api-1 service=- health=unhealthy streak=3; }
# web restarts between the first look and the second (amber keeps the wait going) and then
# looks fine: RESTARTED, red, though nothing is unhealthy or down at the end
s_rose() {
  scn rose
  cf rose 1 a1 web; cf rose 1 a2 amber health=starting
  cf rose 2 a1 web restarts=2; cf rose 2 a2 amber $H
}
# the same, and web's container is replaced under another name before the last look
s_rose_replaced() {
  scn rose_replaced
  cf rose_replaced 1 a1 web; cf rose_replaced 1 a2 amber health=starting
  cf rose_replaced 2 a1 web restarts=2; cf rose_replaced 2 a2 amber health=starting
  cf rose_replaced 3 a9 web-2 service=web; cf rose_replaced 3 a2 amber $H
}
# api has a container at the first look and none at the last (amber keeps the wait going)
s_gone() {
  scn gone
  cf gone 1 a1 web $H; cf gone 1 a2 api $H; cf gone 1 a3 amber health=starting
  cf gone 2 a1 web $H; cf gone 2 a3 amber $H
}
s_gone_and_down() {
  scn gone_and_down
  cf gone_and_down 1 a1 web $H; cf gone_and_down 1 a2 api $H; cf gone_and_down 1 a3 amber health=starting
  cf gone_and_down 2 a1 web $H; cf gone_and_down 2 a3 amber state=exited exit=1
}
# `compose ps` fails on the second look and every look after it
s_ps_fails() {
  scn ps_fails
  cf ps_fails 1 a1 web $H; cf ps_fails 1 a2 amber health=starting
  mkdir -p "$T/s/ps_fails/frames/2"; touch "$T/s/ps_fails/frames/2/ps_fail"
}
s_empty() { scn empty; mkdir -p "$T/s/empty/frames/1"; : >"$T/s/empty/frames/1/ps"; }
SCENARIOS="healthy unhealthy notrunning starting nocheck oneshot_ok oneshot_bad mixed vanish_one vanish_all nolabel rose rose_replaced gone gone_and_down ps_fails empty"
for f in $SCENARIOS; do "s_$f"; done

# run SCENARIO ARGS... -> sets OUT (stdout and the exit code), ERR, RC. The clock and the
# look counter start over, so a scenario can be run again.
run() {
  local s="$1"; shift
  echo "$T0" >"$T/s/$s/clock"; rm -f "$T/s/$s/calls"
  RC=0
  PATH="$HERE/assert-healthy-mock:$PATH" MOCK_DOCKER_DIR="$T/s/$s" DEPLOY_ROOT="$ROOT" \
    "$SCRIPT" "$@" >"$T/out" 2>"$T/err" || RC=$?
  # The recovery hint names the deploy root when no container says which project this is.
  OUT="$(sed "s#$ROOT#<root>#g" "$T/out"; echo "exit=$RC")"; ERR="$(cat "$T/err")"
}

# --- golden: no flag, byte for byte ----------------------------------------------------
# NAME SCENARIO ARGS...
golden() {
  local name="$1" s="$2"; shift 2
  run "$s" "$@"
  if [ -n "${RECORD_GOLDEN:-}" ]; then printf '%s\n' "$OUT" >"$GOLDEN/$name.out"; echo "  rec   $name"; return; fi
  if [ "$OUT" = "$(cat "$GOLDEN/$name.out")" ]; then ok "golden $name"
  else fail "golden $name differs"; diff <(printf '%s\n' "$OUT") "$GOLDEN/$name.out" | head -8; fi
}
echo "no flag: stdout and exit code identical to the recorded script"
golden healthy      healthy      --timeout 60
golden unhealthy    unhealthy    --timeout 60
golden notrunning   notrunning   --timeout 60
golden starting     starting     --timeout 60
golden nocheck      nocheck      --timeout 60
golden oneshot_ok   oneshot_ok   --timeout 60
golden oneshot_bad  oneshot_bad  --timeout 60
golden mixed        mixed        --timeout 60
golden warn_only    mixed        --timeout 60 --warn-only
golden service_arg  unhealthy    --timeout 60 api
golden vanish_one   vanish_one   --timeout 60
golden vanish_all   vanish_all   --timeout 60
golden rose         rose         --timeout 60
golden rose_replaced rose_replaced --timeout 60
golden gone         gone         --timeout 60
golden gone_and_down gone_and_down --timeout 60
golden ps_fails     ps_fails     --timeout 60
[ -z "${RECORD_GOLDEN:-}" ] || exit 0

# --- the file --------------------------------------------------------------------------
F="$T/out-dir/failed.txt"; mkdir -p "$T/out-dir"
# expect NAME SCENARIO WANT_RC WANT_FILE ARGS...   WANT_FILE: ABSENT, or the exact content
expect() {
  local name="$1" s="$2" want_rc="$3" want_file="$4"; shift 4
  rm -f "$F"; run "$s" --timeout 60 --failed-out "$F" "$@"
  local got="ABSENT"; [ -e "$F" ] && got="$(cat "$F"; echo .)"
  [ "$want_file" = ABSENT ] || want_file="$(printf '%b' "$want_file"; echo .)"
  if [ "$RC" -ne "$want_rc" ]; then fail "$name (rc $RC, want $want_rc)"
  elif [ "$got" != "$want_file" ]; then fail "$name (file: $(printf '%s' "$got" | tr '\n' ' '), want: $(printf '%s' "$want_file" | tr '\n' ' '))"
  else ok "$name"; fi
}
echo "--failed-out: names, one per line, sorted, unique"
expect "unhealthy: its compose service, not the container name" unhealthy 1 'api\n'
expect "not running: its compose service"                        notrunning 1 'worker\n'
expect "mixed: sorted, unique, one-shots as specified"           mixed 1 'alpha\nbad-init\nzeta\n'
expect "an exited-0 one-shot alone leaves an empty file"         oneshot_ok 0 ''
expect "a non-zero one-shot is named"                            oneshot_bad 1 'init\n'
expect "healthy: empty file"                                     healthy 0 ''
expect "starting only: empty file"                               starting 0 ''
expect "no healthcheck only: empty file"                         nocheck 0 ''
expect "--warn-only on a broken stack: file kept, exit 0"        mixed 0 'alpha\nbad-init\nzeta\n' --warn-only
echo "--failed-out: a red run for GONE or RESTARTED is named, never empty"
expect "restarted while watched, fine at the end: named"         rose 1 'web\n'
expect "gone: the service with no container left is named"       gone 1 'api\n'
expect "gone and a down container: both, sorted"                 gone_and_down 1 'amber\napi\n'
expect "gone, --warn-only: named, exit 0"                        gone 0 'api\n' --warn-only

echo "--failed-out: could not tell leaves no file"
expect "no service label on the broken container (exit 1)"       nolabel 1 ABSENT
expect "no service label (--warn-only, exit 0)"                  nolabel 0 ABSENT --warn-only
grep -q 'no compose service' <<<"$ERR" && ok "a warning on stderr" || fail "no warning on stderr"
expect "restarted container missing from the last look"          rose_replaced 1 ABSENT
expect "one container unreadable: exit 1, no file"               vanish_one 1 ABSENT
expect "every container unreadable: exit 1, no file"             vanish_all 1 ABSENT
expect "one unreadable, --warn-only: exit 0, no file"            vanish_one 0 ABSENT --warn-only
expect "compose ps fails while waiting: exit 2, no file"         ps_fails 2 ABSENT
expect "no containers: exit 2, no file"                          empty 2 ABSENT

echo "an unreadable container is reported and red, never a crash"
for s in vanish_one vanish_all; do
  run "$s" --timeout 60
  [ "$RC" -eq 1 ] && ok "$s exits 1" || fail "$s rc $RC, want 1"
  grep -q 'UNREADABLE' <<<"$OUT" && ok "$s: report line" || fail "$s: no report line"
  grep -q 'subscript' <<<"$ERR" && fail "$s: bad array subscript" || ok "$s: no bad array subscript"
done

echo "exit 2 leaves no file, and a stale file is removed first"
echo stale >"$F"; run unhealthy --failed-out "$F" --bogus
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "--failed-out F --bogus: exit 2, no F" || fail "--bogus: rc $RC, F exists: $([ -e "$F" ] && echo yes || echo no)"
echo stale >"$F"; run unhealthy --failed-out "$F" --timeout x
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "--failed-out F --timeout x: exit 2, no F" || fail "--timeout x: rc $RC"
echo stale >"$F"; run unhealthy --timeout 60 --failed-out
[ "$RC" -eq 2 ] && ok "--failed-out with no value: exit 2" || fail "no value: rc $RC"
echo stale >"$F"; run unhealthy --timeout 60 --failed-out relative.txt
[ "$RC" -eq 2 ] && [ ! -e "$T/relative.txt" ] && [ -e "$F" ] && grep -q "absolute path" <<<"$ERR" && ok "a relative path: exit 2, nothing touched" || fail "relative: rc $RC"
echo stale >"$F"; run unhealthy --failed-out "$F" --timeout 60
[ "$(cat "$F")" = api ] && ok "a stale file is replaced" || fail "stale file survived"
for s in ps_fails vanish_one; do
  echo stale >"$F"; run "$s" --timeout 60 --failed-out "$F"
  [ ! -e "$F" ] && ok "a stale file does not survive a could-not-tell run ($s)" || fail "stale file survived $s"
done
# the other exit-2 paths: no docker, no deploy root
BIN="$T/bin-nodocker"; mkdir -p "$BIN"
for c in rm mktemp sort sed cat mv chmod date; do ln -s "$(command -v $c)" "$BIN/$c"; done
echo stale >"$F"; RC=0
env PATH="$BIN" DEPLOY_ROOT="$ROOT" "$(command -v bash)" "$SCRIPT" --failed-out "$F" >/dev/null 2>&1 || RC=$?
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "no docker: exit 2, no file" || fail "no docker: rc $RC"
echo stale >"$F"; RC=0
PATH="$HERE/assert-healthy-mock:$PATH" MOCK_DOCKER_DIR="$T/s/healthy" DEPLOY_ROOT="$T/nowhere" "$SCRIPT" --failed-out "$F" >/dev/null 2>&1 || RC=$?
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "no deploy root: exit 2, no file" || fail "no deploy root: rc $RC"

# --- a failed write never changes the report or the exit code -------------------------
echo "a write that fails changes nothing else"
run unhealthy --timeout 60; BASE_OUT="$OUT"
run unhealthy --timeout 60 --failed-out "$T/missing-dir/f.txt"
[ "$OUT" = "$BASE_OUT" ] && ok "missing directory: same stdout and exit code" || fail "missing directory changed the report (rc $RC)"
grep -qi 'failed-out' <<<"$ERR" && ok "missing directory: a warning" || fail "missing directory: no warning"
run healthy --timeout 60; BASE_OK="$OUT"
run healthy --timeout 60 --failed-out "$T/missing-dir/f.txt"
[ "$OUT" = "$BASE_OK" ] && ok "healthy stack stays green when the write fails" || fail "healthy stack changed (rc $RC)"
if [ "$(id -u)" -eq 0 ]; then
  echo "  skip  read-only directory cases (running as root; chmod does not bind)"
else
  RO="$T/ro"; mkdir -p "$RO"; chmod 555 "$RO"
  run unhealthy --timeout 60 --failed-out "$RO/f.txt"
  [ "$OUT" = "$BASE_OUT" ] && [ -z "$(ls -A "$RO")" ] && ok "read-only directory: no file, no temp file, same report" || fail "read-only directory (rc $RC, left: $(ls -A "$RO"))"
  chmod 755 "$RO"; echo stale >"$RO/f.txt"; chmod 555 "$RO"
  run unhealthy --timeout 60 --failed-out "$RO/f.txt"
  [ "$OUT" = "$BASE_OUT" ] && [ "$(cat "$RO/f.txt")" = stale ] && grep -qi 'failed-out' <<<"$ERR" \
    && ok "stale file that cannot be removed: warning, no write, same report" || fail "unremovable stale file (rc $RC)"
  chmod 755 "$RO"
fi
run mixed --timeout 60 --failed-out "$F"
[ -z "$(ls -A "$T/out-dir" | grep -v -e '^failed.txt$' || true)" ] && ok "no temp file left beside the file" || fail "temp file left: $(ls -A "$T/out-dir")"

# --- make passes the flag through (dry run: nothing is executed) ----------------------
echo "make passes --failed-out"
for tgt in health-check dev-health-check; do
  line="$(make -C "$REPO" -n "$tgt" failed_out=/abs/p.txt 2>&1 | grep 'assert-healthy.sh')"
  case "$line" in *"--failed-out /abs/p.txt"*) ok "$tgt passes it" ;; *) fail "$tgt: $line" ;; esac
  line="$(make -C "$REPO" -n "$tgt" 2>&1 | grep 'assert-healthy.sh')"
  case "$line" in *failed-out*) fail "$tgt adds the flag unasked: $line" ;; *) ok "$tgt adds nothing without it" ;; esac
done

echo
if [ "$FAILS" -ne 0 ]; then echo "$FAILS FAILED"; exit 1; fi
echo "all passed"
