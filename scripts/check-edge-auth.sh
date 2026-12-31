#!/usr/bin/env bash
# check-edge-auth.sh — Assert the origin rejects a spoofed Host (SERV-106), and that
# Cloudflare's edge gates every host in front of it (SERV-171).
#
# Cloudflare Access is enforced at Cloudflare's EDGE. The origin used to re-check
# nothing, so anything that could open a connection to Traefik's `internal`
# entrypoint got the tunneled apps by naming one in a Host header:
#
#   curl -H "Host: switchyard.zerogravity.industries" http://traefik:9080/  -> 200
#
# unauthenticated production Switchyard. This script is that command, run against
# the live stack, asserting it now returns 403.
#
# It is deliberately BOTH a config check and a live probe, because they fail
# differently. The config half catches "someone added a tunneled router and did
# not attach the middleware" at review time. The live half catches everything
# else — a guard that is down, in audit mode, holding no signing keys, or wired
# to an address Traefik cannot reach. A config file that says the right thing
# while the origin serves 200 is the exact failure SERV-106 exists to close, and
# only the live probe sees it.
#
# WHAT IS CHECKED
#   0. Every router (http, tcp and udp) names its `entryPoints` (SERV-391). Traefik
#      attaches a router that names none to the default entrypoints, so it can be served
#      on `internal` or `public` while check 1 and the `-direct` rule, which select
#      routers by the entrypoint they name, never look at it. No exemption covers this.
#   1. Every router on the `internal` entrypoint carries the cf-access-jwt
#      middleware.
#   2. The guard's CF_ACCESS_AUD_MAP covers exactly the GATED routers' hosts — no
#      unmapped host (which would be unreachable) and no dead entry. A host whose
#      every router is exempt (placard) must NOT carry an AUD: an Access
#      application on a host the origin serves openly means the edge and the
#      origin disagree about whether it is open.
#   3. No two hosts in that map share an AUD (SERV-162). Every app on the team
#      domain is signed by the same key, so a shared audience is the
#      single-static-audience failure the per-host map exists to prevent — a wiki
#      token opening Switchyard. Nothing asserted it until SERV-162.
#   4. Where a service validates the same assertion itself for SSO (switchyard,
#      lyceum, chronicle), its CF_ACCESS_AUD matches the map entry for ITS OWN
#      HOST — not merely "appears somewhere in the map", which a real but
#      wrong-host audience satisfies, i.e. exactly the case 3 is about. The link
#      is router -> service -> loadBalancer url -> container. A routed container
#      carrying no audience of its own is treated as a proxy and lends its host to
#      the dependency that owns one (switchyard's host is routed at
#      switchyard-frontend); one that carries its own audience is its own
#      application and lends nothing, which is what keeps switchyard-mcp from
#      lending its host to the backend it depends on.
#   5. When switchyard-mcp is in the compose file, switchyard's CF_ACCESS_MCP_AUD
#      equals its MCP_CF_ACCESS_AUD (SERV-161). A different question from 4: that
#      one asks whether an audience is registered for a HOST, this asks whether
#      the API server will ACCEPT an assertion minted for the MCP application when
#      the MCP forwards it to POST /v1/auth/sso/cloudflare. It is here because it
#      is the only Access misconfiguration in this estate that fails silently and
#      green — see the block itself for what that looked like.
#   5b. Every service reading the estate MCP gateway's audience (a variable ending
#      in CF_ACCESS_GATEWAY_AUD) carries the same tag; that tag is a mapped AUD; and
#      it is never one of a reader's own web/MCP audiences (SERV-266). The same
#      silent-and-green failure as 5, with more than two readers.
#   5c. When heitan is in the compose file, every backend it is configured for has its
#      readers carrying heitan's own audience (SERV-268); a missing one is a FAIL once heitan's
#      audience is real and a NOTE while it is a placeholder.
#   5d. A `__PLACEHOLDER__` audience anywhere is PEND under --config-only and a FAIL in a
#      deploy (SERV-268): a service may be added before its Access application exists.
#   6. traefik.yml's `internal` address matches Traefik's ipv4_address in the
#      compose file — if they disagree, Traefik binds an address it does not hold
#      and every tunneled app goes dark.
#   7. LIVE: the guard reports healthy and is in `enforce` mode.
#   8. LIVE: a spoofed-Host request to the internal entrypoint returns 403, for
#      every tunneled host, from the HOST — which reaches container ports whether
#      or not they are published, and is the probe angle SERV-107's review asked
#      for.
#   9. LIVE: a host with no router at all does not get a 200 either.
#  10. LIVE: the entrypoint answers on its bound address and on NO OTHER address the
#      Traefik container holds. `address: "1.2.3.4:9080"` is the whole of what makes
#      the entrypoint unreachable from the app network (SERV-107) — and until this
#      check existed, nothing asserted it: every probe above aims at the bound
#      address, so a regression to `:9080` would pass all of them.
#  11. LIVE: every gated host is fronted by a Cloudflare Access APPLICATION (SERV-171).
#      An unauthenticated request through Cloudflare's edge must be redirected to the
#      guard's own team domain, at the login for THAT host, and the audience in the
#      redirect (`kid=`) must equal the host's CF_ACCESS_AUD_MAP entry.
#  13. OWNER-ONLY HOSTS (PAQ-30). Every host on Purser's lock list is on `internal` only, behind
#      cf-access-jwt, with a bare Host rule, and no other router (any hostname, entrypoint or
#      service name) reaches their containers; Paquebot and Freeboard also publish no port,
#      and their MCP ports and postgres-paquebot are never routed. Config only. It reads
#      routers and compose, not Cloudflare: Access policies are `purser access`.
#  12. MIXED HOSTS (COOK-41). A host may be gated on ONE exact path and public
#      everywhere else: a gated router for `Host(h) && Path(p)` carrying cf-access-jwt
#      with an explicit `priority`, above a public router (bare Host, strip-cf-access,
#      NO cf-access-jwt) that is exempt WITH A STATED REASON. Config: the gated rule is
#      exactly Host + one exact Path (no PathPrefix, no negation anywhere on the host),
#      the gated priority is strictly above the public one's (explicit, or Traefik's
#      default of rule length), the public router strips Cf-Access-* and every exemption
#      carries a non-empty reason. Live: the spoofed-Host and edge probes target the
#      GATED PATH, not `/` or `/healthz` (both would reach the public router), and the
#      edge must answer the Access 302 there, never the SPA's 200 or Traefik's 404.
#
# TWO CLAIMS, NOT ONE (SERV-171). Checks 1-10 prove the ORIGIN authenticates. They
# cannot prove the host is Access-GATED, because whether an Access application exists
# for a hostname is Cloudflare dashboard state and nothing in this repo reads it. That
# gap was real: catenary went live with its router, its middleware and its AUD-map
# entry all correct while the Access application had been created against a typo'd
# hostname, and this script was green throughout. Nothing was exposed — the guard
# refused every request, which is what it is for — but the host was gated SHUT rather
# than gated: no assertion could be obtained for it, so the guard would have 403'd
# legitimate callers for ever, and the estate had one layer of defence where it
# believed it had two. Check 11 is the only one that speaks to the edge, so the
# closing summary reports the two claims separately rather than implying the second
# from the first.
#
# TWO EDGES, ONE SCRIPT (SERV-93). `--dev` points every one of the checks above at
# the dev project's edge instead: config/traefik-dev/, docker-compose.dev.yml,
# cf-access-guard-dev, traefik-dev's address on construct_dev_edge_net. The dev edge
# is a second Traefik and a second tunnel rather than a leg of prod's, so there is
# nothing shared to get confused about — but the QUESTION is identical, and asking it
# with a second copy of this script is how the two would drift apart. The only
# difference in substance is the exemption allowlist: prod has two entries (the
# GitHub webhook's exact path, and placard's whole host — public by design,
# IDEA-22), dev has none and must keep having none.
#
# Usage:
#   ./scripts/check-edge-auth.sh                 # config + live (what deploy.yml runs)
#   ./scripts/check-edge-auth.sh --config-only   # config only, for a checkout with no stack
#   ./scripts/check-edge-auth.sh --dev           # the dev edge (make dev-edge-auth-check)
#   ./scripts/check-edge-auth.sh --dev --config-only
#
# Exit codes:
#   0  the origin authenticates and the edge gates (--config-only: the config is sound)
#   1  a property is violated
#   2  usage / missing dependency error

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"
MIDDLEWARE="cf-access-jwt"

CONFIG_ONLY=0
DEV=0
while [ $# -gt 0 ]; do
  case "$1" in
    --config-only) CONFIG_ONLY=1 ;;
    --dev)         DEV=1 ;;
    *) printf 'usage: check-edge-auth.sh [--dev] [--config-only]\n' >&2; exit 2 ;;
  esac
  shift
done

# Everything that differs between the two edges, gathered in one place so a reader can
# see the whole of the difference rather than hunting for it. The CHECKS below are
# identical for both.
if [ "$DEV" -eq 1 ]; then
  EDGE_LABEL="Dev edge auth (SERV-93)"
  ROUTERS="$REPO_ROOT/config/traefik-dev/dynamic/routers.yml"
  STATIC="$REPO_ROOT/config/traefik-dev/traefik.yml"
  COMPOSE="$REPO_ROOT/docker-compose.dev.yml"
  GUARD_CONTAINER="${GUARD_CONTAINER:-cf-access-guard-dev}"
  TRAEFIK_SERVICE="traefik-dev"
  EDGE_NET="construct_dev_edge_net"
  # No exemptions, and that is a property to keep. Prod exempts the GitHub webhook
  # because Access cannot authenticate GitHub and the endpoint is HMAC-gated instead;
  # dev holds no GITHUB_WEBHOOK_SECRET and must never receive a real webhook, so an
  # unauthenticated path into a tier running untested `latest` builds would buy
  # nothing. An empty allowlist here is what makes adding one a visible diff.
  EXEMPT_JSON='{}'
