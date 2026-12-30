#!/usr/bin/env bash
# test-check-owner-only-hosts.sh — Prove check 13 of check-edge-auth.sh (PAQ-30) goes RED
# when an owner-only host is given a wider route, and stays green on the real config.
#
# Runs the REAL script, --config-only, against a copy of the real config with ONE change per
# case. A check that cannot be seen failing is a check nobody knows still works. Touches
# no network, Docker or running stack.
#
# Usage: ./scripts/test/test-check-owner-only-hosts.sh   (or: make owner-only-check-test)

set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 not found in PATH" >&2; exit 2; }

FAILS=0
ok()  { printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAILS=$((FAILS + 1)); }

T="$TMP/t"
ROUTERS=config/traefik/dynamic/routers.yml
fresh() {
  rm -rf "$T"; mkdir -p "$T/scripts" "$T/config/traefik/dynamic"
  cp "$REPO/scripts/check-edge-auth.sh" "$T/scripts/"
  cp "$REPO/config/traefik/traefik.yml" "$T/config/traefik/"
  cp "$REPO/$ROUTERS" "$T/$ROUTERS"
  cp "$REPO/docker-compose.yml" "$T/docker-compose.yml"
}
# subst <file> <old> <new>: one exact replacement, and the case dies if the anchor moved.
subst() {
  python3 - "$T/$1" "$2" "$3" <<'PYEND'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
assert s.count(old) == 1, f"{old!r} found {s.count(old)} times in {p}"
open(p, "w").write(s.replace(old, new, 1))
PYEND
}
# Insert an extra router just above Paquebot's own.
add_router() { subst $ROUTERS "    # Paquebot (PAQ-30): mail and calendar" "$1
    # Paquebot (PAQ-30): mail and calendar"; }
PAQ_RULE='"Host(`paquebot.zerogravity.industries`)"'

run() {   # run <name> <want-exit> <needle>...
  local name="$1" want="$2"; shift 2
  local out rc missing=""
  out="$("$T/scripts/check-edge-auth.sh" --config-only 2>&1)"; rc=$?
  for needle in "$@"; do printf '%s' "$out" | grep -qF -- "$needle" || missing="$missing [$needle]"; done
  if [ "$rc" -ne "$want" ]; then bad "$name: exit $rc, expected $want"
  elif [ -n "$missing" ]; then bad "$name: output lacks$missing"
  else ok "$name"; fi
}

echo "=== check-edge-auth.sh owner-only hosts (PAQ-30) ==="
fresh
run "the real config -> green" 0 "ok    owner-only hosts:" "ok    paquebot: only 4033 is routed"

fresh; add_router "    paquebot-wide:
      entryPoints:
        - public
      rule: $PAQ_RULE
      service: paquebot
      middlewares:
        - cf-access-jwt
"
run "a router for the host on the public entrypoint -> red" 1 \
  "FAIL  owner-only hosts: paquebot.zerogravity.industries: router paquebot-wide is on ['public']"

fresh; add_router "    paquebot-both:
      entryPoints:
        - internal
        - public
      rule: $PAQ_RULE
      service: paquebot
      middlewares:
        - cf-access-jwt
"
run "a router on internal AND public -> red" 1 "router paquebot-both is on ['internal', 'public']"

fresh; subst $ROUTERS '      rule: "Host(`paquebot.zerogravity.industries`)"
      service: paquebot
      middlewares:
        - cf-access-jwt' '      rule: "Host(`paquebot.zerogravity.industries`)"
      service: paquebot
      middlewares: []'
run "the paquebot router loses cf-access-jwt -> red" 1 \
  "FAIL  owner-only hosts: paquebot.zerogravity.industries: router paquebot has no cf-access-jwt"

fresh; subst $ROUTERS '      rule: "Host(`paquebot.zerogravity.industries`)"' '      rule: "Host(`paquebot.zerogravity.industries`) && PathPrefix(`/api`)"'
run "the rule narrows to a path (the rest of the host left to something else) -> red" 1 \
  "router paquebot rule is not exactly Host("

fresh; add_router "    paquebot-hook:
      entryPoints:
        - internal
      rule: \"Host(\`paquebot.zerogravity.industries\`) && Path(\`/hook\`)\"
      service: paquebot
"
run "a path bypass: a second internal router with no middleware -> red" 1 \
  "router paquebot-hook has no cf-access-jwt"

fresh; subst scripts/check-edge-auth.sh "EXEMPT_JSON='{\"switchyard-github-webhook\"" "EXEMPT_JSON='{\"paquebot\": \"a reason\", \"switchyard-github-webhook\""
run "the paquebot router added to the exemption list -> red" 1 "router paquebot is exempt from origin auth"

fresh; subst docker-compose.yml "    container_name: paquebot
" "    container_name: paquebot
    ports:
      - \"4033:4033\"
"
run "paquebot publishes 4033 -> red" 1 "FAIL  owner-only hosts: paquebot publishes a port"

fresh; subst docker-compose.yml "    container_name: paquebot
" "    container_name: paquebot
    ports:
      - \"127.0.0.1:4034:4034\"
"
run "paquebot publishes the MCP port, even on loopback -> red" 1 "paquebot publishes a port"

fresh; subst docker-compose.yml "    container_name: postgres-paquebot
" "    container_name: postgres-paquebot
    ports:
      - \"5432:5432\"
"
run "postgres-paquebot publishes a port -> red" 1 "postgres-paquebot publishes a port"

fresh; subst $ROUTERS '          - url: "http://paquebot:4033"' '          - url: "http://paquebot:4034"'
run "the paquebot router sends to the MCP listener (4034) -> red" 1 "routes to paquebot on port 4034"

fresh; add_router "    paquebot-db:
      entryPoints:
        - internal
      rule: \"Host(\`db.zerogravity.industries\`)\"
      service: paquebot-db
      middlewares:
        - cf-access-jwt
"
subst $ROUTERS '    paquebot:
      loadBalancer:' '    paquebot-db:
      loadBalancer:
        servers:
          - url: "http://postgres-paquebot:5432"

    paquebot:
      loadBalancer:'
run "any router sends to postgres-paquebot -> red" 1 "routes to postgres-paquebot"

fresh; subst docker-compose.yml ",paquebot.zerogravity.industries
" "
"
run "paquebot taken off Purser's lock list -> red" 1 "paquebot.zerogravity.industries is not on the purser lock list"

fresh; subst $ROUTERS '    paquebot:
      entryPoints:
        - internal
      rule: "Host(`paquebot.zerogravity.industries`)"
      service: paquebot
      middlewares:
        - cf-access-jwt
' ''
run "the paquebot router removed -> red (a locked host with no router proves nothing)" 1 \
  "paquebot.zerogravity.industries: no router names it"

echo
if [ "$FAILS" -ne 0 ]; then echo "$FAILS case(s) FAILED"; exit 1; fi
echo "All cases passed."
