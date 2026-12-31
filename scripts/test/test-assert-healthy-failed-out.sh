#!/usr/bin/env bash
# test-assert-healthy-failed-out.sh — scripts/assert-healthy.sh against a mock docker
# (SERV-566): the golden stdout and exit code with no flag, the --failed-out file and its
# contract, the unreadable-container report, and the Makefile pass-through.
#
# Never reaches a real Docker daemon: PATH starts with scripts/test/assert-healthy-mock.
# RECORD_GOLDEN=1 rewrites the goldens from whatever script this runs against; the
# committed ones were recorded from origin/main 7a04d14's script, before any change.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
SCRIPT="${ASSERT_HEALTHY:-$REPO/scripts/assert-healthy.sh}"
GOLDEN="$HERE/fixtures/assert-healthy"
T="$(mktemp -d)"; trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT
FAILS=0
ok()   { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; FAILS=$((FAILS + 1)); }

ROOT="$T/root"; mkdir -p "$ROOT"; : >"$ROOT/docker-compose.yml"

# --- scenarios: a directory the mock docker reads -------------------------------------
FAR=9999999999   # a probe time after the script started, so nothing reads as stale
scn() { rm -rf "$T/s/$1"; mkdir -p "$T/s/$1/c"; : >"$T/s/$1/ids"; }
# ctr SCN ID SERVICE STATUS-LINE [EXIT-LINE]
ctr() {
  local d="$T/s/$1/c/$2"; mkdir -p "$d"
  echo "$2" >>"$T/s/$1/ids"; echo "$3" >"$d/service"; echo "$4" >"$d/status"
  [ -z "${5:-}" ] || echo "$5" >"$d/exit"
  echo "last log line of $2" >"$d/logs"
}
HEALTHY="running healthy 0 $FAR"
s_healthy()     { scn healthy;     ctr healthy a1 web "/web $HEALTHY"; ctr healthy a2 api "/api $HEALTHY"; }
s_unhealthy()   { scn unhealthy;   ctr unhealthy a1 web "/web $HEALTHY"; ctr unhealthy a2 api "/api-1 running unhealthy 3 $FAR"; }
s_notrunning()  { scn notrunning;  ctr notrunning a1 web "/web $HEALTHY"; ctr notrunning a2 worker "/worker-1 exited none 0 0"; }
s_starting()    { scn starting;    ctr starting a1 web "/web $HEALTHY"; ctr starting a2 amber "/amber running starting 0"; }
s_nocheck()     { scn nocheck;     ctr nocheck a1 web "/web $HEALTHY"; ctr nocheck a2 pg "/pg running none 0 0"; }
s_oneshot_ok()  { scn oneshot_ok;  ctr oneshot_ok a1 web "/web $HEALTHY"; ctr oneshot_ok a2 init "/init exited none 0 0" "0 true"; }
s_oneshot_bad() { scn oneshot_bad; ctr oneshot_bad a1 web "/web $HEALTHY"; ctr oneshot_bad a2 init "/init exited none 0 0" "1 true"; }
# zeta before alpha, and two containers of one service, to see sorting and uniqueness
s_mixed() {
  scn mixed
  ctr mixed a1 web "/web $HEALTHY"
  ctr mixed a2 zeta "/zeta-1 running unhealthy 5 $FAR"
  ctr mixed a3 alpha "/alpha-1 exited none 0 0"
  ctr mixed a4 zeta "/zeta-2 running unhealthy 5 $FAR"
  ctr mixed a5 ok-init "/ok-init exited none 0 0" "0 true"
  ctr mixed a6 bad-init "/bad-init exited none 0 0" "1 true"
}
s_vanish_one() {
  scn vanish_one; ctr vanish_one a1 web "/web $HEALTHY"; ctr vanish_one a2 api "/api $HEALTHY"
  touch "$T/s/vanish_one/c/a2/fail_status"
}
s_vanish_all() {
  scn vanish_all; ctr vanish_all a1 web "/web $HEALTHY"; ctr vanish_all a2 api "/api $HEALTHY"
  touch "$T/s/vanish_all/c/a1/fail_status" "$T/s/vanish_all/c/a2/fail_status"
}
# the only broken container's label read fails
s_nolabel() {
  scn nolabel; ctr nolabel a1 web "/web $HEALTHY"; ctr nolabel a2 api "/api-1 running unhealthy 3 $FAR"
  touch "$T/s/nolabel/c/a2/fail_label"
}
s_nolabel_one() {   # one of two broken containers: the other's name must not make a partial file
  scn nolabel_one; ctr nolabel_one a1 web "/web running unhealthy 3 $FAR"; ctr nolabel_one a2 api "/api-1 running unhealthy 3 $FAR"
  touch "$T/s/nolabel_one/c/a2/fail_label"
}
for f in healthy unhealthy notrunning starting nocheck oneshot_ok oneshot_bad mixed vanish_one vanish_all nolabel nolabel_one; do "s_$f"; done