else
  EDGE_LABEL="Edge auth (SERV-106)"
  ROUTERS="$REPO_ROOT/config/traefik/dynamic/routers.yml"
  STATIC="$REPO_ROOT/config/traefik/traefik.yml"
  COMPOSE="$REPO_ROOT/docker-compose.yml"
  GUARD_CONTAINER="${GUARD_CONTAINER:-cf-access-guard}"
  TRAEFIK_SERVICE="traefik"
  EDGE_NET="construct_edge_net"
  # Routers deliberately NOT behind the middleware. Every entry is a hole in origin
  # auth, so this is an ALLOWLIST and not a pattern: an internal router that is
  # neither gated nor named here fails the check. Adding to it is a reviewable diff in
  # a security script, which is the point — the failure mode this exists to prevent is
  # an exemption nobody had to argue for.
  EXEMPT_JSON='{"switchyard-github-webhook": "GitHub cannot authenticate to Access; the endpoint is HMAC-gated by GITHUB_WEBHOOK_SECRET", "placard": "public by design (IDEA-22): every surface this host serves (mark mirror, front page, API) is contractually fetchable with no session — placard-host URLs are rendered sessionless in viewers browsers as launcher tiles and badges, and a gate turns them into silent login-HTML failures; content mirrors a public GitHub repo and the one write path is token-gated in the app", "cook-public": "public reads by decision (COOK-41, COOK-21): every route outside /auth/sso is served to anyone, the SPA and read-only API; writes are refused 401 by the app itself without its own session cookie, which is minted only at /auth/sso, the one path this host still gates (cook-login, cf-access-jwt, priority above this router). strip-cf-access removes any client-sent Cf-Access-* header here. Public only once the owner narrows the Access app to /auth/sso; until then Access still gates the whole host at the edge", "trestle-media": "path-bounded to /m/ + /healthz (SERV-134/SERV-206), nearer the webhook shape than the whole-host placard exemption: GitHub cannot authenticate to Access either, so a gate here serves login HTML to its camo image proxy where an embedded screenshot belongs — the same silent failure placard exists to avoid — while /v1 (the bearer-gated upload API) is loopback-only and does not exist on this host, every served blob was PUT there by a token the serve log names, and the allow-list, size caps and content-addressed URLs bound what is exposed"}'
fi

err() { printf '%s\n' "$*" >&2; }
for dep in python3; do
  command -v "$dep" >/dev/null 2>&1 || { err "ERROR: required dependency '$dep' not found in PATH"; exit 2; }
done
for f in "$ROUTERS" "$STATIC" "$COMPOSE"; do
  [ -f "$f" ] || { err "ERROR: $f not found"; exit 2; }
done

FAIL=0

# AN EMPTY AUD MAP IS PENDING SETUP, NOT A REGRESSION — but only while nothing is
# serving. The dev edge ships with CF_ACCESS_AUD_MAP empty because the AUDs come from
# Access applications that do not exist until someone creates them, and the guard
# refuses to start on an empty map, so an unconfigured dev edge cannot be serving
# anything. Reporting that as FAIL makes the ordinary pending state indistinguishable
# from a real fault and puts a permanent red in front of a check that should be usable
# in CI.
#
# Narrow on purpose. It applies only when the map is ENTIRELY empty, only in --dev, and
# only when the guard is not running. A map with some entries but not others is drift; a
# running guard means the edge IS serving and every host had better be mapped. Prod is
# never eligible.
AUD_PENDING_OK=0
if [ "$DEV" -eq 1 ]; then
  if ! command -v docker >/dev/null 2>&1 \
     || [ "$(docker inspect -f '{{.State.Running}}' "$GUARD_CONTAINER" 2>/dev/null || echo false)" != "true" ]; then
    AUD_PENDING_OK=1
  fi
fi

# The config parse below also emits the live half's probe list, so both halves
# read one parse of one file and cannot disagree about which hosts are tunneled.
PROBES="$(mktemp)"
trap 'rm -f "$PROBES"' EXIT

echo "=== $EDGE_LABEL ==="
echo

# --- 1-4. Configuration ------------------------------------------------------
# Parsed structurally, not grepped: a grep for the middleware name would match it
# in a comment, and would not notice a router that lists it under the wrong key.
# The AUD map is read from the RAW compose file rather than `docker compose
# config` for the reason the wiki generator does the same (SERV-101) — the
# resolved view interpolates every variable, and this script has no business
# holding the deployed environment.
ROUTERS="$ROUTERS" STATIC="$STATIC" COMPOSE="$COMPOSE" MIDDLEWARE="$MIDDLEWARE" PROBE_OUT="$PROBES" \
TRAEFIK_SERVICE="$TRAEFIK_SERVICE" EDGE_NET="$EDGE_NET" EXEMPT_JSON="$EXEMPT_JSON" \
AUD_PENDING_OK="$AUD_PENDING_OK" CONFIG_ONLY="$CONFIG_ONLY" DEV_EDGE="$DEV" \
python3 <<'PY' || FAIL=1
import json, os, re, sys, yaml

routers_file, static_file, compose_file = os.environ["ROUTERS"], os.environ["STATIC"], os.environ["COMPOSE"]
middleware = os.environ["MIDDLEWARE"]
fail = False

def bad(msg):
    global fail
    print(f"  FAIL  {msg}")
    fail = True

# The exemption allowlist for whichever edge is being checked — set by the shell
# above, where both edges' values sit side by side. See there for why prod has one
# entry and dev has none.
EXEMPT = json.loads(os.environ["EXEMPT_JSON"])

_dynamic_doc = yaml.safe_load(open(routers_file)) or {}
_routers_doc = _dynamic_doc.get("http", {}) or {}
routers = _routers_doc.get("routers", {}) or {}
# The service backends, needed to answer WHICH host a given container is served
# on (SERV-162). Without this the audience cross-check can only ask whether a
# value appears somewhere in the map, which a wrong-but-real AUD satisfies.
router_services = _routers_doc.get("services", {}) or {}

# EVERY ROUTER NAMES ITS ENTRYPOINTS (SERV-391). Everything below that picks routers by
# entrypoint reads the list the router wrote, so one that wrote none is in no selection,
# while Traefik serves it on the default entrypoints. Refused outright, rather than
# counted as `internal`, because it would be on others too: neither static config sets
# `asDefault`, so in prod `public` is a default as well. An absent key, a null and an
# empty list are all "none".
unnamed = sorted(
    f"{proto}:{n}"
    for proto in ("http", "tcp", "udp")
    for n, r in ((_dynamic_doc.get(proto) or {}).get("routers") or {}).items()
    if not (r or {}).get("entryPoints")
)
if unnamed:
    bad(f"router(s) naming no entryPoints: {', '.join(unnamed)}")
    print("        Traefik attaches such a router to the default entrypoints, and none of the")
    print("        per-entrypoint checks here would look at it. Name its `entryPoints`.")
else:
    print("  ok    every router names its entryPoints")

# THE REST OF WHAT NO SELECTION LOOKS AT (SERV-405). Everything below reads one file, and
# in it the http routers on `internal` and `public`. Traefik loads the whole directory
# (the file provider's `directory:`, subdirectories included), and a router may name any
# entrypoint. So the shape is refused rather than searched: one dynamic config file, http
# routers only (a tcp or udp router cannot carry the middleware), on those entrypoints only.
# `traefik` and `ping` serve Traefik's own endpoints; dev has no `public` at all.
_dyn_dir = os.path.dirname(routers_file)
extra = sorted(
    os.path.relpath(os.path.join(d, f), _dyn_dir)
    for d, _, files in os.walk(_dyn_dir, followlinks=True) for f in files
    if f.lower().endswith((".yml", ".yaml", ".toml"))
    and os.path.join(d, f) != routers_file
)
if extra:
    bad(f"unread dynamic config file(s): {', '.join(extra)}")
    print("        Traefik loads every one of them, and this script reads only routers.yml, so a")
    print("        router in another file is checked by nothing. Move it into routers.yml.")
else:
    print("  ok    routers.yml is the only dynamic config file")

ALLOWED_EPS = {"internal"} if os.environ.get("DEV_EDGE") == "1" else {"internal", "public"}
stray = False
for proto in ("http", "tcp", "udp"):
    for n, r in sorted(((_dynamic_doc.get(proto) or {}).get("routers") or {}).items()):
        if proto != "http":
            stray = True
            bad(f"{proto} router {n}: only http routers can carry {middleware}, so nothing gates it")
        for ep in (r or {}).get("entryPoints") or []:
            if ep not in ALLOWED_EPS:
                stray = True
                bad(f"{proto} router {n} is on `{ep}`, where nothing here checks it "
                    f"(allowed: {', '.join(sorted(ALLOWED_EPS))})")
if not stray:
    print(f"  ok    every router is http, on {' or '.join(sorted(ALLOWED_EPS))} only")

internal = {n: r for n, r in routers.items() if "internal" in (r.get("entryPoints") or [])}

if not internal:
    bad("no routers on the `internal` entrypoint — this check would pass vacuously")
else:
    missing = sorted(n for n, r in internal.items()
                     if middleware not in (r.get("middlewares") or []) and n not in EXEMPT)
    if missing:
        bad(f"internal routers with no {middleware} middleware: {', '.join(missing)}")
        print(f"        Those hosts are served without any origin-side check of the")
        print(f"        Cloudflare Access assertion. Add `{middleware}` to each, or — if one")
        print(f"        genuinely cannot carry it — add it to EXEMPT in this script with a reason.")
    else:
        gated = len(internal) - len([n for n in EXEMPT if n in internal])
        print(f"  ok    all {gated} gated internal router(s) carry {middleware}")

# Named, never silent. An exemption that stops being printed is an exemption that
# stops being noticed — and an edge with NO exemptions has to say so too, or "we
# checked and there are none" is indistinguishable from "we forgot to look".
if not EXEMPT:
    print("  ok    no router is exempt from origin auth on this edge")
for name, why in sorted(EXEMPT.items()):
    if name in internal:
        print(f"  ok    {name} is exempt by design — {why}")
    else:
        bad(f"EXEMPT names {name}, which is not an internal router — stale entry, remove it")

# The `public` entrypoint's own rule (CANT-284, every router on it since SERV-405). These
# are on the open 443 with no Access in front, so what keeps a spoofed Cf-Access-* header
# from authenticating anyone is `strip-cf-access`, and what keeps a known-bad address out
# is `crowdsec-bouncer`. Nothing above looks at them (it iterates `internal`). Each also
# names its hosts, and none of those may be a tunneled one: a second way in on `public`
# goes round Access whatever middlewares it carries. A router that only answers with
# deny-all (the catch-all, the /admin blackholes) forwards nothing and is exempt.
tunneled = {h.lower() for r in internal.values() for h in re.findall(r"Host\(`([^`]+)`\)", r.get("rule", ""))}
public = {n: r for n, r in routers.items()
          if "public" in (r.get("entryPoints") or []) and r.get("middlewares") != ["deny-all"]}
if not public:
    print("  ok    no router forwards from the `public` entrypoint of this edge")
