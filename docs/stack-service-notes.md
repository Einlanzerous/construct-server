# Stack service notes

Detail moved out of the root `CLAUDE.md` (SERV-317). The root file keeps the rule;
this file keeps the rationale and per-service specifics.

## `postgres-paquebot` and Paquebot

(PAQ-18). Paquebot (port 4033) keeps a copy of its owner's mail and calendar, so it has its
own cluster rather than a database on the shared one: its own admin role
(`paquebot_admin`), no published port, and only `paquebot` beside it on the internal,
gateway-isolated `paquebot_db_net`. `db/init-paquebot-db.sh` provisions it on first init
only; rotation order is in that script's header. The backup is described under "Tables
dumped without their rows" in `docs/backups.md`.

Paquebot has one public route (PAQ-30): `paquebot.zerogravity.industries`, through the tunnel
and Traefik's `internal` entrypoint, behind the reusable `Self-Only` Access policy and
`cf-access-jwt`. Purser made the Access application, tunnel route and DNS record, and refuses
to open the host to anyone else (`PURSER_OWNER_ONLY_HOSTS`; "Reusable Access policies" in
`docs/zerogravity-edge.md`). The app verifies the assertion itself (`CF_ACCESS_TEAM_DOMAIN`,
`CF_ACCESS_AUD`, which replaced `PAQUEBOT_API_CLOSED`: the two cannot be combined) and admits
only `PAQUEBOT_OWNER_EMAILS`. It has no `-direct` host, `public` router or published port, and
`check-edge-auth.sh` fails if a router (under any hostname or service name) or a published port
widens that. It reads routers and compose only: that the Access application has just the
`Self-Only` policy, with no Bypass or service-auth policy, is what `purser access` shows. The MCP listener (4034) is off until PAQ-20 sets `PAQUEBOT_MCP_PORT` and
`PAQUEBOT_CF_ACCESS_GATEWAY_AUD` together, and it is for the gateway over `construct_net`
only: never a router or a published port.

## `postgres-private` and Plimsoll

(PLIM-8). First init only, unlike the script below. That cluster has its own admin
role (`private_admin`, not `postgres`), no published port, and sits on the internal
`private_db_net`, not `construct_net`; it is backed up as label `private`. It must
never get a router, tunnel, public hostname or Access app.

It holds two databases, each with its own role: `plimsoll` (port 4016, PLIM-7) and
`freeboard` (FRBD-71). Neither role can connect to the other's database. They share the
admin password, a restart, a Postgres upgrade and the network. Backups are a dump per
database, so either can be restored alone. The two services are its only clients.

**Adding a role to a cluster that already exists** takes a hand step, because the init
script ran once, when the cluster was made. After the deploy that carries the new
password has recreated the container:

    docker exec -i postgres-private bash < /opt/construct-server/db/init-private-db.sh

It is safe to run again. Add the new database to `BACKUP_MUST_DUMP_PRIVATE` only once it
exists, or that night's backup fails; it is dumped from the start either way.

Plimsoll itself has one public route (PLIM-146, which replaced the earlier
no-public-route rule): `plimsoll.zerogravity.industries`, through the tunnel and
Traefik's `internal` entrypoint, behind the reusable `Self-Only` Access policy and
`cf-access-jwt`. The Access application was made in the dashboard, with Managed OAuth
on for the phone app; Purser made the DNS record and tunnel route, and refuses to
open the host to anyone else (`PURSER_OWNER_ONLY_HOSTS`; "Reusable Access policies" in
`docs/zerogravity-edge.md`). The app verifies the assertion itself
(PLIM-157; `PLIMSOLL_CF_ACCESS_*`). No `-direct` host, `public` router, Bypass or
service-auth policy, or wider policy. Port 4016 is bound to loopback, so with the edge
down it is reachable only from the box or over SSH. Cloudflare terminates TLS, so what
the app serves passes through its edge in readable form.

