#!/usr/bin/env bash
# runner-oom-recovery.sh — Keep every self-hosted runner up when a job runs out of memory
#
# When the kernel kills one process of a CI job, systemd's default (OOMPolicy=stop) stops
# the whole runner, and a runner unit has no restart policy, so it stays down until someone
# starts it with sudo (SERV-569). This installs one drop-in that changes both.
#
# systemd reads `actions.runner.<owner>-.service.d/` for every unit whose name starts with
# `actions.runner.<owner>-`, so one file covers all of them, and a runner registered later
# has it from the start. It applies to running units without a restart.
#
# It does not free any memory: the job still loses its process, and may need a re-run.
# Memory limits are SERV-443.
#
# Usage:
#   scripts/runner-oom-recovery.sh                check every runner, exit 1 on any problem
#   sudo scripts/runner-oom-recovery.sh --fix     install, start runners that are down as
#                                                 failed, then check. Safe to run again
#   sudo scripts/runner-oom-recovery.sh --remove  take it out again
#
# For scripts/test/test-runner-oom-recovery.sh only:
#   RUNNER_OWNER       the GitHub owner in the unit names (default: Einlanzerous)
#   RUNNER_OOM_USER=1  work on the caller's own `systemctl --user` units, without root
set -euo pipefail

prefix="actions.runner.${RUNNER_OWNER:-Einlanzerous}-"
sc=(systemctl) unit_dir=/etc/systemd/system
if [ "${RUNNER_OOM_USER:-}" = 1 ]; then
  sc=(systemctl --user) unit_dir="$XDG_RUNTIME_DIR/systemd/user"
fi
drop_in_dir="$unit_dir/$prefix.service.d"
drop_in="$drop_in_dir/10-oom-recovery.conf"

content() {
  cat <<'EOF'
# Installed by construct-server's scripts/runner-oom-recovery.sh (SERV-569).
[Unit]
StartLimitIntervalSec=600
StartLimitBurst=5

[Service]
OOMPolicy=continue
Restart=on-failure
RestartSec=30
EOF
}

units() { "${sc[@]}" list-units --all --type=service --plain --no-legend --no-pager "$prefix*" | awk '{print $1}'; }
prop() { "${sc[@]}" show -p "$1" --value "$2"; }

need_root() {
  [ "${RUNNER_OOM_USER:-}" = 1 ] || [ "$(id -u)" = 0 ] || {
    echo "This needs root. Run: sudo $0 $1" >&2
    exit 1
  }
}

check() {
  local unit found bad=0 total=0
  for unit in $(units); do
    total=$((total + 1))
    found="$(prop OOMPolicy "$unit") $(prop Restart "$unit") $(prop RestartUSec "$unit") $(prop StartLimitBurst "$unit")"
    if [ "$found" != "continue on-failure 30s 5" ]; then
      echo "NOT SET  $unit ($found)"
      bad=$((bad + 1))
    elif [ "$(prop ActiveState "$unit")" = failed ]; then
      echo "DOWN     $unit"
      bad=$((bad + 1))
    else
      echo "ok       $unit"
    fi
  done
  [ "$total" -gt 0 ] || { echo "No runner units named $prefix* found" >&2; return 1; }
  echo
  echo "$((total - bad)) of $total runners are up to date."
  [ "$bad" = 0 ] || { echo "To fix: sudo $0 --fix"; return 1; }
}

case "${1:-}" in
  "") check ;;
  --fix)
    need_root --fix
    if [ "$(cat "$drop_in" 2>/dev/null)" = "$(content)" ]; then
      echo "Already installed: $drop_in"
    else
      mkdir -p "$drop_in_dir"
      content >"$drop_in"
      chmod 644 "$drop_in"
      echo "Installed $drop_in"
    fi
    "${sc[@]}" daemon-reload
    for unit in $(units); do
      if [ "$(prop ActiveState "$unit")" = failed ]; then
        echo "Starting $unit, which was down"
        "${sc[@]}" reset-failed "$unit"
        "${sc[@]}" start "$unit" || echo "Could not start $unit" >&2
      fi
    done
    echo
    check
    ;;
  --remove)
    need_root --remove
    rm -f "$drop_in"
    [ ! -d "$drop_in_dir" ] || rmdir --ignore-fail-on-non-empty "$drop_in_dir"
    "${sc[@]}" daemon-reload
    echo "Removed. A runner whose job runs out of memory will stop and stay down again."
    ;;
  -h | --help) sed -n '2,/^set -euo/{/^set -euo/!s/^# \{0,1\}//p;}' "$0" ;;
  *) echo "unknown argument: $1 (see --help)" >&2; exit 2 ;;
esac