else:
    lacking = False
    public_ok = True
    for n, r in sorted(public.items()):
        rule = r.get("rule", "")
        gap = [m for m in ("crowdsec-bouncer", "strip-cf-access") if m not in (r.get("middlewares") or [])]
        if gap:
            lacking = True
            bad(f"public router {n} lacks {', '.join(gap)}")
        named = {h.lower() for h in re.findall(r"Host\(`([^`]+)`\)", rule)}
        if not named or "HostRegexp" in rule or "!" in rule:
            public_ok = False
            bad(f"public router {n} does not name its host with a plain Host(`...`): {rule!r}")
        if named & tunneled:
            public_ok = False
            bad(f"public router {n} names tunneled host(s) {', '.join(sorted(named & tunneled))}: "
                f"it serves them with no Access in front")
    if lacking:
        print("        A public host is on the open 443 with no Cloudflare Access in front of it.")
        print("        Without strip-cf-access a spoofed Cf-Access-* header reaches the service;")
        print("        without crowdsec-bouncer a banned address is not refused at the edge.")
    elif public_ok:
        print(f"  ok    all {len(public)} public router(s) carry crowdsec-bouncer and strip-cf-access, on hosts of their own")

# Host(`x`) is the only rule form used on this entrypoint; anything else is a
# router this script cannot reason about and is reported rather than ignored.
hosts = {}
host_routers = {}
for name, r in internal.items():
    found = re.findall(r"Host\(`([^`]+)`\)", r.get("rule", ""))
    if not found:
        bad(f"router {name} has no Host(`...`) rule, so its audience cannot be checked")
    for h in found:
        hosts[h.lower()] = name
        host_routers.setdefault(h.lower(), []).append(name)

# A host whose EVERY router is exempt is open by design (placard). It needs no
# AUD — there is deliberately no Access application — and the live half asserts
# it SERVES rather than that it refuses. Computed per-host, not per-router,
# because switchyard's host carries both a gated router and the exempt webhook
# path and must stay in the gated set.
open_hosts = {h for h, names in host_routers.items() if all(n in EXEMPT for n in names)}

# MIXED HOSTS (COOK-41): gated on one exact path, public elsewhere. See the header.
# A host is mixed when it has BOTH a gated router and an exempt router whose rule is a
# bare Host(). Everything that keeps such a host safe is asserted here, in config, so CI
# catches a lowered priority or a dropped middleware without needing the live probe.
for _n, _why in EXEMPT.items():
    if not isinstance(_why, str) or not _why.strip():
        bad(f"EXEMPT entry {_n} has no stated reason — an exemption nobody argued for")

BARE_HOST = re.compile(r"Host\(`([^`]+)`\)")
def _norm(rule):
    return re.sub(r"\s+", " ", (rule or "").strip())
mixed = {}   # host -> exact gated path
for h, names in sorted(host_routers.items()):
    public = [n for n in names if n in EXEMPT and BARE_HOST.fullmatch(_norm(internal[n].get("rule")))]
    gated_rs = [n for n in names if n not in EXEMPT]
    if not (public and gated_rs):
        continue
    ok_host = True
    def mbad(msg):
        global ok_host
        ok_host = False
        bad(msg)
    for n in names:
        if "!" in internal[n].get("rule", ""):
            mbad(f"mixed host {h}: router {n} uses a negated matcher; a negation cannot be reasoned about, spell the gated path as an exact Path()")
    if len(gated_rs) != 1:
        mbad(f"mixed host {h}: expected exactly one gated router, found {', '.join(gated_rs)}")
    for g in gated_rs:
        m = re.fullmatch(r"Host\(`" + re.escape(h) + r"`\) && Path\(`(/[^`]*)`\)", _norm(internal[g].get("rule")), re.I)
        if not m:
            mbad(f"mixed host {h}: gated router {g} must match exactly Host(`{h}`) && Path(`/...`), not {internal[g].get('rule')!r}")
            continue
        gp = internal[g].get("priority")
        if isinstance(gp, bool) or not isinstance(gp, int) or gp == 0:
            mbad(f"mixed host {h}: gated router {g} has no explicit integer priority; Traefik would rank it by rule length")
        else:
            for pn in public:
                pr = internal[pn]
                pp = pr.get("priority") or len(pr.get("rule", ""))   # Traefik reads priority 0 as unset
                if gp <= pp:
                    mbad(f"mixed host {h}: gated router {g} (priority {gp}) is not above public router {pn} (priority {pp}); the public router would swallow the gated path")
        if ok_host:
            mixed[h] = m.group(1)
    for pn in public:
        mws = internal[pn].get("middlewares") or []
        if "strip-cf-access" not in mws:
            mbad(f"mixed host {h}: public router {pn} lacks strip-cf-access, so a forged Cf-Access-* header reaches the app on the public paths")
        if middleware in mws:
            mbad(f"mixed host {h}: public router {pn} carries {middleware}; it would refuse every anonymous request")
    if ok_host:
        print(f"  ok    mixed host {h}: gated only on {mixed[h]} ({', '.join(gated_rs)} above {', '.join(public)}), public elsewhere")

raw = open(compose_file).read()

def env_values(var):
    return re.findall(rf"^\s*-\s*{var}=(.*)$", raw, re.M)

# Parsed once, here, because two checks below need it: the entrypoint-bind check
# and the SERV-161 audience pair. RAW compose deliberately — never
# `docker compose config`, which interpolates every variable and would pull the
# rendered .env into this script's view (the same rule the wiki generator
# follows, SERV-101).
compose_doc = yaml.safe_load(raw) or {}

# Distinguishes "key not declared" from "declared with an empty/absent value".
_ABSENT = object()

def service_env(service):
    """A service's environment as a dict, whether compose spells it as a list
    of KEY=VALUE strings or as a mapping. Returns {} for a service that is not
    in the file, so a caller can ask about a service that may not be deployed."""
    spec = ((compose_doc.get("services") or {}).get(service) or {}).get("environment") or {}
    if isinstance(spec, dict):
        return {k: "" if v is None else str(v) for k, v in spec.items()}
    out = {}
    for item in spec:
        text = str(item)
        if "=" in text:
            k, _, v = text.partition("=")
            out[k.strip()] = v
        else:
            # Bare passthrough (`- FOO`), which compose fills from the env file.
            # None, not "", so a caller can tell "not declared here" from
            # "declared, value not visible in the tracked file" — the idiom is
            # live in this repo (SIGNET_API_TOKEN, AMBER_API_TOKEN,
            # PROMOTE_DISPATCH_TOKEN), and reporting it as absent would name a
            # specific, wrong cause on a check that gates the prod deploy.
            out[text.strip()] = None
    return out

# 13. OWNER-ONLY HOSTS (PAQ-30). Purser's lock list (PURSER_OWNER_ONLY_HOSTS on the purser
# service) names the hosts that are the owner's alone. Purser keeps the Cloudflare half of
# that (Self-Only policy); nothing kept the ORIGIN half, which is what this is: a router or
# a port added later can open such a host wider while every other check here stays green.
# Routers are selected two ways, because either alone is evaded by the other's blind spot:
# by NAME (the host's text is in the rule) and by BACKEND (the router, under any service
# name, reaches a container one of the host's routers reaches). A `paquebot-direct` host, an
# unrelated hostname or a HostRegexp on `public` pointing at the container has none of the
# host's text but the same backend.
#   - every router that names a locked host is on `internal` ONLY, carries cf-access-jwt, is
#     not in EXEMPT, and has a rule that is exactly Host(`h`): no path left open, no second
#     host, no PathPrefix split (COOK-41); a locked host has at least one such router;
#   - every router of ANY protocol that reaches a container behind a locked host's routers is
#     one of that host's own routers; services are resolved through weighted and mirroring
#     services, and a second service name for the same container reaches it all the same;
#   - each of those containers is in the compose file.
# Published ports are NOT asserted for the whole list: sextant publishes 4015 on the LAN on
# purpose and plimsoll and alembic publish on loopback. They are asserted for Paquebot, whose
# mail is the most private thing here: nothing routes to postgres-paquebot, nothing routes
# to paquebot on any port but 4033 (4034 is the agents' MCP listener), and neither container
# publishes a port at all, not even on loopback. Freeboard (FRBD-29) is held to the same, on
# port 4032, and its router keeps access logging off: its paths and queries are about money.
# (postgres-private being off the edge is check-plimsoll-sandbox.py's.)
# This reads routers, services and compose ports. It does not read Cloudflare: whether the
# Access application is owner only is `purser access`, and no file here says.
lock_raw = (service_env("purser").get("PURSER_OWNER_ONLY_HOSTS") or "").strip()
locked = sorted({h.strip().lower() for h in lock_raw.split(",") if h.strip()})
compose_services = compose_doc.get("services") or {}

def published_ports(svc):
    out = []
    for p_ in (compose_services.get(svc) or {}).get("ports") or []:
        if isinstance(p_, dict):
            out.append((str(p_.get("host_ip") or ""), p_))
        else:
            parts = str(p_).split(":")
            ip_ = ":".join(parts[:-2]) if len(parts) >= 3 else ""
            out.append((ip_.strip("[]"), p_))
    return out

def _svc_name(n):
    return str(n or "").split("@")[0]

def backends(proto, service_name, _seen=None):
    """(container, port) pairs a service reaches, through weighted and mirroring services.
    An unresolvable name (api@internal, a typo) reaches nothing here."""
    _seen = _seen or set()
    name = _svc_name(service_name)
    if (proto, name) in _seen:
        return []
    _seen.add((proto, name))
    svc = (((_dynamic_doc.get(proto) or {}).get("services")) or {}).get(name) or {}
    out = []
    for srv in ((svc.get("loadBalancer") or {}).get("servers") or []):
        loc = str((srv or {}).get("url") or (srv or {}).get("address") or "")
        m_ = re.match(r"(?:[a-z]+://)?([^:/]+)(?::(\d+))?", loc)
        if m_:
            out.append((m_.group(1), m_.group(2)))
    for sub in ((svc.get("weighted") or {}).get("services") or []):
        out += backends(proto, (sub or {}).get("name"), _seen)
    mir = svc.get("mirroring") or {}
    if mir.get("service"):
        out += backends(proto, mir.get("service"), _seen)
    for sub in (mir.get("mirrors") or []):
        out += backends(proto, (sub or {}).get("name"), _seen)
    return out

all_routers = [(proto, n, r or {})
               for proto in ("http", "tcp", "udp")
               for n, r in ((_dynamic_doc.get(proto) or {}).get("routers") or {}).items()]