**Logs.** The router has access logging off, because Plimsoll's query strings can name
a measure or a test. **cloudflared's log can name them too**, for a failing or
abandoned request: treat it as health data and do not print it (Plimsoll invariant 3).
`scripts/check-plimsoll-sandbox.py` (CI, `plimsoll-sandbox.yml`) fails on a changed
route, a changed port binding, or anything on the edge reaching `plimsoll-llm` or
`postgres-private`.

## Freeboard

(FRBD-29). Household finances, port 4032, with its database in `postgres-private`. It is
read-only: it moves no money and holds no credential that could.

One public route, `freeboard.zerogravity.industries`, shaped as Paquebot's: the tunnel,
Traefik's `internal` entrypoint, `cf-access-jwt`, the `Self-Only` Access policy, Purser's
lock list, and the app verifying the assertion itself and admitting only
`FREEBOARD_OWNER_EMAILS`. The router has access logging off, as Plimsoll's does. No
published port, not even on loopback: every `/api/` request needs an Access assertion, so
with the edge down the app can't be used from the box either. `check-edge-auth.sh` fails if
a router or a published port widens it.

Cloudflare terminates TLS, so what the app serves passes through its edge in readable form.
**cloudflared's log can name a path or query** for a failing request: treat it as private.

Off until their variables are set: the agents' MCP listener (for the gateway over
`construct_net` only, never a router or a published port), the model behind Ask, and real
accounts (FRBD-28).

## `plimsoll-llm`

`plimsoll-llm` — Plimsoll's own Ollama (PLIM-14), on the internal, isolated-gateway
`plimsoll_ai` network with exactly one other member, `plimsoll`. It sees health facts
in its prompts, so its config is an allowlist that `scripts/check-plimsoll-sandbox.py`
enforces in CI (`plimsoll-sandbox.yml`): no port, no second network, no env key outside
the list (never `OLLAMA_DEBUG`), the discrete GPU only, capped `json-file` logs, a
`mem_limit`, and the same image pin as `ollama`, which carries its own `mem_limit` for
the same reason (PLIM-14 ruling 6). Weights arrive only through `make plimsoll-llm-seed`
(digest-verified copy from the shared volume, `--network none`), which must run
**before** the deploy that adds the service or moves the pin: an empty read-only
models volume crashes Ollama at start and keeps `assert-healthy` red. Ollama 0.40 also
needs a `manifests-v2` directory in the store and answers 500 when it cannot create it;
the seed makes an empty one, which is enough, and refuses a non-empty one, because an
entry there takes precedence over the verified manifest (SERV-501). Its other new
directory, `metadata`, is an optional cache whose failed writes are ignored. To check a
new image, use a store only the seed has written (`make plimsoll-llm-seed-test`), never
the shared volume mounted read-only: the shared Ollama has already created what the new
version wants there. `deploy.yml` runs
`scripts/check-plimsoll-llm-isolation.sh` after every deploy, and
`make plimsoll-llm-canary` checks the logs after a live eval.

## `db/init-db.sh`

