#!/usr/bin/env bash
# test-assert-sextant-env.sh — cases for scripts/assert-sextant-env.sh (SXT-97, SXT-162):
# each optional key (SEXTANT_PROFILE_KEY, SEXTANT_UNMARKED_TITLE_COMP_KEEP) absent / present /
# empty, an unknown extra key, a missing figure, and that no value ever reaches the output.
set -euo pipefail
SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/assert-sextant-env.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
CANARY='VALUE-CANARY-7c1e9a'
FAILS=0
ok()   { echo "  ok    $1"; }
fail() { echo "  FAIL  $1"; FAILS=$((FAILS + 1)); }

FIGS=""
for k in SEXTANT_FLOOR_BASE SEXTANT_ONSITE_PREMIUM SEXTANT_LATERAL_PREMIUM SEXTANT_DESIGN_LIFT_START SEXTANT_DESIGN_LIFT_FULL; do
  FIGS+="$k=$CANARY"$'\n'
done

# run NAME WANT_RC FILE_CONTENT [GREP_IN_OUTPUT]
run() {
  local name="$1" want="$2" body="$3" pat="${4:-}" out rc=0
  printf '%s' "$body" >"$T/env"
  out="$("$SCRIPT" "$T/env" 2>&1)" || rc=$?
  if [ "$rc" -ne "$want" ]; then fail "$name (rc $rc, want $want)"; return; fi
  if printf '%s' "$out" | grep -q "$CANARY"; then fail "$name (a value was printed)"; return; fi
  if [ -n "$pat" ] && ! printf '%s' "$out" | grep -q -- "$pat"; then fail "$name (output lacks '$pat')"; return; fi
  ok "$name"
}

run "figures only, key absent passes"        0 "$FIGS"
run "figures plus key passes"                0 "${FIGS}SEXTANT_PROFILE_KEY=$CANARY"$'\n'
run "comments and blanks are ignored"        0 "# hdr"$'\n\n'"$FIGS"
run "key present but empty fails"            1 "${FIGS}SEXTANT_PROFILE_KEY="$'\n' "SEXTANT_PROFILE_KEY"
run "unknown extra key fails by name"        1 "${FIGS}SEXTANT_SNAPSHOT_AT=$CANARY"$'\n' "SEXTANT_SNAPSHOT_AT"
run "extra key fails even with the key"      1 "${FIGS}SEXTANT_PROFILE_KEY=$CANARY"$'\n'"SEXTANT_OTHER=$CANARY"$'\n' "SEXTANT_OTHER"
run "missing figure fails by name"           1 "$(printf '%s' "$FIGS" | grep -v ONSITE_PREMIUM)"$'\n' "SEXTANT_ONSITE_PREMIUM"
run "missing figure fails even with the key" 1 "$(printf '%s' "$FIGS" | grep -v LIFT_FULL)"$'\n'"SEXTANT_PROFILE_KEY=$CANARY"$'\n' "SEXTANT_DESIGN_LIFT_FULL"
# SXT-162: "optional" means BOTH of the first two pass. Moving the key to `want` turns the
# first one red.
KEEP="SEXTANT_UNMARKED_TITLE_COMP_KEEP"
run "unmarked-title key absent passes"       0 "${FIGS}SEXTANT_PROFILE_KEY=$CANARY"$'\n'
run "unmarked-title key present passes"      0 "${FIGS}SEXTANT_PROFILE_KEY=$CANARY"$'\n'"$KEEP=$CANARY"$'\n'
run "unmarked-title key without profile key" 0 "${FIGS}$KEEP=$CANARY"$'\n'
run "unmarked-title key empty fails"         1 "${FIGS}$KEEP="$'\n' "$KEEP"
run "extra key fails with unmarked-title"    1 "${FIGS}$KEEP=$CANARY"$'\n'"SEXTANT_OTHER=$CANARY"$'\n' "SEXTANT_OTHER"
rc=0; "$SCRIPT" "$T/nope" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 1 ] && ok "missing file fails" || fail "missing file (rc $rc)"

[ "$FAILS" -eq 0 ] && echo "all cases passed" || { echo "$FAILS failed"; exit 1; }