if os.environ.get("DEV_EDGE") == "1":
    print("  ok    owner-only hosts: the dev edge has no Purser lock list, nothing to check")
elif not locked:
    bad("owner-only hosts: PURSER_OWNER_ONLY_HOSTS is blank or missing on the purser service, so no host is checked as owner only")
else:
    oo_bad = []
    owner_of = {}      # container -> the locked host whose own routers reach it
    own_routers = {}   # locked host -> {(proto, name)} of the routers that name it
    for h in locked:
        named = [(proto, n, r) for proto, n, r in all_routers if h in str(r.get("rule") or "").lower()]
        own_routers[h] = {(proto, n) for proto, n, _ in named}
        if not any(proto == "http" for proto, _, _ in named):
            oo_bad.append(f"{h}: no http router names it, so nothing proves it is gated")
        for proto, n, r in sorted(named, key=lambda t: (t[0], t[1])):
            if proto != "http":
                oo_bad.append(f"{h}: {proto} router {n} names an owner-only host")
                continue
            eps = r.get("entryPoints") or []
            if eps != ["internal"]:
                oo_bad.append(f"{h}: router {n} is on {eps}, an owner-only host is on `internal` only")
            if middleware not in (r.get("middlewares") or []):
                oo_bad.append(f"{h}: router {n} has no {middleware}")
            if n in EXEMPT:
                oo_bad.append(f"{h}: router {n} is exempt from origin auth")
            if not re.fullmatch(r"\s*Host\(`" + re.escape(h) + r"`\)\s*", r.get("rule") or "", re.I):
                oo_bad.append(f"{h}: router {n} rule is not exactly Host(`{h}`), so a path or another host is open")
            for tgt, _port in backends("http", r.get("service")):
                if tgt not in compose_services:
                    oo_bad.append(f"{h}: router {n} points at {tgt!r}, which is not a compose service")
                else:
                    owner_of.setdefault(tgt, h)
    PAQ_HOST = "paquebot.zerogravity.industries"
    FB_HOST = "freeboard.zerogravity.industries"
    for h in (PAQ_HOST, FB_HOST):
        if h not in locked:
            oo_bad.append(f"{h} is not on the purser lock list")
    for proto, n, r in all_routers:
        for tgt, port_ in backends(proto, r.get("service")):
            h = owner_of.get(tgt)
            if h and (proto, n) not in own_routers[h]:
                oo_bad.append(f"{proto} router {n} reaches {tgt}, which is behind owner-only host {h}, but is not that host's own router")
            if tgt == "postgres-paquebot":
                oo_bad.append(f"router {n} routes to postgres-paquebot, which never gets a route")
            if tgt == "paquebot" and port_ != "4033":
                oo_bad.append(f"router {n} routes to paquebot on port {port_}; only 4033 is routed, never the MCP listener (4034)")
            if tgt == "freeboard" and port_ != "4032":
                oo_bad.append(f"router {n} routes to freeboard on port {port_}; only 4032 is routed, never the MCP listener")
            if tgt == "freeboard" and (r.get("observability") or {}).get("accessLogs") is not False:
                oo_bad.append(f"router {n} reaches freeboard with access logging on")
    for svc in ("paquebot", "postgres-paquebot", "freeboard"):
        if svc not in compose_services:
            oo_bad.append(f"{svc} is not in the compose file, so its ports cannot be checked")
        elif published_ports(svc):
            oo_bad.append(f"{svc} publishes a port; it never does, not even on loopback")
    if oo_bad:
        for line in sorted(set(oo_bad)):
            bad(f"owner-only hosts: {line}")
        print("        These hosts are the owner's alone. A router on `public`, one without")
        print("        cf-access-jwt, a rule wider than the bare host, or any other router, under")
        print("        any hostname or service name, that reaches the same container opens one")
        print("        wider than its Access policy says. Remove the route; if the host really is")
        print("        to be opened, that is a reviewed change to Purser's lock list first.")
    else:
        print(f"  ok    owner-only hosts: {len(locked)} locked host(s) are on `internal` only, behind {middleware}, with a bare Host rule, and no other router reaches their containers")
        print("  ok    paquebot: only 4033 is routed, and neither paquebot nor postgres-paquebot publishes a port")
        print("  ok    freeboard: only 4032 is routed, with access logging off, and it publishes no port")

aud_map_raw = env_values("CF_ACCESS_AUD_MAP")
if len(aud_map_raw) != 1:
    bad(f"expected exactly one CF_ACCESS_AUD_MAP in the compose file, found {len(aud_map_raw)}")
    aud_map = {}
else:
    aud_map = {}
    for entry in re.split(r"[,\s]+", aud_map_raw[0].strip()):
        if not entry:
            continue
        host, _, aud = entry.partition("=")
        aud_map[host.strip().lower()] = aud.strip()

# The team domain the live edge probe expects every Access redirect to point at, read
# from the guard — the service holding the AUD map — because it is the domain the
# guard verifies assertions against. A value the tracked file does not spell out
# cannot be checked against, and must not quietly degrade to "any redirect will do".
team_domain = ""
for _svc in (compose_doc.get("services") or {}):
    _env = service_env(_svc)
    if "CF_ACCESS_AUD_MAP" in _env:
        team_domain = (_env.get("CF_ACCESS_TEAM_DOMAIN") or "").strip()
        break
if not team_domain or "$" in team_domain:
    bad("the guard carries no literal CF_ACCESS_TEAM_DOMAIN, so the live probe has no team domain to check the Access redirect against")
    team_domain = ""

unmapped = sorted(set(hosts) - set(aud_map) - open_hosts)
dead = sorted(set(aud_map) - set(hosts))
misgated = sorted(open_hosts & set(aud_map))
if misgated:
    bad(f"host(s) exempt from origin auth but carrying an AUD: {', '.join(misgated)}")
    print("        An AUD means a gated Access application exists for a host the origin")
    print("        serves openly — the edge and the origin disagree about whether it is")
    print("        open. For placard that gate breaks every launcher icon (IDEA-22):")
    print("        remove the Access application, or remove the exemption, not neither.")
pending = bool(unmapped) and not aud_map and os.environ.get("AUD_PENDING_OK") == "1"
if pending:
    # Not a failure, and not silent either. See the shell above for how narrow this is.
    print(f"  PEND  no AUD recorded yet for: {', '.join(unmapped)}")
    print("        The guard refuses to start on an empty map, so nothing is being served")
    print("        unauthenticated — this edge is not up. Create the Access applications")
    print("        and paste each AUD into CF_ACCESS_AUD_MAP; docs/dev-environment.md has")
    print("        the runbook.")
elif unmapped:
    bad(f"tunneled host(s) with no AUD registered: {', '.join(unmapped)}")
    print("        The guard refuses an unmapped host, so these are unreachable.")
if dead:
    bad(f"CF_ACCESS_AUD_MAP entries with no matching router: {', '.join(dead)}")
if not unmapped and not dead and not misgated and aud_map:
    gated_hosts = len(hosts) - len(open_hosts)
    print(f"  ok    CF_ACCESS_AUD_MAP covers exactly the {gated_hosts} gated tunneled host(s)")

# TWO HOSTS MUST NEVER SHARE AN AUDIENCE (SERV-162).
#
# This is the condition the per-host map exists to prevent, stated in CLAUDE.md:
# every app on the team domain is signed by the same key, so a single static
# audience would let a wiki token open Switchyard. Nothing asserted it — aud_map
# is a host→AUD dict and the cross-check below compared against
# set(aud_map.values()), so pointing two hosts at one tag was green.
by_aud = {}
for host, aud in aud_map.items():
    by_aud.setdefault(aud, []).append(host)
shared_auds = {a: sorted(hs) for a, hs in by_aud.items() if len(hs) > 1}
for aud, sharers in sorted(shared_auds.items()):
    bad(f"CF_ACCESS_AUD_MAP gives one AUD to {len(sharers)} hosts: {', '.join(sharers)}")
    print(f"        aud: {aud}")
    print("        Access audiences are per-application. Two hosts on one tag means an")
    print("        assertion minted for either opens both, which is the single-static-")
    print("        audience failure the per-host map exists to prevent. If sharing is ever")
    print("        genuinely right it belongs in the exemption allowlist with an argument,")
    print("        not in a loosened check.")
if aud_map and not shared_auds:
    print(f"  ok    all {len(aud_map)} mapped AUD(s) are distinct")

# Cross-check against the AUDs the apps carry for their own SSO sign-in. A
# mismatch means one of the two is stale, and the symptom would be "SSO works but
# the page 403s" — a confusing failure worth catching as a config diff instead.
# SERV-139: an OPTIONAL service prefix. Anchored on the literal name this missed
# CHRONICLE_CF_ACCESS_AUD entirely — Chronicle verifies the assertion in-process
# exactly as switchyard and lyceum do, so it is squarely in this check's scope,
# and the agreement read as satisfied on a value it never read.
#
# SERV-162: matched against THAT SERVICE'S OWN HOST rather than against the set
# of all mapped values. "Appears somewhere in the map" is satisfied by a real but
# WRONG audience — precisely the wiki-token-opens-Switchyard case — so the weaker
# form could not catch the thing the map is for. The link is
# router → service → loadBalancer url → container name, which is why the service
# backends are parsed above.
AUD_KEY = re.compile(r"^[A-Z0-9_]*CF_ACCESS_AUD$")   # excludes CF_ACCESS_AUD_MAP

def backend_containers(service_name):
    """Container names behind a traefik service, from its loadBalancer urls."""
    lb = ((router_services.get(service_name) or {}).get("loadBalancer") or {})
    out = set()
    for server in (lb.get("servers") or []):
        m = re.match(r"https?://([^:/]+)", (server or {}).get("url", ""))
        if m:
            out.add(m.group(1))
    return out

# container -> the GATED internal hosts it is served on.
container_hosts = {}
for name, r in internal.items():
    if name in EXEMPT:
        continue
    for h in re.findall(r"Host\(`([^`]+)`\)", r.get("rule", "")):
        for c in backend_containers(r.get("service", "")):
            container_hosts.setdefault(c, set()).add(h.lower())