`db/init-db.sh` — idempotent role/database bootstrap, runs on **every** deploy.
Since SERV-169 it provisions chronicle and `asr` too (`asr` keeps its own database
and role on the shared Postgres, not a schema inside Chronicle's — CHRN-25), with
PUBLIC revoked on all four so the hand-built hygiene survives a rebuild. Since
SERV-182 it also provisions chronicle's second role, `chronicle_tier1`, in a
**dedicated block that never goes through `ensure_db`**: that helper ends in an
unconditional `GRANT ALL PRIVILEGES ON DATABASE`, which would give the tier-1 role
CREATE on the tier-2 database on every deploy — and Chronicle's boot audit (CHRN-52)
would then refuse to serve. The block mirrors `chronicle/deploy/tier1-role.sql`;
change them together. One cost, by construction: on a cold rebuild Chronicle
crash-cycles once, because this script runs after `up -d` and migration 0001
needs the role. And because this script runs AFTER `up -d`, a deploy that widened
the role would do so after chronicle had booted and audited the old grants — so
since SERV-183 **`deploy.yml` gates every deploy on `chronicle tier1-audit`**, last
of its three assertions (after `assert-healthy` and `check-edge-auth`, so a
chronicle problem can never take the edge gate offline) — **and, since SERV-220,
independently of `check-edge-auth`'s own result**: that step carries its own `if:`
keyed on `assert-healthy` succeeding, not on the default "every earlier step
passed," so an edge-auth failure no longer silently skips this audit too. It still
won't run on a cancelled deploy or if `assert-healthy` itself failed.
That subcommand exists from chronicle 1.11, which makes **1.11 a rollback floor
for `CHRONICLE_TAG`**:
`versions.env` declares it once as `CHRONICLE_TIER1_AUDIT_FLOOR`, `promote.yml`
refuses a lower pin before committing it, and the gate step re-checks the running
version so a hand-edited pin fails with a sentence rather than a usage error.
Since ALMB-9 it provisions `alembic` (role and database, PUBLIC revoked). Alembic audits that
role at its own boot and refuses to serve if it is a superuser, a member of another role, or
named on any other database, so never widen it here.
**One thing still opts out:**
- **catenary** — `deploy/provision.sql` in its own repo, and deliberately never a
  migration: CANT-13 Ruling 3, because migrations run **as** the `catenary` role and
  a role cannot create itself. Permanent, not pending a ticket.

It is run once by hand as superuser, so a cold host rebuild does **not** self-heal
it: catenary crash-loops on an unreachable database until `provision.sql` is run.
(Chronicle used to be in this sentence; since SERV-182 its one crash cycle on a
rebuild is the script's ordering, not a missing hand-run step, and it recovers.)

## Argosy media disk

**Argosy and Satlink both not loading after a boot? The 12 TB disk is probably missing.**
Nothing announces this: Satlink sends the alerts, and it cannot start without the disk either.
`findmnt /mnt/argosy-media` printing nothing confirms it. Go to "Disk out" below.

### Layout (SERV-537)

One ext4 partition, label `argosy-media`, mounted at `/mnt/argosy-media`. It holds the only
copy of the media.

| Used by | Container path | Host path |
|---|---|---|
| argosy, argosy-dev | `/media` (ro) | `/mnt/argosy-media/main` |
| argosy, argosy-dev | `/media-ssd` (ro) | `/mnt/argosy-media/ssd` |
| sonarr, radarr | `/data/media` | `/mnt/argosy-media/main` |
| sonarr, radarr | `/mnt/ssd_storage/media` | `/mnt/argosy-media/ssd` |
| satlink | `/mnt/argosy-media` (ro) | `/mnt/argosy-media/lost+found` |

- **Argosy finds an item by library and relative path.** Moving a file between `main` and `ssd`,
  or changing a container path, loses its watch history (ARGY-330).
- **Every sweep deletes the rows of files it cannot find**, unless a library is completely empty.
  Argosy sweeps every 15 minutes and once as it starts. Never point it at a partly filled library.
- Downloads and unpacking stay on the SSDs (`/data/usenet`, `/mnt/ssd_storage/usenet`), so an
  import is a copy. Books stay at `/data/media/books`.
- Keep the folders `/data/media` and `/mnt/ssd_storage/media`, even when empty. They are mount
  points inside sonarr and radarr.

### Host setup

The fstab line (SERV-599). `nofail` lets the server boot without the disk, and
`x-systemd.before` makes Docker wait for the mount attempt:

```
UUID=ee4b42d1-ede9-4741-a3fc-3fd4bd78342d /mnt/argosy-media ext4 defaults,noatime,nofail,x-systemd.device-timeout=30s,x-systemd.before=docker.service 0 2
```

The mount point was made immutable while nothing was mounted on it (`chattr +i`), so nothing can
write to the root disk through it. Every container bind sets `create_host_path: false`, so a
container refuses to start instead of getting an empty folder. Name the disk by
`/dev/disk/by-id` or UUID: the `sdX` letters change between boots.

### Disk out

While the disk is missing, argosy, argosy-dev, sonarr, radarr and satlink do not start, and every
whole-stack or dev deploy fails. A promote of another single service still deploys it, but the run
goes red at the health gate, and skips the gates after it, until the PR below is merged.

If the disk fails while the server is running, first run
`docker stop argosy argosy-dev sonarr radarr satlink`, so that nothing keeps using it.

1. Prepare a PR that gives `argosy` and `argosy-dev` the compose profile `media-disk`, and removes
   the `/mnt/argosy-media` bind and `HOST_DISK_MOUNTS` entry from `satlink`.
2. Just before merging, run `docker rm argosy argosy-dev` on the host. A profile does not remove a
   stopped container, and `scripts/assert-healthy.sh` fails on one. Argosy's data is in named
   volumes and Postgres, so nothing is lost.
3. Merge. Deploys pass again and Satlink returns.
4. If a dev deploy recreated `argosy-dev` between steps 2 and 3, remove it again and re-run that
   deploy.
5. Leave sonarr and radarr stopped.

### Replace and refill

Watch history is in Postgres and its nightly backup. It is lost only if Argosy sweeps a partly
refilled library, so sweeps must be off before the refill starts.

1. Prepare the new disk as in "Host setup", with its own UUID, and create empty `main` and `ssd`
   folders owned by `magos`.
2. Merge a PR that removes the profile, restores satlink's entries **and sets
   `ARGOSY_SCAN_INTERVAL=0`** for `argosy` in `docker-compose.yml`. It is a fixed value there, so
   the environment cannot override it.
3. Confirm both before going on: `docker inspect argosy` shows `ARGOSY_SCAN_INTERVAL=0`, and its
   log has `scan scheduler started` with `interval="on-demand only"`. Do not start a manual scan.
4. Start sonarr and radarr, and refill.
5. Compare every `media_items` row with the disk. Each needs its file, or a replacement for the
   same episode or film. The operator accepts any that are missing.
6. Merge a PR that restores the normal interval.

### Going back to the SSDs

Possible only until the old copies are deleted (SERV-602).

1. Stop sonarr, radarr and sabnzbd.
2. If anything was imported since the switch, copy it back, or its history is lost:
   ```
   rsync -a --delete --exclude=/books/ --exclude=/.hist/ /mnt/argosy-media/main/ /data/media/
   rsync -a --delete /mnt/argosy-media/ssd/ /mnt/ssd_storage/media/
   ```
3. Check that every `media_items` row has its file in the old folders at the recorded size.
4. Revert the SERV-601 PR. The deploys move argosy, argosy-dev and satlink back.
5. Update the checkout that runs `services/argosy-acquisition` to the revert, and run
   `docker compose up -d --no-deps sonarr radarr sabnzbd` there. No workflow deploys that stack,
   and only starting the old containers would keep importing to the 12 TB disk.

## `satlink`

`satlink` — the estate health dashboard (SERV-295 / SATL-15, repo `Einlanzerous/satlink`):
port 4018 (not its image default 4015, which is sextant's), no host port, own database
`satlink` on the shared Postgres via `db/init-db.sh`, the `traefik_access_logs` volume
mounted read-only. Gated by Cloudflare Access (SATL-16): an `internal`-only router with
`cf-access-jwt`, its host in `CF_ACCESS_AUD_MAP`, and the app verifies the assertion
itself (`CF_ACCESS_TEAM_DOMAIN`, `CF_ACCESS_AUD`); who may read it is the Access
application's policy (SATL-173). Pinned to a FULL version in
`versions.env`, not major.minor. No Docker socket: a host systemd user timer writes
`docker-state.json` and compose bind-mounts its directory read-only with
`create_host_path: false`, so the exporter install precedes any deploy that adds or
recreates the service. Host inputs (SATL-61), also read-only with `create_host_path: false`:
`lost+found` of `/mnt/argosy-media`, `/mnt/ssd_storage` and `/data` (statfs only; nothing readable) and
`/var/lib/construct-backup` (0700 magos; works because the image's `bun` is uid 1000).
The retired `SATLINK_API_TOKEN` key stays in the vault, unreferenced.
It posts down and recovered messages to Catenary over `construct_net` with its one bot
(`SATLINK_CATENARY_BOT_TOKEN`, to the handle in `SATLINK_ALERT_HANDLE`; SATL-39). Rotate:
`docker exec catenary catenary bot token satlink | signet set --project construct-server
--name SATLINK_CATENARY_BOT_TOKEN`, `signet sync`, redeploy; `bot revoke satlink` ends every
live token, the new one included, so mint again after a revoke.

## `genzo` and `trestle-genzo`

`genzo` + `trestle-genzo` — the photo library (GENZO-8, repo `Einlanzerous/genzo`): port
4019, no host port, own database `genzo` (role `genzo_user`, PUBLIC revoked) on the
shared Postgres, an `internal`-only router with `cf-access-jwt`, and the app verifies the
Access assertion itself (GENZO-17). Its bytes live in `trestle-genzo`, a second, PRIVATE
Trestle (`TRESTLE_PUBLIC_SERVE=false`, its own token list `TRESTLE_GENZO_TOKENS`) with no
port, no router and one network, `genzo_blob_net` — internal, isolated gateway,
plimsoll_ai's shape — whose only other member is `genzo`. All library data sits under
ONE host path, `${GENZO_DATA_DIR_HOST:-/srv/genzo}` (`trestle/` the originals, `inbox/`
the read-only drop folder, `derive-tmp/` the derivative worker's scratch), bind-mounted with `create_host_path: false` so the library
can move to a bigger drive by changing one variable. **The originals are not backed up
off-box** (owner-deferred; `docs/backups.md`). genzo runs `mem_limit: 3g` (2 derive jobs x 1024 MiB). `TRESTLE_TAG` now covers both Trestles.

## Switchyard and Drydock

(SERV-494 / SWY-627, SWY-682.) Switchyard shows a ticket's live agent run from Drydock,
the host daemon, read only. The daemon must be 1.13.0 or later. `DRYDOCK_WATCH=on` in
`docker-compose.yml` is the switch; `DRYDOCK_BASE_URL`, `DRYDOCK_HOST_NAME`,
`DRYDOCK_READ_TOKEN` and the optional `DRYDOCK_SHELL_URL` (the "Open in Drydock" link)
come from the `construct-server` Signet project through `PROD_ENV_FILE`. They are
deliberately not in `required-env-keys.txt`: watching is optional and must never fail a
deploy. A missing or malformed required setting turns watching off, Switchyard runs
normally, and `/healthz` (which stays 200) names the setting. A malformed link address
turns off only the link. The dev tier gets none of these.

**The check.** It prints status codes only; the token stays inside the container:

```sh
docker exec switchyard bun -e 'const u=process.env.DRYDOCK_BASE_URL,t=process.env.DRYDOCK_READ_TOKEN;const g=async(p,h)=>(await fetch(u+p,{headers:h,signal:AbortSignal.timeout(5000)})).status;const a={authorization:"Bearer "+t};console.log(await g("/api/sessions",a),await g("/api/config",a),await g("/api/sessions",{}))'
```

Expected `200 403 401`: the token is accepted, it is refused outside its few routes, and
no token is refused. With `docker exec -e DRYDOCK_READ_TOKEN=ddread_not_a_token
switchyard …` the first number becomes 401, which shows the check can fail. With the
address missing the command errors; with the token missing the first number is 401.

Which settings arrived (names only), and Switchyard's own view, which must read
`"state": "on"`, `"problems": []` and `"warn": false`:

```sh
docker exec switchyard sh -c 'env | cut -d= -f1 | grep ^DRYDOCK_'
docker exec switchyard wget -q -O - http://localhost:4002/healthz | jq .subsystems.drydock
```

`/healthz` covers the settings only: a revoked token or a stopped daemon still reads `on`
there until SWY-683 ships. The check above finds both. Neither shows that a run can be
watched; for that, start an agent session on a throwaway ticket and open its Agent run tab.

**Turn watching off at once**, without a deploy, by revoking the token:

```sh
cd ~/.drydock/prod && DRYDOCK_PORT=4318 node --import tsx scripts/access-token.mts revoke switchyard --audience read
```

Open terminals close within five seconds and new ones say unavailable. The settings stay,
so no deploy is blocked.

**Switch it off and leave everything in place:** set `DRYDOCK_WATCH=off` in
`docker-compose.yml`, in a PR. Merging it deploys. Nothing is reported while it is off.

**Rotate** the read token. Watching is unavailable in between.

1. Revoke it with the command above.
2. Issue the new one straight into Signet, so it is never shown:

   ```sh
   cd ~/.drydock/prod
   DRYDOCK_PORT=4318 node --import tsx scripts/access-token.mts issue switchyard | signet set --project construct-server --name DRYDOCK_READ_TOKEN
   DRYDOCK_PORT=4318 node --import tsx scripts/access-token.mts list
   ```

   It worked only if `signet set` reported success and `list` shows a read token named
   `switchyard`. Both `access-token.mts` commands must name `access-tokens-4318.json`.
   The port has to be given, as above: the tool does not read the daemon's `.env` and
   otherwise uses the dev daemon's file, `access-tokens-4317.json`, which production never
   reads. If `signet set` failed, the token is on file and lost: revoke and issue again.
3. `signet sync`. It must end with `0 failed`.
4. Run `deploy.yml` by hand (`gh workflow run deploy.yml --ref main`), which recreates
   `switchyard` with the new value. A deploy started by hand always covers the whole
   stack, so it also pulls any patch release published since the last one.
5. Run the check above. A bad rotation is not reported anywhere else.

**Rollback.**

- **Removing the settings:** revert the PR that added them, which also deploys, **and**
  revoke the token: it still works at Drydock after a revert. The vault keys stay, unused.
- **Going back to a Switchyard older than 4.66 (SWY-682):** **always revert that
  PR first**, even when nothing is reported. The older version ignores the switch, so
  valid settings turn watching on and a malformed one stops it from starting.
- **Going back to a daemon older than 1.12.0:** revoke the token first, then run
  `deploy/install-prod.sh <tag>` from a Drydock checkout. Those versions have no revoke
  command, and a token left on file works again after the next upgrade.

## `codedrip`

`codedrip` is not in the compose file: it is a host process (repo
`Einlanzerous/codedrip`, Switchyard project DRIP), a systemd **user** unit
`codedrip.service` on port 4022 with its SQLite store, estate profile and git mirrors
under `~/.codedrip/`. It runs on the host because its Claude Code provider is the
owner's own `claude` login and its git sources are mirrored over the owner's SSH key;
drydock-daemon and signet are the precedents. Install and upgrade are `make install` in
its repo (`docs/running.md` there).

The stack carries two things for it (DRIP-9): an `internal`-only router with
`cf-access-jwt` for `codedrip.zerogravity.industries`, whose backend is
`http://host.docker.internal:4022`, and the `extra_hosts` entry on `traefik` that gives
that name an address. The Access application, tunnel route and DNS record were created
with `purser provision-service`. The app does not verify the assertion a second time,
and that is a choice with a cost. The unit listens on `*:4022`, every interface, with no
login: the LAN, the tailnet, and docker0, which means **every container in the stack**
(the backends of the `-direct` public routers included) can reach it unauthenticated, and
it can start model work on the owner's Claude login. A check behind the guard would add
nothing while that is true. The app is not a secret one (the Access policy admits the
`zerogravity-members` group), but whether the in-stack path is acceptable is the owner's
call and is recorded on DRIP-9. The way to tighten it is the one
signet took (SERV-65/69): bind named addresses and put the in-app `pkg/cfaccess` check
on the docker0 listener, which would then protect something.

It is not in Switchyard's delivery inventory and has no `versions-host.env` pin yet: it
runs a local build reporting `dev` until DRIP-16.

## Healthchecks

**Docker computes health and acts on none of it.** `restart: unless-stopped`
restarts **exited** containers, not unhealthy ones, so a failing healthcheck has no
consequence on its own — switchyard sat at a failing streak of 12 through the
incident above while the deploy that caused it stayed green. `deploy.yml` now ends
with `scripts/assert-healthy.sh`, which is what that signal reaches; run it locally
with `make health-check`. A service with **no** healthcheck is the worse case, since
it cannot even be seen to fail — that is how interlock-worker stayed invisibly dead
— so the script lists those too. When adding a healthcheck, verify it can actually
**fail**: a probe that cannot load its driver, or a `bun -e` one-liner whose
`require` throws, exits 0 and reports healthy forever.
**A version subcommand is this bug in its most plausible disguise** (SERV-156). The
`asr` fragment arrived with `test: ["CMD", "asrd", "version"]`, which reads like a
liveness probe and is not one: it spawns a NEW process, so it proves the binary is in
the image and nothing about the one that is meant to be serving. Run in a bare
container with no GPU, no database, no config and no server it prints a version and
exits 0. Probe the HTTP surface instead — and check what the image can probe *with*
before assuming `curl`, since `asr` ships none of curl, wget, nc, python or busybox,
and `sh` is dash. `bash`'s `/dev/tcp` is the fallback, named explicitly because
`CMD-SHELL` is `sh`. Prove the new probe reports **unhealthy** against a dead port
before trusting it; a healthcheck is the one thing you cannot test by it passing.

## Recreate, never restart; `--no-deps`

**Recreate containers, never restart them.** `docker restart <svc>` keeps the
container's OLD spec, so mount, env, and image edits in `docker-compose.yml`
never take effect — the SERV-8 `/media-ssd` drift incident (2026-06-29). Use
`make recreate svc=<svc>`. `scripts/check-compose-drift.sh` exists to catch
the drift after the fact; it is not a substitute for getting it right.
**The same invariant has a second direction: an UNCHANGED spec holding an OLD
FILE** (SERV-159). Editing a bind-mounted config changes nothing on its own —
`up -d` recreates only what drifted, and a spec whose mount paths and pinned
image are unchanged does not drift, on the full path as much as the scoped one.
Worse, a **single-file** bind mount cannot be fixed by reloading either: `rsync
-a` renames a temp file over the target, so the inode the container is bound to
is replaced and the container keeps reading the old one — measured, not
reasoned. Every gate is green in that failure — `check-compose-drift.sh`
included, since it compares mount *sources* and the project root, neither of
which changed.
**The test is "a single-file bind mount whose consumer reads at startup", and
SIX files pass it** — `config/wiki/nginx.conf`, `config/traefik/traefik.yml`,
`config/crowdsec/acquis.yaml`,
`config/crowdsec/parsers/s02-enrich/argosy-hls-whitelist.yaml` (SERV-184),
`config/copyparty.conf` and `aperture/config.yaml`. Do not read Traefik as an exception: its file provider
watches the `dynamic/` **directory**, while `traefik.yml` is *static* config
with no reload path at all. Only `wiki` is handled — `deploy.yml` recreates it
when a commit touches `config/wiki/` — because it is the only leaf, with no
`depends_on` and no dependents. The rest are **SERV-164**, and traefik is the
one that matters: an unapplied edit there passes `assert-healthy`,
`check-compose-drift.sh` *and* `check-edge-auth.sh`, the last because it probes
the live edge and the live edge is still enforcing the old config. They are in
sync today only because none has been edited since its container was created;
`traefik.yml`'s last edit landed only because the same PR also changed
traefik's compose `environment`. Coincidence, not a mechanism.
**For those six single-file binds, apply an edit with `make force-recreate svc=<svc>`, not `make recreate`:** `recreate` is `up -d --no-deps`, a no-op on an unchanged spec (it exited 0 and kept the old traefik container in the SATL-24 window, 2026-11-15).
**Scope a single-service recreate with `--no-deps`.** Compose follows
`depends_on`, and every service with a database depends on `postgres` — so an
action aimed at one container reaches the shared database and bounces every
service on the box. `docker compose up -d --force-recreate purser` recreated postgres too
(SERV-63, 2026-08-01); it recovered only because postgres came back in about a
second. `make recreate svc=<svc>` and `make force-recreate svc=<svc>` bake the
flag in — prefer them to a bare `docker compose` invocation. `deps=1` opts back
in for a genuine cold start, where the dependencies *should* come up.
