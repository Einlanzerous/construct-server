#!/usr/bin/env bash
# Tests for scripts/init_runner.sh (SERV-530), and the --only option it needs from
# scripts/runner-node-path.sh.
#
# Nothing here touches a real runner, systemd or GitHub. `id`, `getent`, `runuser`,
# `systemctl`, `journalctl` and `gh` are stand-ins, and the runner package `gh` serves is
# a fake one whose config.sh and svc.sh keep the real ones' contract. The listener and
# worker are real processes, so finding and stopping them is tested for real.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SCRIPT="$HERE/../init_runner.sh"
NODE_PATH_SCRIPT="$HERE/../runner-node-path.sh"
ME=$(id -un)
CANARY="CANARY-REGISTRATION-TOKEN-5f1c"
WORK=$(mktemp -d)
WORK=$(readlink -f "$WORK")
pass=0 fail=0

kill_all() { # only processes whose binary is inside this test's own folder
  local pid
  for pid in $(pgrep -x 'Runner\.(Listener|Worker)'); do
    [[ "$(readlink "/proc/$pid/exe" 2>/dev/null)" != "$WORK"/* ]] || kill -9 "$pid" 2>/dev/null
  done
}
trap 'kill_all; rm -rf "$WORK"' EXIT

ok() { pass=$((pass + 1)); echo "  ok   $1"; }
bad() { fail=$((fail + 1)); echo "  FAIL $1"; sed 's/^/       | /' "$T/out"; }
check() { local what=$1; shift; if "$@"; then ok "$what"; else bad "$what"; fi; }
rc_is() { [ "$rc" = "$1" ]; }
says() { grep -Fq -- "$1" "$T/out"; }
called() { grep -Eq -- "$1" "$T/calls.log"; }
not() { ! "$@"; }

# ── Stand-ins ────────────────────────────────────────────────────────────────
stub() { cat >"$1"; chmod +x "$1"; }

setup() {
  echo "$1"
  kill_all
  T="$WORK/case-$((pass + fail))"
  HOME_DIR="$T/home"
  RUNNERS="$HOME_DIR/runners"
  NODE_DIR="$HOME_DIR/.local/share/fnm/aliases/default/bin"
  mkdir -p "$T/bin" "$T/units" "$RUNNERS" "$NODE_DIR"
  : >"$T/calls.log"
  : >"$T/out"
  echo true >"$T/private"
  echo '{"runners":[]}' >"$T/runners.json"
  cp "$WORK/package.tar.gz" "$T/package.tar.gz"

  stub "$NODE_DIR/node" <<<$'#!/bin/bash\necho v24.0.0'
  stub "$T/bin/id" <<'STUB'
#!/bin/bash
if [ "$*" = -u ]; then echo "${FAKE_UID:-0}"; else exec /usr/bin/id "$@"; fi
STUB
  stub "$T/bin/getent" <<STUB
#!/bin/bash
echo "$ME:x:1:1::$HOME_DIR:/bin/bash"
STUB
  stub "$T/bin/runuser" <<STUB
#!/bin/bash
echo "runuser \$*" >>"$T/calls.log"
[ "\$1 \$2 \$3" = "-u $ME --" ] || exit 97
shift 3
IN_USER=1 exec "\$@"
STUB
  # gh sits beside node because as_user starts from an empty environment
  stub "$NODE_DIR/gh" <<STUB
#!/bin/bash
T="$T"
echo "gh \$*" >>"\$T/calls.log"
jq_expr=. method=GET
args=("\$@")
for ((i = 0; i < \$#; i++)); do
  case "\${args[i]}" in
    --jq) jq_expr="\${args[i + 1]}" ;;
    -X) method="\${args[i + 1]}" ;;
    --dir) out="\${args[i + 1]}" ;;
  esac
done
case "\$*" in
  "release download"*) cp "\$T/package.tar.gz" "\$out/actions-runner-linux-\$(cat "\$T/arch")-9.9.9.tar.gz" ;;
  *actions/runner/releases/latest*)
    jq -rn --arg a "\$(cat "\$T/arch")" --arg d "sha256:\$(cat "\$T/digest")" \
      '{tag_name: "v9.9.9", assets: [{name: "other", digest: "x"}, {name: "actions-runner-linux-\(\$a)-9.9.9.tar.gz", digest: \$d}]}' | jq -r "\$jq_expr" ;;
  *registration-token*)
    [ "\$method" = POST ] && [ ! -e "\$T/no-token" ] || { echo "HTTP 403" >&2; exit 1; }
    jq -rn '{token: "$CANARY"}' | jq -r "\$jq_expr" ;;
  *actions/runners*) jq -r "\$jq_expr" "\$T/runners.json" ;;
  *repos/Einlanzerous/missing*) echo "HTTP 404" >&2; exit 1 ;;
  "api repos/"*)
    jq -rn --arg r "\${2#repos/}" --argjson p "\$(cat "\$T/private")" '{full_name: \$r, private: \$p}' | jq -r "\$jq_expr" ;;
  *) exit 98 ;;
esac
STUB
  case "$(uname -m)" in aarch64) echo arm64 ;; *) echo x64 ;; esac >"$T/arch"
  sha256sum "$T/package.tar.gz" | cut -d' ' -f1 >"$T/digest"
  stub "$T/bin/journalctl" <<STUB
#!/bin/bash
echo "Listening for Jobs"
STUB
  # A unit is \$T/units/<name>, holding its folder; .enabled and .pid sit beside it.
  stub "$T/bin/systemctl" <<STUB
#!/bin/bash
T="$T"
verb=\$1 unit="\${!#}"
f="\$T/units/\$unit"
alive() { [ -s "\$f.pid" ] && kill -0 "\$(cat "\$f.pid")" 2>/dev/null; }
case "\$verb" in cat|is-*|show) ;; *) echo "systemctl \$*" >>"\$T/calls.log" ;; esac
case "\$verb" in
  daemon-reload) ;;
  cat) [ -e "\$f" ] ;;
  is-enabled) if [ -e "\$f.enabled" ]; then echo enabled; else echo disabled; exit 1; fi ;;
  is-active) if alive; then echo active; else echo inactive; exit 3; fi ;;
  show) case "\$*" in *WorkingDirectory*) cat "\$f" ;; *) cat "\$T/unit-user" ;; esac ;;
  enable) touch "\$f.enabled" ;;
  disable) rm -f "\$f.enabled" ;;
  start)
    [ ! -e "\$T/start-fails" ] || exit 1
    "$T/listen" "\$(cat "\$f")" >"\$f.pid" ;;
  stop) ! alive || { kill "\$(cat "\$f.pid")"; sleep 0.3; }; rm -f "\$f.pid" ;;
  *) exit 98 ;;
esac
STUB
  echo "$ME" >"$T/unit-user"
  # Starts a folder's listener as runsvc.sh does: in the folder, with .path as PATH.
  # Second argument: how it treats SIGINT. Prints the pid.
  stub "$T/listen" <<'STUB'
#!/bin/bash
cd "$1" || exit 1
env -i PATH="$(cat .path)" "$1/bin/Runner.${3:-Listener}" -e "\$SIG{INT} = '${2:-DEFAULT}'; sleep 1 while 1" \
  </dev/null >/dev/null 2>&1 9<&- &
echo $!
STUB
}

# The fake runner package, built once.
build_package() {
  local p="$WORK/package"
  mkdir -p "$p/bin"
  cp "$(readlink -f "$(command -v perl)")" "$p/bin/Runner.Listener"
  cp "$p/bin/Runner.Listener" "$p/bin/Runner.Worker"
  stub "$p/config.sh" <<STUB
#!/bin/bash
cd "\$(dirname "\$0")" || exit 1
T=\$(readlink -f ../../..)
echo "config.sh \$*" >>"\$T/calls.log"
[ -z "\$SUDO_USER" ] || exit 95 # sudo's environment must not reach it
[ "\$ACTIONS_RUNNER_INPUT_TOKEN" = "$CANARY" ] || { echo "no token"; exit 96; }
while [ \$# -gt 0 ]; do
  case "\$1" in --url) url=\$2 ;; --name) name=\$2 ;; --replace|--labels|--token) exit 94 ;; esac
  shift
done
echo "a careless log line: \$ACTIONS_RUNNER_INPUT_TOKEN"
[ ! -e "\$T/config-fails" ] || exit 1
echo "\$PATH" >.path
printf '{\n  "agentName": "%s",\n  "gitHubUrl": "%s"\n}\n' "\$name" "\$url" >.runner
slug=\${url#https://github.com/}
sed "s/@NAME@/actions.runner.\${slug/\//-}.\$name.service/" svc.template >svc.sh
chmod +x svc.sh
jq --arg n "\$name" '.runners += [{name: \$n, status: "online", busy: false}]' "\$T/runners.json" >"\$T/r" && mv "\$T/r" "\$T/runners.json"
STUB
  cat >"$p/svc.template" <<'STUB'
#!/bin/bash
SVC_NAME="@NAME@"
T=$(readlink -f ../../..)
echo "svc.sh $*" >>"$T/calls.log"
[ -z "$IN_USER" ] || exit 95 # svc.sh is the root half
f="$T/units/$SVC_NAME"
case "$1" in
  install)
    [ ! -e "$f" ] || { echo "error: exists $f"; exit 1; }
    pwd >"$f"
    [ ! -e "$T/install-fails" ] || { echo "Failed: half way"; exit 1; }
    systemctl enable "$SVC_NAME" && echo "$SVC_NAME" >.service ;;
  start) systemctl start "$SVC_NAME" || { echo "Failed: failed to start"; exit 1; } ;;
  uninstall) systemctl stop "$SVC_NAME"; systemctl disable "$SVC_NAME"; rm -f "$f" .service ;;
esac
STUB
  tar -czf "$WORK/package.tar.gz" -C "$p" .
}

run() {
  env PATH="$T/bin:$PATH" SUDO_USER="$ME" INIT_RUNNER_WAIT_SECS=0 INIT_RUNNER_STOP_SECS=2 "${EXTRA[@]}" \
    "$SCRIPT" "$@" >"$T/out" 2>&1
  rc=$?
  cat "$T/out" >>"$T/all-output"
}
EXTRA=(A=)

# A runner someone registered by hand: `by_hand <folder> <repo> [<runner>]`
by_hand() {
  local dir="$RUNNERS/$1" name="${3:-$2-runner}"
  mkdir -p "$dir"
  tar -xzf "$WORK/package.tar.gz" -C "$dir"
  (cd "$dir" && env -u SUDO_USER ACTIONS_RUNNER_INPUT_TOKEN="$CANARY" ./config.sh \
    --url "https://github.com/Einlanzerous/$2" --name "$name" >/dev/null)
  echo "/run/user/1000/fnm_multishells/1_2/bin:/usr/bin:/bin" >"$dir/.path"
  : >"$T/calls.log"
}
snapshot() { # everything a second run could change
  (cd "$T" && find home units -type f -printf '%p %T@ %s %i\n' | sort; pgrep -x Runner.Listener | sort; cat runners.json)
}
unit_of() { echo "$T/units/actions.runner.Einlanzerous-$1.${2:-$1-runner}.service"; }
is_up() { [ -e "$(unit_of "$1").enabled" ] && kill -0 "$(cat "$(unit_of "$1").pid")" 2>/dev/null; }
pinned() { [ "$(cut -d: -f1 "$RUNNERS/$1/.path")" = "$NODE_DIR" ] && ! grep -q multishell "$RUNNERS/$1/.path"; }
no_token() { ! grep -rFq --exclude=gh --exclude=config.sh -- "$CANARY" "$T"; }
nothing_done() { ! called '^(svc.sh|config.sh|systemctl)|registration-token|release download'; }

build_package

# ── A new runner ─────────────────────────────────────────────────────────────
setup "a new runner"
run newsvc
check "exits 0" rc_is 0
check "is in <service>-runner" test -f "$RUNNERS/newsvc-runner/.runner"
check "is enabled and running" is_up newsvc
check "node is pinned" pinned newsvc-runner
check "is named <repo>-runner, with no --replace, --labels or --token" \
  grep -Fxq "config.sh --unattended --url https://github.com/Einlanzerous/newsvc --name newsvc-runner --work _work" "$T/calls.log"
check "the service runs as the user" called "^svc.sh install $ME\$"
check "leaves no download behind" test -z "$(find "$RUNNERS" -maxdepth 1 -name '.init-runner*')"
check "the token is in no output, argument, log or file" no_token
check "and config.sh's own mention of it was filtered" says "a careless log line: ***"

before=$(snapshot)
: >"$T/calls.log"
run newsvc
check "a second run exits 0" rc_is 0
check "says nothing changed" says "Nothing was changed"
check "changed nothing" test "$before" = "$(snapshot)"
check "ran no installer" nothing_done

setup "a new runner, with another repo name"
run llt --repo legislator-lookup-tool-cc
check "exits 0" rc_is 0
check "uses the service for the folder" test -f "$RUNNERS/llt-runner/.runner"
check "uses the repo for the runner" is_up legislator-lookup-tool-cc

setup "a download that does not match GitHub's checksum"
echo garbage >>"$T/package.tar.gz"
run newsvc
check "fails" rc_is 1
check "leaves no folder" test -z "$(ls -A "$RUNNERS")"
check "never registers" not called registration-token

setup "GitHub gives no token, then does"
touch "$T/no-token"
run newsvc
check "fails" rc_is 1
rm "$T/no-token"
run newsvc
check "a rerun finishes the job" rc_is 0
check "without downloading again" test "$(grep -c '^gh release download' "$T/calls.log")" = 1

setup "registration fails"
touch "$T/config-fails"
run newsvc
check "fails" rc_is 1
check "installs nothing" not called '^svc.sh'
check "the token is still nowhere" no_token

# ── Registered, but not a service ────────────────────────────────────────────
setup "registered, not running"
by_hand old old
run old
check "exits 0" rc_is 0
check "uses the existing folder" test ! -e "$RUNNERS/old-runner"
check "does not register again" not called '^config.sh|registration-token'
check "is enabled and running" is_up old
check "node is pinned" pinned old

for sigint in DEFAULT IGNORE; do
  setup "started by hand (SIGINT: $sigint)"
  by_hand old-runner old
  by_hand neighbour neighbour
  neighbour_path=$(cat "$RUNNERS/neighbour/.path")
  pid=$("$T/listen" "$RUNNERS/old-runner" "$sigint")
  other=$("$T/listen" "$RUNNERS/neighbour")
  sleep 0.3
  run old
  check "exits 0" rc_is 0
  check "stopped the hand-run one" not kill -0 "$pid" 2>/dev/null
  check "is enabled and running" is_up old
  check "node is pinned" pinned old-runner
  check "left another runner's process alone" kill -0 "$other"
  check "left another runner's .path alone" test "$neighbour_path" = "$(cat "$RUNNERS/neighbour/.path")"
done

setup "the install fails half way, then works"
by_hand old-runner old
"$T/listen" "$RUNNERS/old-runner" >/dev/null
sleep 0.3
touch "$T/install-fails"
run old
check "fails" rc_is 1
check "says the runner is stopped and how to start it" says "is STOPPED now. Run this again"
rm "$T/install-fails"
run old
check "a rerun recovers" rc_is 0
check "is enabled and running" is_up old

# ── Busy ─────────────────────────────────────────────────────────────────────
setup "busy: a job's process is running"
by_hand old-runner old
pid=$("$T/listen" "$RUNNERS/old-runner")
worker=$("$T/listen" "$RUNNERS/old-runner" DEFAULT Worker)
sleep 0.3
before=$(snapshot)
run old
check "exits 3" rc_is 3
check "says why" says "has a job in progress"
check "changed nothing" test "$before" = "$(snapshot)"
check "stopped nothing" kill -0 "$pid" "$worker"
check "ran no installer" nothing_done

setup "busy: only GitHub says so"
by_hand old-runner old
sed -i 's/"busy": false/"busy": true/' "$T/runners.json"
run old
check "exits 3" rc_is 3
check "ran no installer" nothing_done

setup "busy, and already set up"
run newsvc
sed -i 's/"busy": false/"busy": true/' "$T/runners.json"
run newsvc
check "exits 0: there is nothing to do" rc_is 0

# ── Installed, with something wrong ──────────────────────────────────────────
setup "installed, then stopped and disabled"
run newsvc
PATH="$T/bin:$PATH" systemctl stop "$(basename "$(unit_of newsvc)")"
rm "$(unit_of newsvc).enabled"
: >"$T/calls.log"
run newsvc
check "exits 0" rc_is 0
check "is enabled and running" is_up newsvc
check "without reinstalling" not called '^svc.sh install'

setup "installed and running, with a stale .path"
run newsvc
echo "/run/user/1000/fnm_multishells/1_2/bin:/usr/bin:/bin" >"$RUNNERS/newsvc-runner/.path"
old_pid=$(cat "$(unit_of newsvc).pid")
run newsvc
check "exits 0" rc_is 0
check "node is pinned" pinned newsvc-runner
check "was restarted" not kill -0 "$old_pid" 2>/dev/null
check "is running" is_up newsvc

setup "the service will not start"
touch "$T/start-fails"
run newsvc
check "fails" rc_is 1
check "says so" says "could not start"

setup "offline at GitHub"
run newsvc
sed -i 's/"online"/"offline"/' "$T/runners.json"
run newsvc
check "fails" rc_is 1
check "names the check" says "FAILED  online at GitHub"

setup "a unit that runs as another user"
run newsvc
echo root >"$T/unit-user"
: >"$T/calls.log"
run newsvc
check "fails" rc_is 1
check "touches nothing" nothing_done

# ── Refusals ─────────────────────────────────────────────────────────────────
setup "a public repo"
echo false >"$T/private"
run newsvc
check "is refused" rc_is 1
check "says why" says "is public"
check "did nothing" nothing_done
run newsvc --allow-public
check "--allow-public overrides it" rc_is 0

setup "arguments"
run
check "a missing service exits 2" rc_is 2
check "prints the usage" says "sudo scripts/init_runner.sh <service>"
run ../etc
check "a path is not a service" rc_is 2
run newsvc --replace
check "--replace is not an option" rc_is 2
run newsvc --repo
check "--repo needs a value" rc_is 2
run --help
check "--help exits 0" rc_is 0
check "none of them called GitHub" test ! -s "$T/calls.log"

setup "the wrong user"
EXTRA=(FAKE_UID=1000)
run newsvc
check "without sudo it stops" rc_is 1
EXTRA=(SUDO_USER=root)
run newsvc
check "as root itself it stops" rc_is 1
EXTRA=(A=)
check "did nothing" test ! -s "$T/calls.log"

setup "a repo that GitHub does not know"
run missing
check "is refused" rc_is 1
check "did nothing" nothing_done

setup "GitHub already has a runner, and the folder is gone"
echo '{"runners":[{"name":"newsvc-runner","status":"offline","busy":false}]}' >"$T/runners.json"
run newsvc
check "is refused, not replaced" rc_is 1
check "names it" says "already has a runner at GitHub (newsvc-runner)"
check "did nothing" nothing_done

setup "registered here, unknown at GitHub"
by_hand old-runner old
echo '{"runners":[]}' >"$T/runners.json"
run old
check "is refused" rc_is 1
check "did nothing" nothing_done

setup "the folder belongs to another repo"
by_hand old-runner something-else
run old
check "is refused" rc_is 1
check "names the other repo" says "is registered to https://github.com/Einlanzerous/something-else"

setup "two folders for one service"
by_hand old old
by_hand old-runner old
run old
check "is refused" rc_is 1

setup "a folder that is not a runner"
mkdir "$RUNNERS/newsvc-runner"
echo keep >"$RUNNERS/newsvc-runner/notes"
run newsvc
check "is refused" rc_is 1
check "is left alone" test "$(cat "$RUNNERS/newsvc-runner/notes")" = keep

# ── runner-node-path.sh --only ───────────────────────────────────────────────
setup "runner-node-path.sh --only"
by_hand one one
by_hand two two
two=$(cat "$RUNNERS/two/.path")
only() { RUNNERS_ROOT="$RUNNERS" NODE_BIN_DIR="$NODE_DIR" "$NODE_PATH_SCRIPT" "$@" >"$T/out" 2>&1; rc=$?; }
only --only one
check "a bad .path fails the check" rc_is 1
only --only one --fix
check "--fix exits 0 with a bad neighbour" rc_is 0
check "fixes that one" pinned one
check "leaves the other" test "$two" = "$(cat "$RUNNERS/two/.path")"
only --only nope
check "an unknown name exits 2" rc_is 2
only --fix
check "without it, every runner is fixed" pinned two

# Every case's whole folder, once more: output, call log, arguments, runner files.
T="$WORK"
if grep -rFl --exclude=gh --exclude=config.sh -- "$CANARY" "$WORK" >"$T/out"; then
  bad "the token appears somewhere"
else
  ok "the token appears nowhere in any case"
fi

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