# A routed container that carries NO audience of its own is a proxy in front of
# something that does — switchyard's tunneled host is routed at
# switchyard-frontend, which serves the SPA and passes /v1 to the backend, and it
# is the BACKEND that verifies the assertion and holds CF_ACCESS_AUD. Lend the
# proxy's host to the dependency that owns the audience, so switchyard's own AUD
# is checked against its own host rather than falling back to the weak form.
#
# The "carries no audience of its own" condition is load-bearing, not incidental:
# switchyard-mcp ALSO depends_on switchyard, and it is a separate Access
# application with its own AUD. Lending its host too would demand that
# switchyard's CF_ACCESS_AUD equal the MCP's — a confident, wrong FAIL. A
# container holding its own audience represents its own application and lends
# nothing.
def has_own_aud(svc):
    return any(AUD_KEY.match(k) and v for k, v in service_env(svc).items())

for proxy in list(container_hosts):
    if proxy not in (compose_doc.get("services") or {}) or has_own_aud(proxy):
        continue
    deps = ((compose_doc.get("services") or {}).get(proxy) or {}).get("depends_on") or {}
    for dep in (deps if isinstance(deps, (list, dict)) else []):
        if has_own_aud(dep):
            container_hosts.setdefault(dep, set()).update(container_hosts[proxy])

# Satlink refuses to boot without CF_ACCESS_AUD and has no Access application in dev
# (SERV-590). Its audience there is this placeholder: Cloudflare's tags are 64 hex
# characters, so no token can ever carry it, and the service refuses everybody. Allowed only
# as this exact value, only with --dev, and only on a container no gated router reaches: a
# routed one falls through to the per-host comparison below and fails it.
NO_APP_AUD = "dev-only-no-access-application"

checked, unresolved, no_app = 0, [], []
for svc_name in (compose_doc.get("services") or {}):
    for key, value in service_env(svc_name).items():
        if not AUD_KEY.match(key) or value is None:
            continue
        aud = value.strip()
        if not aud:
            continue
        own = container_hosts.get(svc_name, set())
        if not own:
            # No gated internal router points at this container. Fall back to the
            # old, weaker question rather than failing: a service may verify an
            # assertion in-process without being served through this edge at all.
            if os.environ.get("DEV_EDGE") == "1" and aud == NO_APP_AUD:
                no_app.append(svc_name)
                continue
            unresolved.append((svc_name, key, aud))
            continue
        for h in sorted(own):
            expected = aud_map.get(h)
            if expected is None:
                continue          # already reported as an unmapped host above
            if aud != expected:
                bad(f"{svc_name} {key} does not match the map entry for {h}")
                print(f"        {svc_name}: {aud}")
                print(f"        map[{h}]: {expected}")
                print("        A value that is real but belongs to ANOTHER host is the failure")
                print("        this compares per-host to catch: it would satisfy \"appears")
                print("        somewhere in the map\" while letting that host's token open this one.")
            else:
                checked += 1

mapped_auds = set(aud_map.values())
for svc_name, key, aud in unresolved:
    if aud not in mapped_auds:
        bad(f"{svc_name} carries {key} which is in no CF_ACCESS_AUD_MAP entry")
if no_app:
    print(f"  ok    {', '.join(sorted(no_app))}: placeholder audience, no Access application, so no token opens it")
if checked:
    print(f"  ok    {checked} service-side AUD(s) match the map entry for their own host")
if unresolved:
    names = ", ".join(sorted(f"{s}.{k}" for s, k, _ in unresolved))
    print(f"  ok    {len(unresolved)} service-side AUD(s) with no gated router checked against the")
    print(f"        map as a whole ({names}) — no internal router names their container")

# The one Access audience the sweep above structurally CANNOT see (SERV-161).
#
# That pattern matches names ENDING in CF_ACCESS_AUD. `CF_ACCESS_MCP_AUD` does
# not, so it was invisible — and widening the pattern is the wrong fix, because
# `[A-Z0-9_]*CF_ACCESS_AUD[A-Z0-9_]*` also swallows CF_ACCESS_AUD_MAP and would
# compare the guard's whole map string against itself. It is named here instead.
#
# It is also a DIFFERENT question from the sweep. Everything above asks whether
# an audience is registered for a host — a routing fact. This asks whether the
# API server will ACCEPT an assertion minted for the MCP application when
# switchyard-mcp forwards it to POST /v1/auth/sso/cloudflare, which is an
# application-level trust decision one hop past anything the edge inspects.
#
# Why it earns a check of its own rather than a line in a runbook: it is the only
# Access misconfiguration in this estate that fails SILENTLY AND GREEN. Every
# other one is loud — an unmapped host is refused by the guard, a router missing
# cf-access-jwt fails above, an unset MCP_CF_ACCESS_AUD crash-loops the
# container. When this one was wrong (SERV-99, fixed in #184) Access
# authenticated the user, the guard passed the request, switchyard-mcp verified
# the assertion against its own AUD, the container was healthy, this script
# passed both halves and assert-healthy reported 19/0 — and every remote tool
# call failed. The only evidence anywhere was a 401 in switchyard's request log.
#
# Gated on switchyard-mcp being IN the compose file, not on the variable being
# present: deploying that container is what makes the exchange necessary, so
# absence is a failure exactly when the container exists, and this stays quiet
# for anyone who has not deployed it. Config-only — both values are tracked, so
# no live probe can tell you anything this cannot.
MCP_SVC, API_SVC = "switchyard-mcp", "switchyard"
if MCP_SVC in (compose_doc.get("services") or {}):
    mcp_env, api_env = service_env(MCP_SVC), service_env(API_SVC)
    mcp_raw = mcp_env.get("MCP_CF_ACCESS_AUD", _ABSENT)
    api_raw = api_env.get("CF_ACCESS_MCP_AUD", _ABSENT)
    mcp_side = "" if mcp_raw in (_ABSENT, None) else mcp_raw.strip()
    api_side = "" if api_raw in (_ABSENT, None) else api_raw.strip()
    # Declared but sourced from the env file: this script reads RAW compose, so
    # the value genuinely is not here to compare. Say that, rather than failing a
    # legitimate wiring or — worse — printing "carries no CF_ACCESS_MCP_AUD" at
    # someone whose variable is present and correct.
    if mcp_raw is None or api_raw is None:
        print(f"  NOTE  the {MCP_SVC}/{API_SVC} Access audience pair is passed through from")
        print("        the env file, so its value is not in the tracked compose and cannot")
        print("        be cross-checked here. Confirm the two match by hand on a rotation.")
    elif not api_side:
        bad(f"{MCP_SVC} is deployed but {API_SVC} carries no CF_ACCESS_MCP_AUD")
        print(f"        The SSO exchange accepts only CF_ACCESS_AUD without it, and the MCP")
        print(f"        forwards assertions carrying the MCP application's audience — so every")
        print(f"        remote tool call 401s on POST /v1/auth/sso/cloudflare while every other")
        print(f"        check here passes. Set it on {API_SVC} to {MCP_SVC}'s MCP_CF_ACCESS_AUD.")
    elif not mcp_side:
        bad(f"{MCP_SVC} carries no MCP_CF_ACCESS_AUD to check {API_SVC}'s CF_ACCESS_MCP_AUD against")
    elif api_side != mcp_side:
        # Printed IN FULL, both sides. These are 64-hex-character tags, so a
        # prefix would render a tail difference as two identical strings — a
        # self-contradicting FAIL line, on the one check whose entire purpose is
        # to leave evidence where the original bug left none. They are public
        # identifiers tracked in git, so there is nothing to withhold.
        bad(f"{API_SVC} CF_ACCESS_MCP_AUD does not match {MCP_SVC} MCP_CF_ACCESS_AUD")
        print(f"        {API_SVC}: {api_side}")
        print(f"        {MCP_SVC}: {mcp_side}")
        first_diff = next(
            (i for i, (a, b) in enumerate(zip(api_side, mcp_side)) if a != b),
            min(len(api_side), len(mcp_side)),
        )
        print(f"        first differ at offset {first_diff}")
        print("        These name the same Access application and must be byte-identical.")
        print("        A mismatch fails exactly like the missing variable: silently, at the")
        print("        SSO exchange, with nothing else red.")
    else:
        print(f"  ok    {API_SVC} accepts {MCP_SVC}'s Access audience (CF_ACCESS_MCP_AUD)")

# THE ESTATE MCP GATEWAY'S AUDIENCE: EVERY READER AGREES, AND IT IS NEVER A WEB
# AUDIENCE (SERV-266; criterion 5 of SERV-257's plan).
#
# The gateway (ruling 4) verifies a caller's assertion against its OWN Access
# application and forwards it unchanged to each backend MCP, which exchanges it
# at its own API. So one audience is read in several places: switchyard-mcp
# and switchyard (CF_ACCESS_GATEWAY_AUD), chronicle-mcp and chronicle
# (CHRONICLE_CF_ACCESS_GATEWAY_AUD), and every service that joins later. They
# are found by the one suffix the convention gives them, `CF_ACCESS_GATEWAY_AUD`,
# which deliberately does NOT end in CF_ACCESS_AUD: the per-host sweep above
# would compare a reader's gateway tag against the reader's OWN host and fail it
# confidently and wrongly, the reason the SERV-161 pair is named rather than swept.
#
# This is the SERV-161 failure again, multiplied: a reader that disagrees fails
# silently and green -- the gateway's sessions 401 at one backend's exchange
# while every other check here passes. So, config-only, like that block:
#   a. every literal value is the same tag. A reader left blank beside one that
#      is set is a disagreement too: the set one forwards what the blank one
#      refuses.
#   b. the tag is a CF_ACCESS_AUD_MAP entry: an audience no gated host on this
#      edge issues is a typo, or the gateway's Access app is not mapped.
#   c. it is never a reader's own web or MCP audience -- not in any other
#      *CF_ACCESS*AUD variable of that service, and not the map entry of any host
#      that service is served on. MCP-only means it is in no web list; Chronicle
#      also refuses that at boot, and this says so before the deploy.
# No service reading it is today's state, and prints nothing.
#
# THE GATEWAY ITSELF IS NOT A READER, and must not name its own audience with
# this suffix. It verifies callers against its OWN Access application, so that
# tag is its own audience: name it like every other service's own (a name ending
# in CF_ACCESS_AUD), which check 4's per-host sweep then compares against the
# gateway's own host. Named with this suffix, (c) would fail it, correctly by
# the rule and wrongly in intent (SERV-268, take note).
GATEWAY_KEY = re.compile(r"^[A-Z0-9_]*CF_ACCESS_GATEWAY_AUD$")
OWN_AUD_KEY = re.compile(r"^[A-Z0-9_]*CF_ACCESS_[A-Z0-9_]*AUD$")   # web, MCP, ... -- never _MAP
gw_readers = []
for _svc in (compose_doc.get("services") or {}):
    for _k, _v in service_env(_svc).items():
        if GATEWAY_KEY.match(_k):
            gw_readers.append((_svc, _k, _v))
