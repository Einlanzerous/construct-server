#!/usr/bin/env bash
# test-runner-oom-recovery.sh — runner-oom-recovery.sh against real systemd and real OOM kills
#
# Makes three stand-in runners named actions.runner.Zztest-*, each capped at 64 MB, and has a
# child of theirs run out of memory. On a GitHub-hosted machine they are system units. On any
# other machine they are the caller's own `systemctl --user` units, so no sudo is needed and
# no real runner can be touched. Takes about a minute.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/runner-oom-recovery.sh"
export RUNNER_OWNER=Zztest
if [ "${RUNNER_ENVIRONMENT:-}" = github-hosted ]; then
  as=(sudo env "RUNNER_OWNER=$RUNNER_OWNER") sc=(sudo systemctl) dir=/etc/systemd/system
else
  export RUNNER_OOM_USER=1
  as=(env) sc=(systemctl --user) dir="$XDG_RUNTIME_DIR/systemd/user"
  mkdir -p "$dir"
fi
drop_in="$dir/actions.runner.Zztest-.service.d/10-oom-recovery.conf"
a=actions.runner.Zztest-one.a.service
b=actions.runner.Zztest-two.b.service
c=actions.runner.Zztest-three.c.service
tmp=$(mktemp -d)

cleanup() {
  "${sc[@]}" stop "$a" "$b" "$c" 2>/dev/null || true
  "${sc[@]}" reset-failed "$a" "$b" "$c" 2>/dev/null || true
  "${as[@]}" rm -rf "$dir/$a" "$dir/$b" "$dir/$c" "$(dirname "$drop_in")"
  "${sc[@]}" daemon-reload
  rm -rf "$tmp"
}
trap cleanup EXIT

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; "${sc[@]}" status "$a" "$b" "$c" --no-pager >&2 || true; exit 1; }
prop() { "${sc[@]}" show -p "$1" --value "$2"; }
wait_for() { # <seconds> <property> <value> <unit>
  local i
  for ((i = 0; i < $1 * 2; i++)); do
    [ "$(prop "$2" "$4")" != "$3" ] || return 0
    sleep 0.5
  done
  return 1
}

# The stand-in: when its trigger file appears, a child eats memory until it is killed.
cat >"$tmp/runner.sh" <<'EOF'
while :; do
  if [ -e "$1" ]; then
    rm -f "$1"
    bash -c 's=x; while :; do s=$s$s; done'
    echo "$?" >"$1.exit"
  fi
  sleep 0.2
done
EOF
chmod 777 "$tmp"
make_unit() { # <unit> <trigger>
  "${as[@]}" tee "$dir/$1" >/dev/null <<EOF
[Service]
ExecStart=/bin/bash $tmp/runner.sh $tmp/$2
MemoryMax=64M
MemorySwapMax=0
KillMode=process
EOF
}

make_unit "$a" a
make_unit "$c" c
"${sc[@]}" daemon-reload
"${sc[@]}" start "$a" "$c"

"$script" >/dev/null && fail "the check passes with nothing installed"
pass "the check fails before the install"

pid_c=$(prop MainPID "$c") # stays up from before the install to the end
touch "$tmp/a"
wait_for 15 ActiveState failed "$a" || fail "without the settings, the runner should stop"
[ "$(prop Result "$a")" = oom-kill ] || fail "stopped for another reason: $(prop Result "$a")"
pass "without the settings, one killed job process takes the runner down"

"${as[@]}" "$script" --fix >"$tmp/out" || { cat "$tmp/out"; fail "--fix"; }
wait_for 5 ActiveState active "$a" || fail "--fix did not start the runner that was down"
pass "--fix installs, and starts the runner that was down"

before=$(stat -c '%i %Y' "$drop_in") pid=$(prop MainPID "$a")
"${as[@]}" "$script" --fix >/dev/null || fail "second --fix"
[ "$(stat -c '%i %Y' "$drop_in") $(prop MainPID "$a")" = "$before $pid" ] || fail "a second --fix changed something"
pass "a second --fix changes nothing and restarts nothing"

survives() { # <unit> <trigger> <pid it must keep>
  rm -f "$tmp/$2.exit"
  touch "$tmp/$2"
  for _ in $(seq 30); do [ ! -s "$tmp/$2.exit" ] || break; sleep 0.5; done
  [ "$(cat "$tmp/$2.exit" 2>/dev/null)" = 137 ] || fail "the job process was not killed"
  sleep 2
  [ "$(prop ActiveState "$1") $(prop MainPID "$1")" = "active $3" ] || fail "$1 did not survive"
}
survives "$a" a "$pid"
pass "with the settings, the job process dies and the runner stays up"
survives "$c" c "$pid_c"
pass "the same for a runner that was already running at the install, with no restart"

make_unit "$b" b
"${sc[@]}" daemon-reload
"${sc[@]}" start "$b"
"$script" >/dev/null || fail "a runner added later is not covered"
pass "a runner added later is covered without running the script again"

"${sc[@]}" kill --kill-whom=main --signal=KILL "$a"
wait_for 45 ActiveState active "$a" || fail "a killed runner did not come back"
[ "$(prop MainPID "$a")" != "$pid" ] || fail "the runner was never killed"
pass "a runner that is killed itself comes back"

"${as[@]}" "$script" --remove >/dev/null
[ "$(prop OOMPolicy "$a") $(prop Restart "$a")" = "stop no" ] || fail "--remove left settings behind"
[ ! -e "$drop_in" ] || fail "--remove left the file"
pass "--remove restores the defaults"
