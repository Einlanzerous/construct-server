#!/usr/bin/env bash
# check-edge-auth-test.sh — Prove check-edge-auth.sh still goes RED on an edge that does
# not gate (SERV-171).
#
# WHY THIS EXISTS. The condition it guards cannot be produced on demand: a host with no
# Cloudflare Access application is dashboard state, and the only way to make one on the
# real edge is to break production. So a check for it can go quietly wrong — stop
# sending the header that makes mcp redirect, stop reading `kid=` — and look exactly
# like an edge with nothing to report. Both are green. This is the difference: it runs
# the REAL script, config half and live half, against stub `docker` and `curl` that play
# the edge, and asserts each state is told apart.
#
# The stubs answer with the responses measured on the live edge on 2026-09-28 (a gated
# host: 302 to the team login carrying `kid=`; a host with no application: the origin
# guard's 403 with `x-cf-access-guard: deny`, as catenary was in SERV-171). The gated
# hosts, their audiences and the team domain are read from docker-compose.yml, so the
# suite follows the estate's host list instead of restating it.
#
# Never touches the network, Docker or the running stack, so it is safe at any time.
# The prod edge, apart from the SERV-391 section, which also runs --dev --config-only
# against a copy of the dev files. Dev's live half needs a dev stack and is not run.
#
# Usage: ./scripts/check-edge-auth-test.sh             (or: make edge-auth-test)
#        ./scripts/check-edge-auth-test.sh <section>   one section, by its number
#
# With no argument the sections run side by side, each in its own process with its own
# temp directory, and their output is printed in order.

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SECTIONS="$(grep -c '^section "' "${BASH_SOURCE[0]}")"   # counted, so a new section cannot be left out
ONLY="${1:-}"
if [ -z "$ONLY" ]; then
  LOGS="$(mktemp -d)"; trap 'rm -rf "$LOGS"' EXIT
  pids=()
  for n in $(seq "$SECTIONS"); do bash "${BASH_SOURCE[0]}" "$n" > "$LOGS/$n" 2>&1 & pids+=($!); done
  failed=""
  for n in $(seq "$SECTIONS"); do
    wait "${pids[$((n - 1))]}" || failed="$failed $n"
    cat "$LOGS/$n"; echo
  done
  awk '/^[0-9]+ passed, [0-9]+ failed$/ { p += $1; f += $3 } END { printf "all sections: %d passed, %d failed\n", p, f }' "$LOGS"/*
  [ -z "$failed" ] || { echo "red section(s):$failed" >&2; exit 1; }
  exit 0
fi
case "$ONLY" in [1-9]) [ "$ONLY" -le "$SECTIONS" ] ;; *) false ;; esac \
  || { echo "usage: check-edge-auth-test.sh [1-$SECTIONS]" >&2; exit 2; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# TWO FIXTURES, DERIVED FROM THE REAL COMPOSE. Both swap heitan's real audience out, and
# neither names a service, so a new gateway reader needs no edit here (SERV-584: the suite
# listed the readers by hand, sextant became one, and setup stopped before any case ran).
# $TMP/real is the shipped shape under a synthetic tag: heitan's audience is replaced
# wherever it appears, its readers included. The edge-gating cases run against it.
# $RAW_COMPOSE is heitan before the owner's commit (SERV-268): its audience is the
# `__HEITAN_ACCESS_AUD__` placeholder and no backend reads it. The cases that are ABOUT the
# placeholder, about a missing reader, and SERV-266's stand-in gateway start there.
RAW_COMPOSE="$TMP/raw-compose.yml"
REAL="$TMP/real"
mkdir -p "$REAL/scripts" "$REAL/config/traefik/dynamic"
cp "$REPO/scripts/check-edge-auth.sh" "$REAL/scripts/"
cp "$REPO/config/traefik/traefik.yml" "$REAL/config/traefik/"
cp "$REPO/config/traefik/dynamic/routers.yml" "$REAL/config/traefik/dynamic/"
python3 - "$REPO/docker-compose.yml" "$RAW_COMPOSE" "$REAL/docker-compose.yml" <<'PYEND' || { echo "setup: could not build the compose fixtures" >&2; exit 2; }
import hashlib, re, sys
src, raw_out, real_out = sys.argv[1:4]
s = open(src).read()
own = re.search(r"^\s*-\s*HEITAN_CF_ACCESS_AUD=([0-9a-f]{64})$", s, re.M)
assert own, "heitan carries no literal HEITAN_CF_ACCESS_AUD in the compose"
s = s.replace(own.group(1), "__HEITAN_ACCESS_AUD__")
def tag(m):   # one distinct, synthetic 64-hex tag per placeholder name
    return hashlib.sha256(m.group(0).encode()).hexdigest()
open(real_out, "w").write(re.sub(r"__[A-Z0-9_]+_ACCESS_AUD__", tag, s))
reader = r"^ +- [A-Z0-9_]*CF_ACCESS_GATEWAY_AUD="
raw, n = re.subn(reader + r"__HEITAN_ACCESS_AUD__\n", "", s, flags=re.M)
assert n, "no service in the compose reads heitan's audience"
left = re.findall(reader + r".*$", raw, re.M)
assert not left, f"a gateway reader carries something other than heitan's audience: {left}"
open(raw_out, "w").write(raw)
PYEND
CHECK="${CHECK:-$REAL/scripts/check-edge-auth.sh}"
PLANT_COMPOSE="$REAL/docker-compose.yml"

command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 not found in PATH" >&2; exit 2; }

BIN="$TMP/bin"
mkdir -p "$BIN"

# docker: the guard's address, and no second address on traefik (so the bind check passes).
cat > "$BIN/docker" <<'STUB'
#!/usr/bin/env bash
[ "$1" = inspect ] || exit 1
case "$*" in
  *'range $k'*)      exit 0 ;;
  *cf-access-guard*) printf '10.9.9.9 ' ;;
  *)                 exit 1 ;;
esac
STUB

# curl: plays the origin for http://, the guard for :4020 and Cloudflare for https://.
# Unreachable is exit 6 with no output, which is what curl does.
cat > "$BIN/curl" <<'STUB'
#!/usr/bin/env bash
url="" host="" html=0 mode=body
while [ $# -gt 0 ]; do
  case "$1" in
    -D-) mode=head ;;
    -w)  mode=code; shift ;;
    -H)  case "$2" in "Host: "*) host="${2#Host: }" ;; "Accept: text/html") html=1 ;; esac; shift ;;
    -o|--max-time) shift ;;
    http://*|https://*) url="$1" ;;
  esac
  shift
done
case "$url" in
  *:4020/healthz) printf 'mode=enforce hosts=6 ok keys=2 refreshed=1s ago'; exit 0 ;;
  https://*)
    h="${url#https://}"; h="${h%%/*}"
    f="$FIX/public/$h"
    # A MIXED host (COOK-41) is asked for its gated path; a case can make that one path
    # answer differently (the SPA's 200, Traefik's 404) without touching the rest.
    [ "${url#https://"$h"}" = /auth/sso ] && [ -f "$f.authsso" ] && f="$f.authsso"
    # A host that answers non-browser clients differently (mcp: Managed OAuth, 401).
    [ "$html" -eq 0 ] && [ -f "$f.nohtml" ] && f="$f.nohtml"
    [ -f "$f" ] || exit 6
    head="$(cat "$f")" ;;
  http://*)
    # The only non-/ paths the script asks the origin for are the exempt ones, which
    # bypass the guard even on a gated host (switchyard's webhook).
    path="/${url#http://*/}"
    if grep -qxF "$host" "$FIX/mixed" 2>/dev/null; then
      # Mixed host: public on /, gated on the one exact path.
      if [ "$path" = /auth/sso ]; then head=$'HTTP/1.1 403\nx-cf-access-guard: deny'
      elif [ "$path" = / ]; then head='HTTP/1.1 200'
      else head='HTTP/1.1 404'; fi
    elif [ "$path" != / ]; then head='HTTP/1.1 404'
    elif grep -qxF "$host" "$FIX/gated"; then head=$'HTTP/1.1 403\nx-cf-access-guard: deny'
    elif [[ $host != definitely-not-a-real-host* ]]; then head='HTTP/1.1 200'
    else head='HTTP/1.1 404'; fi ;;
  *) exit 6 ;;