if gw_readers:
    unseen = [(s, k) for s, k, v in gw_readers if v is None or "$" in v]
    seen = [(s, k, v.strip()) for s, k, v in gw_readers if v is not None and "$" not in v]
    if unseen:
        # Passed through from the env file, or interpolated: the value is not in
        # the tracked file, so it cannot be compared here. Say so rather than
        # pass it as agreeing.
        print(f"  NOTE  gateway audience reader(s) whose value is not in the tracked compose: "
              f"{', '.join(f'{s}.{k}' for s, k in unseen)}")
        print("        They cannot be cross-checked here. Confirm they match the others by hand.")
    values = sorted({v for _, _, v in seen})
    if len(values) > 1:
        bad("the services reading the gateway audience disagree about it")
        # In full, for the reason the SERV-161 block gives: public identifiers
        # tracked in git, and a prefix would hide a tail difference.
        for s, k, v in seen:
            print(f"        {s}.{k}: {v or '(blank: gateway audience off here)'}")
        print("        Every reader must carry the same tag, or none may. A reader that refuses")
        print("        what another forwards fails every gateway session at its exchange,")
        print("        silently, with nothing else here red.")
    elif values == [""]:
        # Only the tracked readers are known to be off. A passthrough beside them
        # may be set, which would be the blank-beside-set disagreement of (a),
        # so the NOTE above is the whole of what can be said about it.
        scope = "every reader" if not unseen else "every reader whose value is tracked"
        print(f"  ok    the gateway audience is declared but off on {scope} ({len(seen)})")
    elif values:
        gw = values[0]
        gw_ok = True
        if gw not in set(aud_map.values()):
            gw_ok = False
            bad("the gateway audience is in no CF_ACCESS_AUD_MAP entry")
            print(f"        readers: {', '.join(f'{s}.{k}' for s, k, _ in seen)}")
            print("        The gateway's own Access application must be a mapped gated host; an")
            print("        audience nothing on this edge issues is a typo or a missing map entry.")
        for s in sorted({s for s, _, _ in seen}):
            own_keys = sorted(k for k, v in service_env(s).items()
                              if OWN_AUD_KEY.match(k) and not GATEWAY_KEY.match(k)
                              and v is not None and gw in [a.strip() for a in v.split(",")])
            own_hosts = sorted(h for h in container_hosts.get(s, set()) if aud_map.get(h) == gw)
            if own_keys or own_hosts:
                gw_ok = False
                bad(f"{s} reads the gateway audience as one of its own web/MCP audiences")
                for k in own_keys:
                    print(f"        also in {s}.{k}")
                for h in own_hosts:
                    print(f"        also the map entry for {h}, a host {s} is served on")
                print("        The gateway's tag is an MCP-only audience. In a web list it would be")
                print("        handed a browser's session (Chronicle refuses to boot on it); as the")
                print("        service's own tag it means two Access applications share one audience.")
        if gw_ok:
            print(f"  ok    {len(seen)} reader(s) agree on the gateway audience; it is mapped and is")
            print("        no reader's own web/MCP audience (SERV-266)")

# THE GATEWAY'S BACKENDS MUST ACCEPT ITS AUDIENCE (SERV-268), and the gateway's own
# audience is the one they accept.
#
# The block above checks the readers AMONG THEMSELVES. It cannot see the readers that are
# missing, and that is the failure that matters: heitan forwards each caller's assertion to a
# backend MCP, the backend exchanges it, and a backend that does not accept heitan's audience
# answers 401 to every forwarded call while Access, the guard, heitan's /healthz and every
# other check here stay green. It is the SERV-161 failure a third time, so it gets the same
# treatment: gated on heitan being IN the compose file and a backend URL being set, and
# config-only.
#
# Which services must read the audience for a backend is a fact about that backend (its MCP
# container AND the API the MCP exchanges at), so it is a table here. A backend heitan is
# configured for that is not in the table FAILS: adding one (Chronicle with SERV-231;
# Commonplace was COOK-52, Sextant SERV-412) means adding its readers here, in the same change.
#
# While heitan's own audience is still a __PLACEHOLDER__ it is not serving anything, so a
# missing reader is a NOTE, not a FAIL. With a real audience it is a FAIL.
GW_SVC = "heitan"
GW_OWN_KEY = "HEITAN_CF_ACCESS_AUD"
GW_READERS = {"SWITCHYARD": ("switchyard-mcp", "switchyard"), "COMMONPLACE": ("cook_book",), "SEXTANT": ("sextant",)}
PLACEHOLDER = re.compile(r"^__[A-Z0-9_]+__$")
if GW_SVC in (compose_doc.get("services") or {}):
    gw_env = service_env(GW_SVC)
    gw_own = (gw_env.get(GW_OWN_KEY) or "").strip()
    if not gw_own:
        bad(f"{GW_SVC} is deployed but carries no literal {GW_OWN_KEY}")
        print("        It refuses to boot without its own audience; a value passed through from")
        print("        the env file cannot be cross-checked here.")
    else:
        wired = 0
        for key, value in sorted(gw_env.items()):
            m = re.fullmatch(r"HEITAN_BACKEND_([A-Z0-9]+)_URL", key)
            if not m or not (value or "").strip():
                continue
            backend = m.group(1)
            readers = GW_READERS.get(backend)
            if readers is None:
                bad(f"{GW_SVC} is configured for backend {backend.lower()} ({key}), which this script has no readers for")
                print("        Add the services that must accept the gateway audience for it to GW_READERS in")
                print("        this script, in the same change that adds the URL.")
                continue
            for r in readers:
                rvals = {k: (v or "").strip() for k, v in service_env(r).items() if GATEWAY_KEY.match(k)}
                if not any(rvals.values()):
                    msg = (f"{GW_SVC} forwards to {backend.lower()} but {r} carries no "
                           f"{'/'.join(sorted(rvals)) or 'CF_ACCESS_GATEWAY_AUD'}: its sessions 401 at that exchange")
                    if PLACEHOLDER.match(gw_own):
                        print(f"  NOTE  {msg}")
                        print(f"        Expected while {GW_OWN_KEY} is a placeholder: nothing is served yet.")
                    else:
                        bad(msg)
                        print("        Every call heitan forwards fails, silently, with every other check green.")
                        print(f"        Set the gateway audience on {r} to {GW_OWN_KEY} ({gw_own}).")
                    continue
                for k, v in sorted(rvals.items()):
                    if v and v != gw_own and not PLACEHOLDER.match(gw_own):
                        bad(f"{r} {k} is not {GW_SVC}'s own audience ({GW_OWN_KEY})")
                        print(f"        {r}: {v}")
                        print(f"        {GW_SVC}: {gw_own}")
                        print("        A reader that accepts a different tag than the gateway presents refuses every")
                        print("        forwarded session.")
                    elif v and not PLACEHOLDER.match(gw_own):
                        wired += 1
        if wired:
            print(f"  ok    {wired} backend reader(s) accept {GW_SVC}'s own audience")

# PLACEHOLDER AUDIENCES (SERV-268, the SATL-58 / GENZO-8 shape).
#
# A service can land in the compose file before its Access application exists, with an
# audience written `__<SVC>_ACCESS_AUD__` in both places it is read (the service's own
# variable and the host's CF_ACCESS_AUD_MAP entry). The checks above are satisfied by it:
# it is the same string twice and distinct from every other. So it must be named, and a
# deploy must not be able to mistake it for a tag.
#   --config-only  PEND: the config is sound and a PR can be reviewed, but it is not deployable.
#   live (deploy)  FAIL: a placeholder can never match an Access application, so the edge probe
#                  below could not pass either, and the loud reason belongs here.
# It cannot open anything: the guard and the service compare an Access JWT's `aud` with the
# string, and no JWT carries it. The deploy is gated shut, never open.
ph = []
for _h, _a in sorted(aud_map.items()):
    if PLACEHOLDER.match(_a):
        ph.append(f"CF_ACCESS_AUD_MAP[{_h}]")
for _svc in (compose_doc.get("services") or {}):
    for _k, _v in sorted(service_env(_svc).items()):
        if _v and OWN_AUD_KEY.match(_k) and any(PLACEHOLDER.match(a.strip()) for a in _v.split(",")):
            ph.append(f"{_svc}.{_k}")
if ph:
    if os.environ.get("CONFIG_ONLY") == "1":
        print(f"  PEND  placeholder audience(s), NOT DEPLOYABLE as they are: {', '.join(ph)}")
        print("        Create the Access application, then replace each with its AUD tag in one")
        print("        commit (docs/zerogravity-edge.md section 5). A deploy (without --config-only)")
        print("        FAILS while any remains.")
    else:
        bad(f"placeholder audience(s) in a deploy: {', '.join(ph)}")
        print("        A __PLACEHOLDER__ is not an Access audience tag. The service would refuse every")
        print("        request (gated shut, not open), but the Access application it stands for does")
        print("        not exist, so nothing can work. Replace each with the application's AUD tag.")

# The address Traefik binds `internal` to must be an address Traefik holds.
static = yaml.safe_load(open(static_file)) or {}
addr = ((static.get("entryPoints") or {}).get("internal") or {}).get("address", "")
ip = addr.rsplit(":", 1)[0] if ":" in addr else ""
traefik_service, edge_net = os.environ["TRAEFIK_SERVICE"], os.environ["EDGE_NET"]
traefik_nets = ((compose_doc.get("services") or {}).get(traefik_service) or {}).get("networks") or {}
declared = ""
if isinstance(traefik_nets, dict):
    declared = ((traefik_nets.get(edge_net) or {}) or {}).get("ipv4_address", "")
if not declared:
    bad(f"compose gives {traefik_service} no ipv4_address on {edge_net}")
    print("        The entrypoint binds one fixed address; with no fixed address to bind,")
    print("        Traefik either fails to start or listens somewhere nobody meant it to.")
elif ip and ip != declared:
    bad(f"the static config binds internal to {ip} but compose gives {traefik_service} {declared} on {edge_net}")
    print("        Traefik would bind an address it does not hold and every tunneled app goes dark.")
elif ip:
    print(f"  ok    internal entrypoint {addr} matches {traefik_service}'s address on {edge_net}")