# run SCENARIO ARGS... -> sets OUT, ERR, RC. Never touches a real daemon.
run() {
  local s="$1"; shift
  RC=0
  PATH="$HERE/assert-healthy-mock:$PATH" MOCK_DOCKER_DIR="$T/s/$s" DEPLOY_ROOT="$ROOT" \
    "$SCRIPT" "$@" >"$T/out" 2>"$T/err" || RC=$?
  OUT="$(cat "$T/out"; echo "exit=$RC")"; ERR="$(cat "$T/err")"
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
golden healthy     healthy     --timeout 0
golden unhealthy   unhealthy   --timeout 0
golden notrunning  notrunning  --timeout 0
golden starting    starting    --timeout 0
golden nocheck     nocheck     --timeout 0
golden oneshot_ok  oneshot_ok  --timeout 0
golden oneshot_bad oneshot_bad --timeout 0
golden mixed       mixed       --timeout 0
golden warn_only   mixed       --timeout 0 --warn-only
golden service_arg unhealthy   --timeout 0 api
[ -z "${RECORD_GOLDEN:-}" ] || exit 0

# --- the file --------------------------------------------------------------------------
F="$T/out-dir/failed.txt"; mkdir -p "$T/out-dir"
# expect NAME SCENARIO WANT_RC WANT_FILE ARGS...   WANT_FILE: ABSENT, or the exact content
expect() {
  local name="$1" s="$2" want_rc="$3" want_file="$4"; shift 4
  rm -f "$F"; run "$s" --timeout 0 --failed-out "$F" "$@"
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

echo "--failed-out: could not tell leaves no file"
expect "label read fails (exit 1)"             nolabel 1 ABSENT
expect "label read fails (--warn-only, exit 0)" nolabel 0 ABSENT --warn-only
expect "one of two labels fails: no partial file" nolabel_one 1 ABSENT
grep -q 'could not' <<<"$ERR" && ok "a warning on stderr" || fail "no warning on stderr"
expect "one container vanishes: report, exit 1, no file" vanish_one 1 ABSENT
expect "every container vanishes: exit 1, no file"       vanish_all 1 ABSENT

echo "unreadable container: reported, red, never a crash"
for s in vanish_one vanish_all; do
  for flag in "" "--failed-out $T/out-dir/x.txt"; do
    # shellcheck disable=SC2086
    run "$s" --timeout 0 $flag
    [ "$RC" -eq 1 ] && ok "$s ${flag:+with flag }exits 1" || fail "$s ${flag:+with flag }rc $RC, want 1"
  done
  run "$s" --timeout 0
  grep -q 'COULD NOT BE READ' <<<"$OUT" && ok "$s: report line" || fail "$s: no report line"
  grep -q 'subscript' <<<"$ERR" && fail "$s: bad array subscript" || ok "$s: no bad array subscript"
  run "$s" --timeout 0 --warn-only
  [ "$RC" -eq 0 ] && ok "$s: --warn-only exits 0" || fail "$s: --warn-only rc $RC, want 0"
done
run vanish_one --timeout 0
grep -q 'healthy: 1 ' <<<"$OUT" && ok "the readable container is still counted" || fail "readable container lost"

echo "exit 2 leaves no file, and a stale file is removed first"
echo stale >"$F"; run unhealthy --failed-out "$F" --bogus
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "--failed-out F --bogus: exit 2, no F" || fail "--bogus: rc $RC, F exists: $([ -e "$F" ] && echo yes || echo no)"
echo stale >"$F"; run unhealthy --failed-out "$F" --timeout x
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "--failed-out F --timeout x: exit 2, no F" || fail "--timeout x: rc $RC"
echo stale >"$F"; run unhealthy --timeout 0 --failed-out
[ "$RC" -eq 2 ] && ok "--failed-out with no value: exit 2" || fail "no value: rc $RC"
echo stale >"$F"; run unhealthy --timeout 0 --failed-out relative.txt
[ "$RC" -eq 2 ] && [ ! -e "$T/relative.txt" ] && [ -e "$F" ] && grep -q "absolute path" <<<"$ERR" && ok "a relative path: exit 2, nothing touched" || fail "relative: rc $RC"
echo stale >"$F"; run unhealthy --failed-out "$F" --timeout 0
[ "$(cat "$F")" = api ] && ok "a stale file is replaced" || fail "stale file survived"
# the other exit-2 paths: no docker, no deploy root, no containers
BIN="$T/bin-nodocker"; mkdir -p "$BIN"
for c in rm mktemp sort sed cat mv chmod date; do ln -s "$(command -v $c)" "$BIN/$c"; done
echo stale >"$F"; RC=0
env PATH="$BIN" DEPLOY_ROOT="$ROOT" "$(command -v bash)" "$SCRIPT" --failed-out "$F" >/dev/null 2>&1 || RC=$?
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "no docker: exit 2, no file" || fail "no docker: rc $RC"
echo stale >"$F"; RC=0
PATH="$HERE/assert-healthy-mock:$PATH" MOCK_DOCKER_DIR="$T/s/healthy" DEPLOY_ROOT="$T/nowhere" "$SCRIPT" --failed-out "$F" >/dev/null 2>&1 || RC=$?
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "no deploy root: exit 2, no file" || fail "no deploy root: rc $RC"
scn empty; echo stale >"$F"; run empty --failed-out "$F"
[ "$RC" -eq 2 ] && [ ! -e "$F" ] && ok "no containers: exit 2, no file" || fail "no containers: rc $RC"

# --- a failed write never changes the report or the exit code -------------------------
echo "a write that fails changes nothing else"
run unhealthy --timeout 0; BASE_OUT="$OUT"
run unhealthy --timeout 0 --failed-out "$T/missing-dir/f.txt"
[ "$OUT" = "$BASE_OUT" ] && ok "missing directory: same stdout and exit code" || fail "missing directory changed the report (rc $RC)"
grep -qi 'failed-out' <<<"$ERR" && ok "missing directory: a warning" || fail "missing directory: no warning"
run healthy --timeout 0; BASE_OK="$OUT"
run healthy --timeout 0 --failed-out "$T/missing-dir/f.txt"
[ "$OUT" = "$BASE_OK" ] && ok "healthy stack stays green when the write fails" || fail "healthy stack changed (rc $RC)"
if [ "$(id -u)" -eq 0 ]; then
  echo "  skip  read-only directory cases (running as root; chmod does not bind)"
else
  RO="$T/ro"; mkdir -p "$RO"; chmod 555 "$RO"
  run unhealthy --timeout 0 --failed-out "$RO/f.txt"
  [ "$OUT" = "$BASE_OUT" ] && [ -z "$(ls -A "$RO")" ] && ok "read-only directory: no file, no temp file, same report" || fail "read-only directory (rc $RC, left: $(ls -A "$RO"))"
  chmod 755 "$RO"; echo stale >"$RO/f.txt"; chmod 555 "$RO"
  run unhealthy --timeout 0 --failed-out "$RO/f.txt"
  [ "$OUT" = "$BASE_OUT" ] && [ "$(cat "$RO/f.txt")" = stale ] && grep -qi 'failed-out' <<<"$ERR" \
    && ok "stale file that cannot be removed: warning, no write, same report" || fail "unremovable stale file (rc $RC)"
  chmod 755 "$RO"
fi
run mixed --timeout 0 --failed-out "$F"
[ -z "$(ls -A "$T/out-dir" | grep -v -e '^failed.txt$' -e '^x.txt$' || true)" ] && ok "no temp file left beside the file" || fail "temp file left: $(ls -A "$T/out-dir")"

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