esac
case "$mode" in
  code) printf '%s' "$(printf '%s\n' "$head" | awk 'NR==1{print $2}')" ;;
  head) printf '%s\n' "$head" | sed 's/$/\r/'; printf '\r\n' ;;
esac
STUB
chmod +x "$BIN/docker" "$BIN/curl"

# The healthy world: every gated host redirects to the team login with its mapped audience.
python3 - "$REAL/docker-compose.yml" "$TMP/base" <<'PY'
import os, re, sys
raw, out = open(sys.argv[1]).read(), sys.argv[2]
team = re.search(r"^\s*-\s*CF_ACCESS_TEAM_DOMAIN=(\S+)$", raw, re.M).group(1)
amap = re.search(r"^\s*-\s*CF_ACCESS_AUD_MAP=(.*)$", raw, re.M).group(1)
os.makedirs(f"{out}/public")
gated = []
for entry in re.split(r"[,\s]+", amap.strip()):
    if not entry:
        continue
    host, _, aud = entry.partition("=")
    gated.append(host.lower())
    with open(f"{out}/public/{host.lower()}", "w") as fh:
        fh.write(f"HTTP/2 302\nlocation: https://{team}/cdn-cgi/access/login/{host.lower()}?kid={aud}&meta=x.y.z\nserver: cloudflare\n")
open(f"{out}/gated", "w").write("\n".join(gated) + "\n")
open(f"{out}/team", "w").write(team)
PY
HOST="$(head -n 1 "$TMP/base/gated")"
TEAM="$(cat "$TMP/base/team")"
# commonplace is a mixed host in the real routers.yml (COOK-21/COOK-41 router split): public
# on /, gated on /auth/sso. The stub origin must answer that way for every case.
printf '%s\n' commonplace.zerogravity.industries > "$TMP/base/mixed"
AUD="$(sed -n 's/.*kid=\([0-9a-f]*\).*/\1/p' "$TMP/base/public/$HOST")"