# Emit the probe targets for the live half. Written before the exit below, so a
# failing config check still produces the list the live probes need — a config
# error and a live bypass are separate findings and the run should report both.
with open(os.environ["PROBE_OUT"], "w") as fh:
    fh.write(f"addr {addr}\n")
    if pending:
        fh.write("pending 1\n")
    if team_domain:
        fh.write(f"team {team_domain}\n")
    for h in sorted(set(hosts) - open_hosts):
        fh.write(f"host {h}\n")
        if h in mixed:
            fh.write(f"gpath {h} {mixed[h]}\n")
        if h in aud_map:
            fh.write(f"aud {h} {aud_map[h]}\n")
    for name in sorted(EXEMPT):
        r = internal.get(name)
        if not r:
            continue
        rule = (r.get("rule") or "").strip()
        eh = re.findall(r"Host\(`([^`]+)`\)", rule)
        ep = re.findall(r"Path\(`([^`]+)`\)", rule)
        # PathPrefix, added for trestle-media (SERV-206) — the first exemption
        # whose rule is narrower than a whole host but broader than one exact
        # Path: Host + an OR of PathPrefix and Path. `PathPrefix(\`/\`)` is
        # REFUSED outright, not filtered: it matches everything, i.e. it is the
        # whole-host shape wearing a PathPrefix() spelling, and silently dropping
        # it would let `Host(x) && (PathPrefix(/) || Path(/healthz))` classify as
        # one exact Path — bounded on paper, open in fact.
        epfx = re.findall(r"PathPrefix\(`([^`]*)`\)", rule)
        if any(p in ("", "/") for p in epfx):
            bad(f"{name} is exempt with PathPrefix(`/`) — that is the whole host; spell it as a bare Host() rule or bound the prefix")
            continue
        if len(eh) == 1 and len(ep) == 1 and not epfx:
            fh.write(f"exempt {eh[0].lower()} {ep[0]}\n")
        elif len(eh) == 1 and len(epfx) == 1 and len(ep) <= 1:
            # Host + (PathPrefix(...) || Path(...)), trestle-media's shape.
            # Traefik applies a router's middlewares to whatever matches its
            # rule as a whole — there is no way to apply them to only one branch
            # of an OR — so a guard-bypass probe against EITHER branch proves it
            # for both. Probed against both anyway, one line each, so the live
            # check exercises the exact paths the rule names rather than
            # relying on that argument at run time.
            fh.write(f"exempt {eh[0].lower()} {epfx[0]}\n")
            for p in ep:
                fh.write(f"exempt {eh[0].lower()} {p}\n")
        elif len(eh) == 1 and not ep and not epfx and re.fullmatch(r"Host\(`[^`]+`\)", rule):
            # A whole-host exemption: the rule is exactly one bare Host() and
            # nothing else. Probed with the assertion INVERTED — the host must
            # serve a sessionless request, guard uninvolved — because for a
            # public-by-design host (placard, IDEA-22) "refuses without a
            # session" is the broken state, not the safe one.
            #
            # NOT what a path-restricted host like trestle-media wants: `/` does
            # not match ITS rule at all, so the honest answer there is Traefik's
            # 404 for an unrouted path, not a 200 — which is exactly why that
            # entry is handled by the branch above instead of this one, and never
            # reaches this "serves openly" assertion.
            fh.write(f"exempt-host {eh[0].lower()}\n")
        else:
            # Anything else — multiple hosts, more than one Path/PathPrefix, an
            # OR of two Hosts — is broader than any exemption shape above and
            # cannot be probed, so it would sit here unverified. Refuse it.
            bad(f"{name} is exempt but its rule is neither one Host + one exact Path, one Host + (PathPrefix || Path), nor one bare Host; too broad to verify")

sys.exit(1 if fail else 0)
PY

if [ "$CONFIG_ONLY" -eq 1 ]; then
  echo
  echo "  NOTE  --config-only: the live probe did NOT run. A config that reads"
  echo "        correctly while the origin serves 200 is the failure this exists"
  echo "        to catch, so run without the flag on the box before believing it."
  echo "        Whether a Cloudflare Access application covers each host is not in"
  echo "        any file here and is only ever asked live (SERV-171)."
  echo
  if [ "$FAIL" -eq 0 ]; then
    if grep -q '^pending 1$' "$PROBES" 2>/dev/null; then
      echo "Config checks passed — but the AUD map is empty, so this edge cannot serve."
      echo "Nothing here is wrong; it is unfinished. See the PEND line above."
    else
      echo "Config checks passed."
    fi
    exit 0
  fi
  echo "Config checks FAILED."; exit 1
fi

# --- Live probes -------------------------------------------------------------
for dep in docker curl; do
  command -v "$dep" >/dev/null 2>&1 || { err "ERROR: required dependency '$dep' not found in PATH"; exit 2; }
done

ADDR="$(awk '$1=="addr"{print $2}' "$PROBES")"
mapfile -t HOSTS < <(awk '$1=="host"{print $2}' "$PROBES")
mapfile -t EXEMPTS < <(awk '$1=="exempt"{print $2, $3}' "$PROBES")
declare -A GPATH=()
while read -r _ gp_host gp_path; do GPATH["$gp_host"]="$gp_path"; done < <(awk '$1=="gpath"' "$PROBES")
mapfile -t EXEMPT_HOSTS < <(awk '$1=="exempt-host"{print $2}' "$PROBES")
if [ -z "$ADDR" ] || [ "${#HOSTS[@]}" -eq 0 ]; then
  err "ERROR: could not derive the internal entrypoint address or its hosts from the config"
  exit 2
fi

# Probed from the HOST, not from a container. The internal entrypoint is not
# published, and is reachable from the host regardless: on Linux the host routes
# to container addresses directly. That is the wider of the two angles and the one
# SERV-107's review flagged as still open.
#
# 5. The guard itself.
echo
GUARD_IP="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' "$GUARD_CONTAINER" 2>/dev/null | awk '{print $1}')"
if [ -z "$GUARD_IP" ]; then
  echo "  FAIL  container '$GUARD_CONTAINER' is not running — nothing is validating the assertion"
  FAIL=1
else
  HEALTH="$(curl -sS --max-time 5 "http://$GUARD_IP:4020/healthz" 2>/dev/null || true)"
  case "$HEALTH" in
    "")            echo "  FAIL  $GUARD_CONTAINER is not answering /healthz"; FAIL=1 ;;
    mode=enforce*) echo "  ok    guard healthy and enforcing — $HEALTH" ;;
    mode=audit*)   echo "  FAIL  guard is in AUDIT mode: it logs rejections and allows them through"
                   echo "        $HEALTH"
                   echo "        Audit is a cutover aid, not a steady state. Unset CF_ACCESS_GUARD_MODE."
                   FAIL=1 ;;
    *)             echo "  FAIL  unexpected /healthz response: $HEALTH"; FAIL=1 ;;
  esac
fi

probe() {
  # Prints the status code, or `000` when curl could not connect at all — which must
  # never be read as a pass. "Could not connect" and "was rejected" are different
  # properties, and conflating them is how SERV-107 came to look like it closed this
  # ticket.
  #
  # `|| true` rather than `|| echo`: on a connection failure curl writes `000` AND
  # exits non-zero, so an `echo` on the right-hand side appends a SECOND line to a
  # value the caller compares as one string.
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H "Host: $1" "http://$ADDR${2:-/}" 2>/dev/null || true)"
  printf '%s\n' "${code:-000}"
}

# 6. The exploit, verbatim, per tunneled host. A MIXED host (COOK-41) is public on `/`
# by design, so its spoof is aimed at its gated path instead.
echo
for host in "${HOSTS[@]}"; do
  gpath="${GPATH[$host]:-}"
  code="$(probe "$host" "${gpath:-/}")"
  if [ "$code" = "403" ]; then
    echo "  ok    spoofed Host: $host${gpath} -> 403"
  else
    echo "  FAIL  spoofed Host: $host${gpath} -> $code (expected 403)"
    case "$code" in
      200) echo "        The origin served this host to an unauthenticated request. This is SERV-106." ;;
      000) echo "        Could not connect to $ADDR at all. That is not a pass: this asserts the"
           echo "        origin REJECTS the request, and an unreachable edge proves nothing about"
           echo "        what it does when reached. Check that traefik is up and bound correctly." ;;
    esac
    FAIL=1
  fi
done

# The exemptions, asserted in BOTH directions. The guard stamps X-Cf-Access-Guard
# on every response it produces, so its absence is proof the request never reached
# it — which is exactly what an exemption should look like from outside. The `/`
# probe above already covers the other direction: the same host, any other path, is
# still denied. Together they say the hole is real AND that it is only this wide.
guard_verdict() {
  local out
  out="$(curl -s -D- -o /dev/null --max-time 5 -H "Host: $1" "http://$ADDR$2" 2>/dev/null | tr -d '\r')" || true
  # A connection failure must not read as "the guard was bypassed".
  if ! grep -qi '^HTTP/' <<<"$out"; then printf 'unreachable\n'; return; fi
  printf '%s' "$out" | awk 'tolower($1)=="x-cf-access-guard:"{print $2; f=1} END{if(!f) print "none"}'
}

for entry in "${EXEMPTS[@]}"; do
  # shellcheck disable=SC2086
  set -- $entry
  verdict="$(guard_verdict "$1" "$2")"
  case "$verdict" in
    none) echo "  ok    exempt $1$2 bypasses the guard, as intended" ;;
    unreachable)
      echo "  FAIL  exempt $1$2 is unreachable — the exemption cannot be verified"; FAIL=1 ;;
    *)
      echo "  FAIL  exempt $1$2 was handled by the guard ($verdict) — the exemption is not in effect"
      echo "        If this is the GitHub webhook, external-ref updates and PR-merge"
      echo "        auto-close are silently failing right now (SERV-45)."
      FAIL=1 ;;
  esac
done