PASS=0; FAIL=0; OUT=""; SECTION=0
# section <title> -- starts the next one. Outside the section asked for, neither the cases
# nor the helpers that build their fixtures do anything.
section() { SECTION=$((SECTION + 1)); OUT=""; ! active || printf '=== %s ===\n' "$1"; }
active()  { [ "$SECTION" = "$ONLY" ]; }
ok()  { printf '  \033[32mok\033[0m   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; printf '%s\n' "$OUT" | sed 's/^/       | /'; FAIL=$((FAIL + 1)); }

# run <case> <expected rc> <needle>... — the world for this case is $TMP/case, mutated by
# the caller first; every needle must appear in the output, verbatim.
run() {
  active || return 0
  local name="$1" want="$2"; shift 2
  OUT="$(PATH="$BIN:$PATH" FIX="$TMP/case" "$CHECK" 2>&1)"; local rc=$?
  local missing=""
  for needle in "$@"; do [[ $OUT == *"$needle"* ]] || missing="$missing [$needle]"; done
  if [ "$rc" -ne "$want" ]; then bad "$name: exit $rc, expected $want"
  elif [ -n "$missing" ]; then bad "$name: output lacks$missing"
  else ok "$name"; fi
}
world() { active || return 0; rm -rf "$TMP/case"; cp -r "$TMP/base" "$TMP/case"; }
say() { active || return 0; printf '%s\n' "$1" > "$TMP/case/public/$HOST"; }

section "check-edge-auth.sh edge-gating cases (SERV-171)"

world
run "every host gated, audiences match -> green, both claims stated" 0 \
  "ok    edge: $HOST is gated by Access" "The origin authenticates:" "The edge gates:"

world
say $'HTTP/2 403\nx-cf-access-guard: deny\nserver: cloudflare'
run "no Access application (the origin guard answered) -> red, naming the host" 1 \
  "FAIL  edge: $HOST has no Cloudflare Access application" \
  "origin: authenticating" "edge:   NOT confirmed gated"

world
say "HTTP/2 302
location: https://$TEAM/cdn-cgi/access/login/$HOST?kid=${AUD%?}0&meta=x.y.z"
[ "${AUD%?}0" != "$AUD" ] || say "HTTP/2 302
location: https://$TEAM/cdn-cgi/access/login/$HOST?kid=${AUD%?}1&meta=x.y.z"
run "live audience differs from CF_ACCESS_AUD_MAP -> red, both audiences shown in full" 1 \
  "FAIL  edge: $HOST is behind an Access application whose audience is not the mapped one" \
  "CF_ACCESS_AUD_MAP:   $AUD"

world
say "HTTP/2 302
location: https://someone-else.cloudflareaccess.com/cdn-cgi/access/login/$HOST?kid=$AUD"
run "redirect to a different team's login -> red" 1 "FAIL  edge: $HOST redirects to"

world
say "HTTP/2 302
location: https://$TEAM/cdn-cgi/access/login/some-other-host.example?kid=$AUD"
run "redirect to the login for a different host -> red" 1 "not for itself"

world
say "HTTP/2 502"
run "answered by something that is neither Access nor the guard -> red" 1 \
  "FAIL  edge: $HOST answered 502"

world
rm -f "$TMP/case/public/$HOST"
run "edge unreachable is not a pass -> red" 1 "FAIL  edge: could not reach https://$HOST/healthz"

world
! active || printf 'HTTP/2 401\nwww-authenticate: Bearer realm="OAuth", error="invalid_token"\n' > "$TMP/case/public/$HOST.nohtml"
run "a host that 401s non-browsers must be asked as a browser -> green" 0 \
  "ok    edge: $HOST is gated by Access"

section "check-edge-auth.sh -direct guard (CANT-284)"

# The guard reads the router file from REPO_ROOT, which is derived from the script's own
# location, so each case runs a COPY of the script beside a mutated copy of the config.
planted() {
  active || return 0
  rm -rf "$TMP/planted"; mkdir -p "$TMP/planted/scripts" "$TMP/planted/config/traefik/dynamic"
  cp "$REPO/scripts/check-edge-auth.sh" "$TMP/planted/scripts/"
  cp "$REPO/config/traefik/traefik.yml" "$TMP/planted/config/traefik/"
  cp "$REPO/config/traefik/dynamic/routers.yml" "$TMP/planted/config/traefik/dynamic/"
  cp "$PLANT_COMPOSE" "$TMP/planted/docker-compose.yml"
}
# Remove one middleware line from one named router.
strip_mw() {
  active || return 0
  python3 - "$TMP/planted/config/traefik/dynamic/routers.yml" "$1" "$2" <<'PYEND'
import re, sys
path, router, mw = sys.argv[1:4]
lines = open(path).read().split("\n")
out, inside = [], False
for ln in lines:
    if re.match(r"^    [A-Za-z0-9_-]+:\s*$", ln):
        inside = ln.strip() == router + ":"
    if inside and ln.strip() == "- " + mw:
        continue
    out.append(ln)
assert len(out) == len(lines) - 1, f"{mw} not found in {router}"
open(path, "w").write("\n".join(out))
PYEND
}
run_planted() {
  active || return 0
  local name="$1" want="$2"; shift 2
  OUT="$(PATH="$BIN:$PATH" FIX="$TMP/case" "$TMP/planted/scripts/check-edge-auth.sh" --config-only 2>&1)"; local rc=$?
  local missing=""
  for needle in "$@"; do [[ $OUT == *"$needle"* ]] || missing="$missing [$needle]"; done
  if [ "$rc" -ne "$want" ]; then bad "$name: exit $rc, expected $want"
  elif [ -n "$missing" ]; then bad "$name: output lacks$missing"
  else ok "$name"; fi
}

world
planted
run_planted "the real config: every public router carries both middlewares -> green" 0 \
  "public router(s) carry crowdsec-bouncer and strip-cf-access"

planted; strip_mw catenary-public strip-cf-access
run_planted "strip-cf-access removed from catenary-public -> red, naming the router and middleware" 1 \
  "FAIL  public router catenary-public lacks strip-cf-access"

planted; strip_mw catenary-public-auth crowdsec-bouncer
run_planted "crowdsec-bouncer removed from catenary-public-auth -> red" 1 \
  "FAIL  public router catenary-public-auth lacks crowdsec-bouncer"

planted; strip_mw chronicle-public strip-cf-access
run_planted "the guard covers the older direct hosts too -> red for chronicle-public" 1 \
  "FAIL  public router chronicle-public lacks strip-cf-access"

section "check-edge-auth.sh mixed host: gated on /auth/sso, public elsewhere (COOK-41)"

# The real routers.yml and the real exemption list now carry the split (COOK-41 router
# split), so the mixed shape is the one under test as shipped, not a planted copy. The
# helper only asserts that, so a revert of the split fails loudly here rather than making
# every mutation below pass for the wrong reason.
CB_HOST="commonplace.zerogravity.industries"
split_cook_book() {
  active || return 0
  grep -qF 'cook-login:' "$TMP/planted/config/traefik/dynamic/routers.yml" \
    && grep -qF 'cook-public:' "$TMP/planted/config/traefik/dynamic/routers.yml" \
    && grep -qF '"cook-public":' "$TMP/planted/scripts/check-edge-auth.sh" \
    || { echo "split_cook_book: the real routers.yml / exemption list lack the cook-login + cook-public split" >&2; exit 2; }
}
# Edit one planted file: <relative path> <old> <new>.
subst() {
  active || return 0
  python3 - "$TMP/planted/$1" "$2" "$3" <<'PYEND'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
assert old in s, f"{old!r} not in {p}"
open(p, "w").write(s.replace(old, new, 1))
PYEND
}
ROUTERS_REL=config/traefik/dynamic/routers.yml
run_planted_live() {
  active || return 0
  local name="$1" want="$2"; shift 2
  OUT="$(PATH="$BIN:$PATH" FIX="$TMP/case" "$TMP/planted/scripts/check-edge-auth.sh" 2>&1)"; local rc=$?
  local missing=""
  for needle in "$@"; do [[ $OUT == *"$needle"* ]] || missing="$missing [$needle]"; done
  if [ "$rc" -ne "$want" ]; then bad "$name: exit $rc, expected $want"
  elif [ -n "$missing" ]; then bad "$name: output lacks$missing"
  else ok "$name"; fi
}
mixed_world() { world; ! active || printf '%s\n' "$CB_HOST" > "$TMP/case/mixed"; planted; split_cook_book; }

mixed_world
run_planted_live "the intended mixed shape -> green, config and live (gated path 302)" 0 \
  "ok    mixed host $CB_HOST: gated only on /auth/sso" \
  "ok    spoofed Host: $CB_HOST/auth/sso -> 403" \
  "ok    exempt host $CB_HOST serves openly" \
  "ok    edge: $CB_HOST is gated by Access" "The edge gates:"

mixed_world; strip_mw cook-login cf-access-jwt
run_planted "cook-login loses cf-access-jwt -> red" 1 \
  "FAIL  internal routers with no cf-access-jwt middleware: cook-login"

mixed_world; subst docker-compose.yml "$CB_HOST=" "removed-host.zerogravity.industries="
run_planted "the host's AUD missing from CF_ACCESS_AUD_MAP -> red" 1 \
  "FAIL  tunneled host(s) with no AUD registered: $CB_HOST"

mixed_world; strip_mw cook-public strip-cf-access
run_planted "cook-public lacks strip-cf-access while cook-login is gated -> red" 1 \
  "FAIL  mixed host $CB_HOST: public router cook-public lacks strip-cf-access"

mixed_world; subst $ROUTERS_REL 'Path(`/auth/sso`)' '!PathPrefix(`/api`)'
run_planted "a !PathPrefix rule on the mixed host -> red" 1 \
  "negated matcher"

mixed_world; subst scripts/check-edge-auth.sh '"cook-public": "public reads' '"cook-public": "", "x-unused": "public reads'
run_planted "an exemption with no stated reason -> red" 1 \
  "FAIL  EXEMPT entry cook-public has no stated reason"

LOGIN_PRIO=$'priority: 1000\n      service: cook_book'
mixed_world; subst $ROUTERS_REL "$LOGIN_PRIO" $'priority: 20\n      service: cook_book'
run_planted "cook-login priority below cook-public (default = rule length) -> red" 1 \
  "is not above public router cook-public"

mixed_world; subst $ROUTERS_REL "$LOGIN_PRIO" $'priority: 10\n      service: cook_book'
subst $ROUTERS_REL $'      service: cook_book\n      middlewares:\n        - strip-cf-access' $'      priority: 0\n      service: cook_book\n      middlewares:\n        - strip-cf-access'
run_planted "public router priority 0 is Traefik's default (rule length), not rank 0 -> red" 1 \
  "is not above public router cook-public (priority 42)"

mixed_world; subst $ROUTERS_REL "$LOGIN_PRIO" $'priority: 42\n      service: cook_book'
run_planted "cook-login priority equal to cook-public's rule length -> red" 1 \
  "is not above public router cook-public"

mixed_world; subst $ROUTERS_REL $'      priority: 1000\n      service: cook_book' '      service: cook_book'
run_planted "cook-login with no explicit priority -> red" 1 \
  "has no explicit integer priority"

mixed_world; ! active || printf 'HTTP/2 200\nserver: cloudflare\n' > "$TMP/case/public/$CB_HOST.authsso"
run_planted_live "gated-path probe gets the SPA's 200 instead of the 302 -> red" 1 \
  "FAIL  edge: $CB_HOST/auth/sso answered 200 instead of the Access 302"

mixed_world; ! active || printf 'HTTP/2 404\nserver: cloudflare\n' > "$TMP/case/public/$CB_HOST.authsso"
run_planted_live "gated-path probe gets Traefik's unrouted 404 instead of the 302 -> red" 1 \
  "FAIL  edge: $CB_HOST/auth/sso answered 404 instead of the Access 302"

section "check-edge-auth.sh the estate MCP gateway's audience (SERV-266)"

# These cases plant their OWN gateway and readers (a stand-in host), so they start from the
# pre-replacement compose ($RAW_COMPOSE: heitan on its placeholder, no backend reading it)
# rather than from the realised one; the SERV-268 section below is about heitan.
PLANT_COMPOSE="$RAW_COMPOSE"
# Nothing in that compose reads a gateway audience, so every case plants one: a gated router + map entry for a stand-in gateway host, and
# CF_ACCESS_GATEWAY_AUD / CHRONICLE_CF_ACCESS_GATEWAY_AUD on the readers this ticket
# taught to accept it. Synthetic tags only, never a real one.
GW_HOST="estate-mcp.zerogravity.industries"
GW_AUD="$(printf 'e%.0s' $(seq 64))"
OTHER_AUD="$(printf 'f%.0s' $(seq 64))"
gateway_app() {
  subst $ROUTERS_REL $'\n  routers:\n' $'\n  routers:\n    estate-mcp:\n      entryPoints:\n        - internal\n      rule: "Host(`'"$GW_HOST"$'`)"\n      service: estate-mcp\n      middlewares:\n        - cf-access-jwt\n\n'
  subst $ROUTERS_REL $'\n  services:\n' $'\n  services:\n    estate-mcp:\n      loadBalancer:\n        servers:\n          - url: "http://estate-mcp:4080"\n\n'
  subst docker-compose.yml "CF_ACCESS_AUD_MAP=" "CF_ACCESS_AUD_MAP=$GW_HOST=$GW_AUD,"
}
# reader <anchor line prefix> <line to insert above it>
reader() { subst docker-compose.yml "$1" "$2"$'\n'"$1"; }
readers() { # <switchyard> <switchyard-mcp> <chronicle> -- each a full "KEY=VALUE" or bare "KEY"
  reader "      - CF_ACCESS_MCP_AUD=" "      - $1"
  reader "      - MCP_CF_ACCESS_AUD=" "      - $2"
  reader "      - CHRONICLE_CF_ACCESS_TEAM_DOMAIN=" "      - $3"
}

world; planted
run_planted "no service reads a gateway audience (today) -> green, and nothing said about it" 0 \
  "Edge auth (SERV-106)"
if grep -qi "gateway audience" <<<"$OUT"; then
  bad "no reader, yet the output mentions a gateway audience"
fi

world; planted; gateway_app
readers "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$GW_AUD"
run_planted "three readers agree on a mapped gateway audience -> green" 0 \
  "ok    3 reader(s) agree on the gateway audience"

world; planted; gateway_app
readers "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$OTHER_AUD"
run_planted "chronicle carries a different gateway audience -> red, every reader shown" 1 \
  "FAIL  the services reading the gateway audience disagree about it" \
  "chronicle.CHRONICLE_CF_ACCESS_GATEWAY_AUD: $OTHER_AUD" "switchyard.CF_ACCESS_GATEWAY_AUD: $GW_AUD"

world; planted; gateway_app
readers "CF_ACCESS_GATEWAY_AUD=" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$GW_AUD"
run_planted "switchyard-mcp forwards what switchyard leaves blank -> red" 1 \
  "FAIL  the services reading the gateway audience disagree about it" \
  "switchyard.CF_ACCESS_GATEWAY_AUD: (blank: gateway audience off here)"

world; planted
readers "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$GW_AUD"
run_planted "the readers agree on an audience no mapped host issues -> red" 1 \
  "FAIL  the gateway audience is in no CF_ACCESS_AUD_MAP entry"

world; planted; gateway_app
readers "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$GW_AUD"
subst docker-compose.yml "      - CHRONICLE_CF_ACCESS_AUD=" "      - CHRONICLE_CF_ACCESS_AUD=$GW_AUD,"
run_planted "the gateway audience also in chronicle's web list -> red, naming it" 1 \
  "FAIL  chronicle reads the gateway audience as one of its own web/MCP audiences" \
  "also in chronicle.CHRONICLE_CF_ACCESS_AUD"

world; planted
CHR_AUD="$(sed -n 's/^ *- CHRONICLE_CF_ACCESS_AUD=\([0-9a-f]*\)$/\1/p' "$RAW_COMPOSE")"
readers "CF_ACCESS_GATEWAY_AUD=$CHR_AUD" "CF_ACCESS_GATEWAY_AUD=$CHR_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD=$CHR_AUD"
run_planted "the readers agree on chronicle's own web AUD as the gateway's -> red" 1 \
  "FAIL  chronicle reads the gateway audience as one of its own web/MCP audiences" \
  "also the map entry for chronicle.zerogravity.industries"

world; planted
readers "CF_ACCESS_GATEWAY_AUD=" "CF_ACCESS_GATEWAY_AUD=" "CHRONICLE_CF_ACCESS_GATEWAY_AUD="
run_planted "declared blank on every reader -> green, said to be off" 0 \
  "ok    the gateway audience is declared but off on every reader (3)"

world; planted
readers "CF_ACCESS_GATEWAY_AUD=" "CF_ACCESS_GATEWAY_AUD=" "CHRONICLE_CF_ACCESS_GATEWAY_AUD"
run_planted "blank readers beside a passthrough -> NOTE, and 'off' claimed only for the tracked ones" 0 \
  "NOTE  gateway audience reader(s) whose value is not in the tracked compose: chronicle.CHRONICLE_CF_ACCESS_GATEWAY_AUD" \
  "ok    the gateway audience is declared but off on every reader whose value is tracked (2)"

world; planted; gateway_app
readers "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CF_ACCESS_GATEWAY_AUD=$GW_AUD" "CHRONICLE_CF_ACCESS_GATEWAY_AUD"
run_planted "one reader passed through from the env file -> NOTE, the rest still checked" 0 \
  "NOTE  gateway audience reader(s) whose value is not in the tracked compose: chronicle.CHRONICLE_CF_ACCESS_GATEWAY_AUD" \
  "ok    2 reader(s) agree on the gateway audience"

section "check-edge-auth.sh heitan: placeholder audiences and its backends' readers (SERV-268)"

# The raw compose carries heitan's placeholder; the realised one carries a synthetic tag and
# every backend reading it. Every case here is one mutation of one of the two.
HT_HOST="heitan.zerogravity.industries"
PH="__HEITAN_ACCESS_AUD__"
HT_AUD="$(sed -n 's/^ *- HEITAN_CF_ACCESS_AUD=\(.*\)$/\1/p' "$REAL/docker-compose.yml")"
[ "${#HT_AUD}" -eq 64 ] || { echo "setup: could not read heitan's realised audience" >&2; exit 2; }
# How many services read it, counted rather than typed, so adding one is not an edit here.
READERS="$(grep -cE '^ +- [A-Z0-9_]*CF_ACCESS_GATEWAY_AUD=' "$REAL/docker-compose.yml")"
READERS_OK="ok    $READERS backend reader(s) accept heitan's own audience"
# set_reader <service> [<value>] -- change one service's gateway audience, or remove the line.
set_reader() {
  active || return 0
  python3 - "$TMP/planted/docker-compose.yml" "$@" <<'PYEND'
import re, sys
path, svc, value = sys.argv[1], sys.argv[2], (sys.argv[3:] or [None])[0]
s = open(path).read()
block = re.search(rf"^  {re.escape(svc)}:\n(?:(?:    .*|\s*|  #.*)\n)*", s, re.M)
assert block, f"no service {svc}"
new, n = re.subn(r"^( +- [A-Z0-9_]*CF_ACCESS_GATEWAY_AUD=).*\n",
                 lambda m: "" if value is None else m.group(1) + value + "\n", block.group(0), flags=re.M)
assert n == 1, f"{svc} has {n} gateway reader lines, expected 1"
open(path, "w").write(s[:block.start()] + new + s[block.end():])
PYEND
}

PLANT_COMPOSE="$REPO/docker-compose.yml"
world; planted
run_planted "the real compose as shipped -> green, no placeholder, every backend reads heitan's tag" 0 \
  "$READERS_OK"
if grep -q 'PEND  placeholder' <<<"$OUT"; then bad "the shipped compose still carries a placeholder"; fi

PLANT_COMPOSE="$RAW_COMPOSE"
world; planted
run_planted "before the owner's commit: heitan on its placeholder -> green, named PEND and not deployable" 0 \
  "PEND  placeholder audience(s), NOT DEPLOYABLE as they are: CF_ACCESS_AUD_MAP[$HT_HOST], heitan.HEITAN_CF_ACCESS_AUD" \
  "NOTE  heitan forwards to switchyard but switchyard-mcp carries no CF_ACCESS_GATEWAY_AUD" \
  "NOTE  heitan forwards to switchyard but switchyard carries no CF_ACCESS_GATEWAY_AUD"

# A deploy is a live run. The edge stub plays Access for every mapped host, the placeholder
# included, so the ONLY thing that can turn this red is the placeholder check itself.
world; planted
run_planted_live "a deploy (live) on the placeholder -> red, naming both places" 1 \
  "FAIL  placeholder audience(s) in a deploy: CF_ACCESS_AUD_MAP[$HT_HOST], heitan.HEITAN_CF_ACCESS_AUD"

PLANT_COMPOSE="$REAL/docker-compose.yml"
world; planted
run_planted_live "a deploy (live) once both are replaced and the backends read it -> green" 0 \
  "$READERS_OK" "ok    edge: $HT_HOST is gated by Access"

world; planted
run_planted "no placeholder anywhere -> no PEND" 0 "$READERS_OK"
if grep -q 'PEND  placeholder' <<<"$OUT"; then bad "a real audience was reported as a placeholder"; fi

# Only the map entry replaced: the map says one thing and the service another.
PLANT_COMPOSE="$RAW_COMPOSE"
world; planted; subst docker-compose.yml "$HT_HOST=$PH" "$HT_HOST=$HT_AUD"
run_planted "the map entry replaced but heitan's own variable not -> red (check 4), both values shown" 1 \
  "FAIL  heitan HEITAN_CF_ACCESS_AUD does not match the map entry for $HT_HOST" \
  "heitan: $PH" "map[$HT_HOST]: $HT_AUD"

# A real audience and a backend that does not accept it: the silent-and-green failure.
PLANT_COMPOSE="$REAL/docker-compose.yml"
world; planted; set_reader switchyard-mcp
run_planted "real audience, switchyard-mcp does not read it -> red, naming the reader and the value" 1 \
  "FAIL  heitan forwards to switchyard but switchyard-mcp carries no CF_ACCESS_GATEWAY_AUD" \
  "Set the gateway audience on switchyard-mcp to HEITAN_CF_ACCESS_AUD ($HT_AUD)"

world; planted; set_reader switchyard
run_planted "real audience, the Switchyard API does not read it -> red (the one that 401s at the exchange)" 1 \
  "FAIL  heitan forwards to switchyard but switchyard carries no CF_ACCESS_GATEWAY_AUD"

# Commonplace (COOK-52): cook_book is the one reader for that backend, and its listener is off
# without the tag.
world; planted; set_reader cook_book
run_planted "real audience, cook_book does not read it -> red, naming the reader" 1 \
  "FAIL  heitan forwards to commonplace but cook_book carries no CF_ACCESS_GATEWAY_AUD"

world; planted; set_reader switchyard "$OTHER_AUD"
run_planted "the API reads a different tag than heitan presents -> red, both shown" 1 \
  "FAIL  switchyard CF_ACCESS_GATEWAY_AUD is not heitan's own audience (HEITAN_CF_ACCESS_AUD)" \
  "switchyard: $OTHER_AUD" "heitan: $HT_AUD"

# The reader suffix must not be heitan's own: it is how 5b finds BACKENDS (SERV-266 review).
world; planted; subst docker-compose.yml "HEITAN_CF_ACCESS_AUD=" "HEITAN_CF_ACCESS_GATEWAY_AUD="
run_planted "heitan naming its own audience with the reader suffix -> red" 1 \
  "FAIL  heitan is deployed but carries no literal HEITAN_CF_ACCESS_AUD"

# Sextant (SERV-412, SXT-100): sextant is the one reader for that backend (its MCP listener and
# the API are one container), under a variable name with its own prefix.
world; planted; set_reader sextant
run_planted "real audience, sextant does not read it -> red, naming the reader" 1 \
  "FAIL  heitan forwards to sextant but sextant carries no CF_ACCESS_GATEWAY_AUD" \
  "Set the gateway audience on sextant to HEITAN_CF_ACCESS_AUD ($HT_AUD)"

world; planted; set_reader sextant "$OTHER_AUD"
run_planted "sextant reads a different tag than heitan presents -> red, both shown" 1 \
  "FAIL  sextant SEXTANT_CF_ACCESS_GATEWAY_AUD is not heitan's own audience (HEITAN_CF_ACCESS_AUD)" \
  "sextant: $OTHER_AUD" "heitan: $HT_AUD"

# A backend heitan is told about that this script has no readers for.
world; planted; subst docker-compose.yml "      - HEITAN_BACKEND_SWITCHYARD_URL=" "      - HEITAN_BACKEND_CHRONICLE_URL=http://chronicle-mcp:9/mcp"$'\n'"      - HEITAN_BACKEND_SWITCHYARD_URL="
run_planted "a backend with no reader mapping (chronicle) -> red, saying where to add it" 1 \
  "FAIL  heitan is configured for backend chronicle (HEITAN_BACKEND_CHRONICLE_URL), which this script has no readers for" \
  "GW_READERS"

# Unset (the shipped state): a backend with no URL is not a backend.
world; planted; subst docker-compose.yml "      - HEITAN_BACKEND_SWITCHYARD_URL=http://switchyard-mcp:4080/mcp" "      - HEITAN_BACKEND_SWITCHYARD_URL="
run_planted "no backend URL set -> nothing to check, green" 0 "ok    CF_ACCESS_AUD_MAP covers exactly"

# The router is gated like every other internal one.
world; planted; strip_mw heitan cf-access-jwt
run_planted "heitan's router loses cf-access-jwt -> red" 1 \
  "FAIL  internal routers with no cf-access-jwt middleware: heitan"

section "check-edge-auth.sh a router naming no entryPoints (SERV-391)"

# Traefik serves such a router on the default entrypoints, and every selection in the
# script that goes by entrypoint skips it. Each case plants one on an otherwise sound
# config, so the SERV-391 line is the only thing that can have turned it red.
DEV_ROUTERS_REL=config/traefik-dev/dynamic/routers.yml
planted_dev() {
  active || return 0
  rm -rf "$TMP/planted"; mkdir -p "$TMP/planted/scripts" "$TMP/planted/config/traefik-dev/dynamic"
  cp "$REPO/scripts/check-edge-auth.sh" "$TMP/planted/scripts/"
  cp "$REPO/config/traefik-dev/traefik.yml" "$TMP/planted/config/traefik-dev/"
  cp "$REPO/$DEV_ROUTERS_REL" "$TMP/planted/config/traefik-dev/dynamic/"
  cp "$REPO/docker-compose.dev.yml" "$TMP/planted/"
}
run_planted_dev() {
  active || return 0
  local name="$1" want="$2"; shift 2
  OUT="$(PATH="$BIN:$PATH" FIX="$TMP/case" "$TMP/planted/scripts/check-edge-auth.sh" --dev --config-only 2>&1)"; local rc=$?
  local missing=""
  for needle in "$@"; do [[ $OUT == *"$needle"* ]] || missing="$missing [$needle]"; done
  if [ "$rc" -ne "$want" ]; then bad "$name: exit $rc, expected $want"
  elif [ -n "$missing" ]; then bad "$name: output lacks$missing"
  else ok "$name"; fi
}
# add_router <routers file> <name> <body line>... -- first in http.routers.
add_router() {
  local rel="$1" block="    $2:" line; shift 2
  for line in "$@"; do block="$block"$'\n'"      $line"; done
  subst "$rel" $'\n  routers:\n' $'\n  routers:\n'"$block"$'\n\n'
}
GHOST_RULE='rule: "Host(`'"$HOST"'`)"'
NAMED_OK="ok    every router names its entryPoints"
RED="FAIL  router(s) naming no entryPoints:"

world; planted
run_planted "prod: the real config -> green, said so" 0 "$NAMED_OK"

world; planted; add_router $ROUTERS_REL ghost "$GHOST_RULE" "service: ghost"
run_planted "prod: no entryPoints key, no cf-access-jwt -> red, naming the router" 1 "$RED http:ghost"
run_planted_live "prod: the same in a deploy (live) -> red" 1 "$RED http:ghost" \
  "origin: NOT (or not fully) authenticating requests."

world; planted; add_router $ROUTERS_REL ghost "entryPoints: []" "$GHOST_RULE" "service: ghost"
run_planted "prod: an empty entryPoints list -> red" 1 "$RED http:ghost"

world; planted; add_router $ROUTERS_REL ghost "entryPoints:" "$GHOST_RULE" "service: ghost"
run_planted "prod: a null entryPoints -> red" 1 "$RED http:ghost"

world; planted; add_router $ROUTERS_REL ghost "$GHOST_RULE" "service: ghost" "middlewares: [cf-access-jwt]"
run_planted "prod: gated, but no entryPoints -> still red" 1 "$RED http:ghost"

world; planted; add_router $ROUTERS_REL ghost 'rule: "Host(`ghost-direct.zerogravity.industries`)"' "service: ghost"
run_planted "prod: a -direct host with no entryPoints (outside the -direct selection) -> red" 1 "$RED http:ghost"

world; planted; subst $ROUTERS_REL $'    placard:\n      entryPoints:\n        - internal\n' $'    placard:\n'
run_planted "prod: an exempt router is not excused -> red" 1 "$RED http:placard"

world; planted
! active || printf '\ntcp:\n  routers:\n    ghost-tcp:\n      rule: "HostSNI(`*`)"\n      service: ghost\n' >> "$TMP/planted/$ROUTERS_REL"
run_planted "prod: a tcp router with no entryPoints -> red" 1 "$RED tcp:ghost-tcp"

world; planted_dev
run_planted_dev "dev: the real config -> green, said so" 0 "Dev edge auth (SERV-93)" "$NAMED_OK"

world; planted_dev; add_router $DEV_ROUTERS_REL ghost 'rule: "Host(`switchyard-dev.zerogravity.industries`)"' "service: switchyard-dev"
run_planted_dev "dev: no entryPoints key, no cf-access-jwt -> red, naming the router" 1 "$RED http:ghost"

world; planted_dev; add_router $DEV_ROUTERS_REL ghost "entryPoints: []" 'rule: "Host(`switchyard-dev.zerogravity.industries`)"' "service: switchyard-dev" "middlewares: [cf-access-jwt]"
run_planted_dev "dev: gated, but an empty entryPoints list -> still red" 1 "$RED http:ghost"

section "check-edge-auth.sh routers and files outside every selection (SERV-405)"

GATED="middlewares: [cf-access-jwt]"
for ep in traefik ping; do
  world; planted; add_router $ROUTERS_REL ghost "entryPoints: [$ep]" "$GHOST_RULE" "service: ghost"
  run_planted "prod: a router on \`$ep\` -> red, naming it" 1 "FAIL  http router ghost is on \`$ep\`"
done

world; planted; add_router $ROUTERS_REL ghost "entryPoints: [internal, traefik]" "$GHOST_RULE" "service: ghost" "$GATED"
run_planted "prod: gated on internal, and on \`traefik\` as well -> red" 1 "FAIL  http router ghost is on \`traefik\`"

world; planted
! active || printf '\ntcp:\n  routers:\n    ghost-tcp:\n      entryPoints: [internal]\n      rule: "HostSNI(`*`)"\n      service: ghost\n' >> "$TMP/planted/$ROUTERS_REL"
run_planted "prod: a tcp router on \`internal\` cannot carry the middleware -> red" 1 "FAIL  tcp router ghost-tcp"

world; planted; add_router $ROUTERS_REL ghost "entryPoints: [public]" "$GHOST_RULE" "service: ghost"
run_planted "prod: a tunneled host on \`public\`, ungated -> red" 1 \
  "FAIL  public router ghost lacks crowdsec-bouncer, strip-cf-access" \
  "FAIL  public router ghost names tunneled host(s) $HOST"

world; planted; add_router $ROUTERS_REL ghost "entryPoints: [public]" "$GHOST_RULE" "service: ghost" "middlewares: [crowdsec-bouncer, strip-cf-access]"
run_planted "prod: the same with both public middlewares is still a way round Access -> red" 1 \
  "FAIL  public router ghost names tunneled host(s) $HOST"

world; planted; add_router $ROUTERS_REL ghost "entryPoints: [public]" 'rule: "HostRegexp(`.+`)"' "service: ghost" "middlewares: [crowdsec-bouncer, strip-cf-access]"
run_planted "prod: a public router that forwards for any host -> red" 1 \
  "FAIL  public router ghost does not name its host"

SECOND=$'http:\n  routers:\n    ghost:\n      entryPoints: [internal]\n      '"$GHOST_RULE"$'\n      service: ghost\n'
for f in extra.yml extra.yaml extra.toml nested/extra.yml; do
  world; planted; ! active || mkdir -p "$TMP/planted/config/traefik/dynamic/nested"
  ! active || printf '%s' "$SECOND" > "$TMP/planted/config/traefik/dynamic/$f"
  run_planted "prod: a second dynamic config file, $f -> red, naming it" 1 "FAIL  unread dynamic config file(s): $f"
done

world; planted; ! active || echo note > "$TMP/planted/config/traefik/dynamic/README.md"
run_planted "prod: a file Traefik does not load -> green" 0 "ok    routers.yml is the only dynamic config file"

for ep in traefik ping public; do
  world; planted_dev; add_router $DEV_ROUTERS_REL ghost "entryPoints: [$ep]" 'rule: "Host(`switchyard-dev.zerogravity.industries`)"' "service: switchyard-dev"
  run_planted_dev "dev: a router on \`$ep\` -> red" 1 "FAIL  http router ghost is on \`$ep\`"
done

world; planted_dev; ! active || printf '%s' "$SECOND" > "$TMP/planted/config/traefik-dev/dynamic/extra.yml"
run_planted_dev "dev: a second dynamic config file -> red" 1 "FAIL  unread dynamic config file(s): extra.yml"

section "check-edge-auth.sh a dev service with no Access application (SERV-590)"

NO_APP="dev-only-no-access-application"
SAT_AUD="      - CF_ACCESS_AUD=$NO_APP"

world; planted_dev
run_planted_dev "dev: the placeholder audience on an unrouted service -> green, said so" 0 \
  "ok    satlink-dev: placeholder audience"

world; planted_dev; subst docker-compose.dev.yml "$SAT_AUD" "      - CF_ACCESS_AUD=$OTHER_AUD"
run_planted_dev "dev: any other unmapped audience -> red" 1 \
  "FAIL  satlink-dev carries CF_ACCESS_AUD which is in no CF_ACCESS_AUD_MAP entry"

world; planted_dev; subst docker-compose.dev.yml "$SAT_AUD" "$SAT_AUD-2"
run_planted_dev "dev: nearly the placeholder -> red" 1 \
  "FAIL  satlink-dev carries CF_ACCESS_AUD which is in no CF_ACCESS_AUD_MAP entry"

world; planted_dev; subst $DEV_ROUTERS_REL "http://lyceum-dev:4005" "http://satlink-dev:4018"
run_planted_dev "dev: the placeholder on a routed service -> red" 1 \
  "FAIL  satlink-dev CF_ACCESS_AUD does not match the map entry for lyceum-dev.zerogravity.industries"

world; planted; subst docker-compose.yml "      - POSTGRES_USER=paquebot_admin" "      - POSTGRES_USER=paquebot_admin"$'\n'"$SAT_AUD"
run_planted "prod: the placeholder audience is not allowed -> red" 1 \
  "FAIL  postgres-paquebot carries CF_ACCESS_AUD which is in no CF_ACCESS_AUD_MAP entry"

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] && [ "$PASS" -gt 0 ]