# 6b. Whole-host exemptions, asserted INVERTED. These hosts are public by
# design, so "refuses a sessionless request" is the broken state: for placard a
# gate means any sessionless viewer fetching a placard-hosted mark (a launcher
# tile pointed at the mirror, a service badge) gets login HTML where an image
# belongs, and the surface silently falls back to initials (IDEA-22). The
# assertion is therefore that the host SERVES (200) and that the guard never
# touched the request — the spoofed-Host loop above deliberately skips these
# hosts.
for host in "${EXEMPT_HOSTS[@]}"; do
  code="$(probe "$host")"
  verdict="$(guard_verdict "$host" "/")"
  if [ "$verdict" = "none" ] && [ "$code" = "200" ]; then
    echo "  ok    exempt host $host serves openly (200, guard uninvolved)"
  elif [ "$verdict" = "unreachable" ] || [ "$code" = "000" ]; then
    echo "  FAIL  exempt host $host is unreachable — openness cannot be verified"; FAIL=1
  elif [ "$verdict" != "none" ]; then
    echo "  FAIL  exempt host $host was handled by the guard ($verdict) — the whole-host exemption is not in effect"
    echo "        If this is placard, its front page and every placard-hosted mark are"
    echo "        silently serving login HTML right now (IDEA-22)."
    FAIL=1
  else
    echo "  FAIL  exempt host $host answered $code to a sessionless request (expected 200)"
    echo "        The route bypasses the guard but the service behind it is not serving."
    FAIL=1
  fi
done

# 7. A host nobody routed. Not a 403 necessarily — Traefik has no catch-all on
# this entrypoint, so 404 is the honest answer — but never a 200.
code="$(probe "definitely-not-a-real-host.zerogravity.industries")"
if [ "$code" = "200" ]; then
  echo "  FAIL  an unrouted Host returned 200"
  FAIL=1
else
  echo "  ok    unrouted Host -> $code"
fi

# 8. The bind is a bind. Every check above aims at the address the entrypoint is
# CONFIGURED to hold, so all of them keep passing if someone reverts the address to
# `:9080` — which listens on every interface the container has, including the app
# network shared with ~30 other containers. That was the SERV-107 finding, and this
# is the only thing here that would notice it coming back.
#
# The port must come from the configured address, not be assumed: an entrypoint moved
# to another port would otherwise be probed on a port nothing listens on, and pass.
#
# "Could not connect" is the PASS here, which everywhere else in this script it is
# not — so the control matters. It is inherent rather than added: the probes a few
# lines above just reached $ADDR with the same curl, in the same run, and got a 403.
# A curl that could not connect to anything would have failed those first.
#
# Reads the container by $TRAEFIK_SERVICE, which is the compose service key used for
# the config checks above. That works because both edges pin `container_name` to the
# same string; if one ever stops doing so, this needs the container name separately.
echo
ADDR_IP="${ADDR%:*}"
ADDR_PORT="${ADDR##*:}"
OTHER_IPS="$(docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}={{$v.IPAddress}}{{"\n"}}{{end}}' \
  "$TRAEFIK_SERVICE" 2>/dev/null | awk -F= -v skip="$ADDR_IP" '$2 != "" && $2 != skip {print $1"="$2}')"
if [ -z "$OTHER_IPS" ]; then
  # Not a failure: a Traefik on exactly one network has no other address to leak on.
  echo "  ok    $TRAEFIK_SERVICE holds no address other than $ADDR_IP"
else
  while IFS='=' read -r net ip; do
    [ -z "$ip" ] && continue
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 4 \
      -H "Host: ${HOSTS[0]}" "http://$ip:$ADDR_PORT/" 2>/dev/null || true)"
    if [ "${code:-000}" = "000" ]; then
      echo "  ok    nothing listens on $ip:$ADDR_PORT ($net) — the single-address bind holds"
    else
      echo "  FAIL  $ip:$ADDR_PORT ($net) ANSWERED ($code) — the entrypoint is not bound to one address"
      echo "        Every other probe in this script aims at $ADDR and would still pass."
      echo "        Check the entrypoint address in the static config: ':PORT' means every"
      echo "        interface, which on a shared network means every neighbour (SERV-107)."
      FAIL=1
    fi
  done <<EOF
$OTHER_IPS
EOF
fi

# 9. The EDGE, which nothing above has looked at (SERV-171). Every probe so far went
# straight to Traefik and asked whether the ORIGIN refuses; none crossed Cloudflare, so
# none could notice that a host has no Access application at all. This one goes the
# public way, unauthenticated, and asks what Cloudflare itself does with the request.
#
# A gated host answers with a 302 to the team's login for that host, and the redirect
# carries the application's audience as `kid=` — the same tag the guard holds in
# CF_ACCESS_AUD_MAP, so it is compared, which also catches a map entry that names a
# stale or wrong application. A host with no application is not redirected: the request
# rides the tunnel to the origin and the GUARD answers, which is recognisable because
# it stamps X-Cf-Access-Guard on everything it produces. Catenary looked exactly like
# that for the length of the window SERV-171 was filed about.
#
# `Accept: text/html` is load-bearing. mcp.<domain> has Managed OAuth on (SERV-100), and
# for a client that does not ask for HTML Access answers 401 with a Bearer challenge
# instead of redirecting — measured, 2026-09-28. Asking as a browser gets the redirect
# from every gated host, the mcp one included, so one probe shape covers them all.
#
# "Could not connect" is a FAIL here as everywhere else in this script: an unreachable
# edge proves nothing about what it does when reached. The cost is that this gate now
# depends on the runner reaching Cloudflare, which is the same edge the estate is
# served through.
ORIGIN_FAIL=$FAIL
EDGE_FAIL=0
TEAM="$(awk '$1=="team"{print $2}' "$PROBES")"
declare -A WANT_AUD=()
while read -r _ aud_host aud_value; do
  WANT_AUD["$aud_host"]="$aud_value"
done < <(awk '$1=="aud"' "$PROBES")
LOGIN_RE='^https://([^/]+)/cdn-cgi/access/login/([^/?]+)\?(.*)$'

echo
if [ -z "$TEAM" ]; then
  echo "  FAIL  edge: no team domain to check the Access redirect against (reported above)"
  EDGE_FAIL=1
else
  for host in "${HOSTS[@]}"; do
    # A mixed host's `/healthz` is public, so its edge probe asks for the gated path.
    epath="${GPATH[$host]:-/healthz}"
    head="$(curl -s -D- -o /dev/null --max-time 10 -H 'Accept: text/html' "https://$host$epath" 2>/dev/null | tr -d '\r' || true)"
    # Here-strings, not pipes: a reader that stops early (grep -q, awk's exit) can kill a
    # printf still writing, and under pipefail that SIGPIPE ends the script with 141, a red
    # gate on a sound edge. Seen on a loaded box (SERV-584).
    if ! grep -qi '^HTTP/' <<<"$head"; then
      echo "  FAIL  edge: could not reach https://$host$epath"
      echo "        That is not a pass: this asks what Cloudflare does with an unauthenticated"
      echo "        request, and an unreachable edge proves nothing about it."
      EDGE_FAIL=1
      continue
    fi
    code="$(awk 'NR==1{print $2; exit}' <<<"$head")"
    loc="$(awk 'tolower($1)=="location:"{print $2; exit}' <<<"$head")"
    guard="$(awk 'tolower($1)=="x-cf-access-guard:"{print $2; exit}' <<<"$head")"

    if [ -n "$loc" ]; then
      # Printed without its query: the `meta=` parameter is a signed token and is noise.
      if ! [[ "$loc" =~ $LOGIN_RE ]] || [ "${BASH_REMATCH[1]}" != "$TEAM" ]; then
        echo "  FAIL  edge: $host redirects to ${loc%%\?*}, not to the $TEAM login"
        echo "        Whatever answered is not this team's Access application."
        EDGE_FAIL=1
        continue
      fi
      login_host="${BASH_REMATCH[2]}"
      kid="$(tr '&' '\n' <<<"${BASH_REMATCH[3]}" | awk '!f && sub(/^kid=/, "") { print; f = 1 }')"
      want="${WANT_AUD[$host]:-}"
      if [ "$login_host" != "$host" ]; then
        echo "  FAIL  edge: $host is sent to the Access login for $login_host, not for itself"
        EDGE_FAIL=1
      elif [ -n "$want" ] && [ "$kid" != "$want" ]; then
        echo "  FAIL  edge: $host is behind an Access application whose audience is not the mapped one"
        echo "        live:                ${kid:-<none in the redirect>}"
        echo "        CF_ACCESS_AUD_MAP:   $want"
        echo "        The guard verifies assertions against the mapped tag, so every login that"
        echo "        succeeds at Cloudflare is refused at the origin. One of the two is stale."
        EDGE_FAIL=1
      else
        echo "  ok    edge: $host is gated by Access (login redirect, audience matches the map)"
      fi
    elif [ -n "$guard" ]; then
      echo "  FAIL  edge: $host has no Cloudflare Access application — the ORIGIN guard answered ($code, $guard)"
      echo "        A request through Cloudflare should be redirected to $TEAM to log in."
      echo "        This one went straight through the tunnel and was stopped only by the"
      echo "        origin guard (SERV-106): one layer of defence where there should be two,"
      echo "        and no way to obtain an assertion for this host, so the guard will 403"
      echo "        legitimate callers for ever. Check the hostname on the Access application"
      echo "        for a typo (SERV-171)."
      EDGE_FAIL=1
    elif [ -n "${GPATH[$host]:-}" ] && { [ "$code" = "200" ] || [ "$code" = "404" ]; }; then
      echo "  FAIL  edge: $host$epath answered $code instead of the Access 302 — the gated path is not gated"
      echo "        200 is the public router (the SPA) serving it; 404 is Traefik with no router"
      echo "        for it. Either way no login is demanded: check the gated router's priority"
      echo "        and that the Access application's destination is exactly $epath."
      EDGE_FAIL=1
    else
      echo "  FAIL  edge: $host answered $code, which is neither an Access login redirect nor"
      echo "        the origin guard — the edge is not gating it and something else is serving"
      EDGE_FAIL=1
    fi
  done
fi
[ "$EDGE_FAIL" -eq 0 ] || FAIL=1

echo
if [ "$FAIL" -eq 0 ]; then
  echo "The origin authenticates: every tunneled host rejects a request with no valid"
  echo "Cloudflare Access assertion, and the guard is healthy and enforcing."
  echo "The edge gates: every one of those hosts sits behind a Cloudflare Access"
  echo "application whose audience is the one in CF_ACCESS_AUD_MAP, so a browser is"
  echo "sent to log in and can obtain an assertion."
  exit 0
fi
echo "FAILED — see above."
if [ "$ORIGIN_FAIL" -eq 0 ]; then
  echo "  origin: authenticating — every tunneled host rejects an unauthenticated request."
else
  echo "  origin: NOT (or not fully) authenticating requests."
fi
if [ "$EDGE_FAIL" -eq 0 ]; then
  echo "  edge:   gated — every host is behind an Access application with the mapped audience."
else
  echo "  edge:   NOT confirmed gated — a host above has no Access application, the wrong"
  echo "          audience, or could not be reached."
fi
exit 1
