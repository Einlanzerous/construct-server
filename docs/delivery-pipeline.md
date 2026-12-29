# Delivery Pipeline — dev, prod, and the Verified gate

Design of record for how code reaches the Construct. Tracked in Switchyard under
**IDEA-19**; this doc is the starting point for the deep dive that graduates it to
an epic with per-service children (SERV / SWY / SGNT / LOOP).

**Status: mostly built.** This said *"design only. Nothing below is built"* until
2026-08-23, long after most of it shipped — and because the header is what people read
first, it sent them looking for work that was already done. The per-section *"Closed
by …"* annotations below are accurate and are the thing to trust; the pipeline exists
end to end, and what remains is the quality gate (SERV-80, SERV-81) plus the loose ends
each section names.

**Now ticketed.** The Switchyard slice is **SWY-184** (children SWY-185…194); the
construct-server slice is **SERV-73** (children SERV-74…81, and since SERV-108, 128,
130). Where a ticket and this document disagree, the ticket is newer.

**Superseded since writing.** imperium-loop was wound down in August 2026 (SERV-82,
SWY-222) and its containers no longer exist, so the Servo-Signal rows in *Shape* and
**sequencing step 3 are dropped, not deferred**. The
verifier instead runs as a Claude Code job on the self-hosted runner, following
`.github/workflows/pr-review.yml` (SERV-80) — which takes the security item off the
critical path entirely. Reconciler tier B (SWY-194) was scoped around that same agent
and needs re-planning.

## Goal

```
approved PR (CI green)
      │
      ▼
  deploy to dev automatically          ← every merge to main, no gate
      │
      ▼
  cross-service gate suite             ← smoke → contract → e2e → (load)
      │
      ▼
  verifier agent vs. plan_criteria     ← does the ticket actually work?
      │
   green?
   /    \
 auto   manual gate                    ← GitHub Environment, required reviewer
   \    /
      ▼
  promote pinned version to prod
      │
      ▼
  post-deploy smoke → rollback on fail
```

Two properties we do not have today and want most: **you can see which version is
in which environment**, and **a ticket can be asserted working in dev before it
ships**.

## Where we actually are

Inventory taken from the box on 2026-07-30. This differs materially from the
mental model, so it is recorded here rather than summarized.

### There is no dev environment

What we have been calling "dev instances" are long-lived **host processes**, not
containers — which is why none of them appear in a compose file, a Traefik router,
or any config:

| Process | Uptime | Notes |
|---|---|---|
| `go run ./cmd/argosy serve` | 5d 22h | the "permanent argosy dev env" |
| `bun run dev -- --port 5176` + vite | 1d 17h | switchyard client, listening on `*:5176` |
| `bun .output/server/index.mjs` | 10d | |
| `bun packages/worker/src/index.ts` | 10d | |
| `bun switchyard/mcp/src/index.ts` | ×11, oldest 20d 5h | leaked stdio MCP servers from dead Claude sessions |

Plus an orphaned `lyceum-dev-pg` (`postgres:16-alpine`, up 2 weeks).

### Version state is nondeterministic

As surveyed, every first-party image in `docker-compose.yml` was a hardcoded
`:latest` — aperture, cook_book, argosy, switchyard, centrifuge, lyceum, purser,
interlock. **Closed by SERV-74 + SERV-88.** All 14 read `${<SERVICE>_TAG:-latest}`
against real values: major.minor for the services with release-please versions, a
sha for argosy and drydock, which at the time had no semver image to pin to.
Verified by deploying twice
from `main` with no merge in between and diffing the running digests — identical,
and the second deploy recreated nothing.

Those values started out in the `PROD_ENV_FILE` secret and **SERV-96 moved them to
a tracked `versions.env`**, which is what makes steps 8 and 9 below implementable.
An image tag is not a credential, and a promote that has to edit an environment
secret needs a credential no workflow can be given — `secrets` is not a
`permissions:` scope, so `GITHUB_TOKEN` cannot do it, and the fine-grained PAT
grant that could 403'd in SGNT-29 while `signet sync --check` reported it healthy.
A promote that edits a tracked file needs `contents: write`. It also gives step 9's
"last-good version" an index before the ledger exists: `git log -p versions.env`.
`scripts/render-env.sh` merges the secret and the pins into the deployed `.env`, so
the stack still reads one complete environment file.

Pinning also made drift legible for the first time, and **SERV-89** then resolved
it — with one correction worth carrying forward.

**amber** really was behind: it ran `v0.4.1` while `0.5.0` existed, because
watchtower used to roll it forward and SERV-75 correctly stopped that. Now pinned
to `0.5`, a deliberate one-commit upgrade.

**purser was never ahead of its release.** SERV-88 inferred that from a digest
mismatch between `sha-2156151` and `0.13.0`, and the inference was wrong: both
images carry `org.opencontainers.image.revision=2156151434…`. They are the *same
commit*, built twice — once by the push-to-`main` publish and once by the
release-tag publish, eight seconds apart. Non-reproducible builds, identical
source.

That is a trap this document should name, because the whole delivery design turns
on "which version is in which environment". **A digest comparison alone will invent
version drift that does not exist.** Compare the `revision` label. It matters most
exactly where the stakes are highest — the deployments ledger (SWY-185/191) and
rollback (SERV-79), where "is this the same code" is the entire question.

So two pins were shas — argosy and drydock. Since SERV-125 all twelve
track major.minor.

**They were not "genuine no-semver cases", which is what this document called them
for months.** Both cut releases normally the whole time (`v0.25.1`, `v1.7.0`). What
neither published was a semver-tagged *image*, and that is a different claim — the
one the pin actually depends on. Their publish workflows asked for the semver tags
on `on: push: tags`, and that trigger had never fired once in either repo, because
release-please cuts tags under `GITHUB_TOKEN` and GitHub creates no workflow runs
from events that token authored. The tag landed, nothing built, nothing complained.
Fixed upstream in SERV-125 by publishing from the release-please run instead.

The phrasing mattered more than it looks: read as written it says the upstream repos
have no releases, so the reader concludes there is nothing to pin to and stops
looking — which is exactly what happened, for as long as it took SERV-73's audit to
go and check the registry.

One float is kept on purpose: major.minor means patch releases still land on a
`docker compose pull`, so security fixes do not need a secret edit. Exact-version
pinning is what `promote.yml` (SERV-78) makes practical, since it can write the
version rather than a human remembering to.

Three independent things mutated prod against those floating tags:

1. `deploy.yml` on push to `main` (`docker compose pull && up -d`)
2. `repository_dispatch: [deploy, image-updated]` from app repos
3. **watchtower** — schedule `0 0 4 * * 1` (Mondays 04:00), cleanup + rolling
   restart. **Closed by SERV-75.** As surveyed this was recorded as "monitoring
   *every* container, only servo-signal opts out"; the survey was wrong on the
   detail — 20 services carried opt-out labels — but right that the default was
   monitor-everything, which left 12 of 29 services in scope, 4 of them
   first-party. It is now `WATCHTOWER_LABEL_ENABLE=true`, monitoring an opt-in set
   of four third-party leaves and no first-party image. Mutators 1 and 2 remain.

The versioned artifacts already exist: `lyceum/.github/workflows/publish.yml:31`
emits `latest`, `sha-<short>`, `{{version}}`, and `{{major}}.{{minor}}`. Compose
simply never consumes them. **Pinning tags is the prerequisite for everything else
in this document.**

### The stack had a split identity — resolved by SERV-76

As surveyed, `docker compose ls` reported the `construct-server` project bound to
two config files at once:

```
/home/magos/runners/construct-server/_work/construct-server/construct-server/docker-compose.yml
/home/magos/construct-server/docker-compose.yml
```

24 containers came from the first, 5 from the second. The cause was two independent
deploy systems pointed at two directories: `deploy.yml` at the runner's checkout,
and the ansible server role at the home checkout.

This document's original framing — "deploys run from the runner's checkout" — was
the wrong resolution, and SERV-76 rejected it on evidence. That `_work` directory is
CI scratch shared by `deploy.yml`, `deploy-signet.yml` and `pr-review.yml`;
`actions/checkout` resets it every run, and since `pr-review.yml` fires on
`pull_request` it regularly holds an *unmerged* PR merge ref. It cannot be a source
of truth for anything.

Both systems now deploy from **`/opt/construct-server`**: ansible bootstraps it,
`deploy.yml` owns it in steady state. Adoption is gradual — a container keeps the
root it was created from until next recreated — so expect more than one path in
`docker compose ls` until the stack cycles. `check-compose-drift.sh` reports what is
outstanding.

There are still two other compose projects on the box (`argosy-acquisition`,
`interlock`) that no environment model knows about.

## Shape: expand, don't build

The instinct to "build our own Jenkins" is the expensive answer. GitHub Actions plus
the self-hosted runner is already a competent executor; `deploy.yml` is 40 lines.
What is missing is a **promotion path and an environment × version matrix**, and that
belongs in Switchyard.

Nothing in this design requires a new CI system, scheduler, or UI shell.

| Component | Verdict | Gains |
|---|---|---|
| **Switchyard** | expand (largest) | `environments` + `deployments` tables, version-matrix view, Verified status, feature flags |
| **GitHub Actions** | expand | `deploy-dev.yml`, `promote.yml`. GitHub Environments with required reviewers **is** the manual gate — no code |
| **Signet** | expand | environment dimension on secrets (`construct-server/dev` vs `/prod`); materializes the dev `.env` |
| **Servo-Signal** | expand | verifier tool surface (HTTP probes, running suites in its existing ephemeral-docker sandbox) + auth |
| **Traefik** | expand | `dev.` router tier on the **internal** entrypoint only, never public |
| **Dev compose project** | **new** | `docker-compose.dev.yml`, own project name / network / databases |
| **Cross-service test suite** | **new — largest lift** | contract → e2e → load. Nothing exists today |
| **Verifier agent** | **new, small** | Claude + `plan_criteria` + existing MCP |
| **Feature flags** | **new, small** | if it lives in Switchyard |

## Switchyard already anticipated the Verified gate

The schema needs **no migration** to support this:

- `resolution` (`schema.ts:41`) is `["done", "released", "cancelled"]` — a post-merge
  lifecycle stage is already modeled.
- `external_ref_kind` (`schema.ts:411`) includes `github_action`; `external_ref_state`
  includes `success` / `failed`. A deploy or gate run attaches to a ticket as a
  first-class polled ref, and the existing `ticket.external_ref_state_changed` rule
  trigger — the same one that closes tickets on PR merge — fires on it.
- Statuses are per-project rows with an explicit `status_transitions` edge table, so
  **Verified** is a row plus an edge.
- `plan_criteria` (`schema.ts:1283`) stores acceptance criteria per-criterion with a
  `verdict` and `reviewer_note`; `plan_reviews.reviewer_id` FKs to `users`, where
  `user_type` includes `agent`.

The verifier is therefore not a new model. It is a **second review pass — post-deploy
instead of pre-build** — writing into tables that already exist, by an actor that is
already a first-class user. It lands in `llm_observations` for cost attribution for free.

## The flow, step by step

**0. Merge.** PR green on the repo's existing CI, reviewed, merged to `main`.

**1. Publish.** *Written as "`publish.yml` builds and pushes `sha-<short>` and `latest`
— already happens today; no change." That was never true of all four repos, and the
correction twenty lines below depends on it: **switchyard has no `publish.yml` at all**
(images are built in `release.yml`, gated on `release_created`), and **lyceum's pushes
`sha-<short>` only on a merge** — its `:latest` is written by the release build alone
(LYCM-121). argosy and purser are the two this step describes accurately. Measured
2026-08-28.*

**2. Auto-deploy to dev.** `repository_dispatch` → construct-server `deploy-dev.yml`,
deploying *that sha* to the dev project only. Dev always tracks HEAD. No gate here —
the gate is what comes after.

*Shipped as `deploy-dev.yml` (SERV-97), with two departures from the sentence above.*

- *Dev **floats on `latest`** rather than pinning a dispatched sha. The pinning machinery
  exists — `dev-versions.env`, a separate file with a `DEV_` prefix on every variable so a
  misplaced prod `.env` cannot pin dev to prod's versions — but every value in it is
  `latest`, deliberately. Dev's job is to run what just merged; a pinned dev is a second
  prod. The file earns its place by giving a **temporary** dev pin a reviewable home, and by
  making dev's version state answerable from git rather than from the box.*
- *A dispatch alone would not have worked, and this is the part worth carrying forward.
  Switchyard dispatches `image-updated` — from `release.yml`, gated on release-please
  cutting a version. So it fires on a **release**, not on a merge; argosy, lyceum and
  purser dispatch nothing at all. A dispatch-only workflow would have left dev moving on
  releases while looking like it had fixed the problem. An **hourly schedule** is what
  makes step 2 true today; the dispatch is what makes it prompt. Adding a per-merge
  `deploy-dev` dispatch to each service repo's `publish.yml` is **SERV-108**.*
- ***The cron cannot go away, and this document said otherwise until 2026-08-28.*** *It
  claimed SERV-108 was "what lets the cron drop back to a backstop". A dispatch only helps
  if a merge produced an image dev can move to, and `dev-versions.env` pins `latest` for
  all four. Measured across the four repos:*

  | repo | builds on merge? | `:latest` points at | a dispatch would |
  |---|---|---|---|
  | argosy | yes | main's tip | move dev — no credential to send one yet |
  | purser | yes | main's tip, after purser#52 | move dev |
  | lyceum | `:sha-<short>` only | the last **release** (LYCM-121) | move nothing |
  | switchyard | **no** — gated on `release_created` | the last release | move nothing |

  *For lyceum and switchyard the cron is not a backstop behind a dispatch; it is the only
  thing that moves them, and what it moves them to is the last release. **Dev tracks
  releases for those two and main for the other two** — a split nobody chose, since
  LYCM-121 and SERV-108 each decided it locally in opposite directions. Resolving it is an
  open decision on SERV-108. Until then, do not read a green `deploy-dev` run as "dev is
  running what just merged".*

*Note what actually moves dev, because it is not obvious: a floating tag is not a floating
container. The image string never changes, so compose sees no drift and `up -d` alone is a
no-op however far main has moved. Dev advances only when something **pulls**.*

**3. Record the deployment.** The deploy writes a `deployments` row: environment,
service, version, actor, source ref. Ticket keys come from commit trailers. This table
is what makes the version matrix possible, and doubles as the rollback index.

**4. Gate suite runs against dev**, ordered by cost so failures are cheap:

| Stage | Scope | When |
|---|---|---|
| Smoke / health | every service's healthcheck + one authenticated request | every deploy |
| Contract | consumer-driven, per service pair | every deploy |
| E2E | cross-service user journeys | every deploy |
| Load | throughput / latency budgets | nightly or on-label |

Start with **contract**, not e2e — cheaper to write, and it catches more of what
actually breaks us. The real coupling worth pinning first: Purser → Switchyard `/v1`,
Purser → Lyceum `/admin`, Switchyard → Signet over `host.docker.internal`, Aperture →
Docker socket.

**5. Attach results.** The run attaches as a `github_action` external ref with
`success` / `failed`. Existing rule trigger, existing polling loop, no new mechanism.

**6. Verifier agent.** Runs against live dev, reads the ticket's `plan_criteria`,
writes a per-criterion `verdict` + `reviewer_note` and a `plan_review` row. Transitions
the ticket to **Verified**, or back to Blocked with the failing criteria as a comment.

**7. Promotion**, by policy — three tiers:

- **Auto** — all criteria pass and the service is on the auto-promote allowlist.
  Proposed start: aperture, cook_book, centrifuge.
- **Manual gate** — GitHub Environment `prod` with a required reviewer. This is the
  "let someone look at the dev version of a major feature first" case, and it is
  zero code.
- **Forced manual** — a `needs-human` label on the ticket overrides the allowlist.

**8. Promote.** `workflow_dispatch` with an explicit version input → pin that semver →
`docker compose pull && up -d` → record a prod `deployments` row.

*Shipped as `promote.yml` (SERV-78, SERV-79), with three things worth recording:*

- *It is **one workflow with a `kind` input**, not a promote and a rollback. "Make prod
  run this exact version" is the same operation in both directions, and rollback is the
  path you least want to be the less-tested one, since it runs when prod is already
  broken.*
- *It **does not deploy**. It edits one line of `versions.env` and commits; `deploy.yml`
  already fires on a push touching that file, and is the only thing that deploys
  (SERV-76). This keeps the deploy path single.*
- *The recreate **is now** scoped to the pins the workflow moved. It took two tickets to get
  there, and this document asserted the bound before measuring it — so record both halves.*

  - ***As surveyed, the claim was wrong.** `deploy.yml` pulled before `up -d`, so compose
    recreated the named service **and anything else whose reference moved since the last
    pull**. The first real rollback (purser 0.13 → 0.12) recreated purser, ollama and
    semaphore; only purser was named.*
  - ***SERV-105** removed the third-party half, pinning those images by digest — including
    `traefik:v3.3` and `crowdsec:v1.7.8`, which look like pins and are not, since a minor tag
    moves on patch releases and a patch tag can be rebuilt in place. Four stay floating by
    design: the watchtower opt-ins, which cannot be rolled by watchtower once pinned.*
  - ***SERV-109** removed the first-party half, the larger one. Pinning could not close it:
    a major.minor pin moves on a patch release *deliberately*, which is the whole point of
    the convention — so the fix is to scope rather than to pin harder. `scripts/deploy-scope.sh` recognises the one commit
    shape a promote produces (`versions.env` and nothing else) and `deploy.yml` then pulls
    and recreates only the services behind the pins that changed, `--no-deps`. Ordinary
    merges still pull the whole stack, which is where the patch float is meant to land. The
    script refuses rather than guesses, and every refusal degrades to the old whole-stack
    pull — the dangerous direction is a scope narrowing to nothing, which would be a green
    deploy that shipped no change at all.*
  - ***What is deliberately still unbounded:** four of the thirteen pins cover more than one
    image and recreate together — `SWITCHYARD_TAG` covers **three** (backend, frontend and
    `switchyard-mcp`, SERV-99), while `APERTURE_TAG`, `CENTRIFUGE_TAG` and `INTERLOCK_TAG`
    (web + worker) cover two each, each shipping from one release; and a rollback to
    `0.13` fetches the newest `0.13` patch rather than the digest prod ran the last time it
    was on `0.13`. Exact-version pins — SERV-109's option 2 — would close the second and cost
    the "a security fix lands without an edit" property, which was chosen on purpose and
    kept. Keeping it means "roll back to 0.13" is a statement about the version, not about
    the bytes; `make versions` and the `revision` label are what answer the bytes question.*
- *It verifies the tag exists in the registry **before** committing, across every image
  behind the pin — a repo ships one release however many images are in it, so a version
  that published for some and not the others is refused rather than half-deployed. That
  check also sets a **rollback floor** wherever an image joined a repo later than its
  siblings: `switchyard/mcp` first published at 4.18, so `SWITCHYARD_TAG=4.17` is refused
  outright. The floor is a consequence of the rule, not a separate list to maintain — it
  moves on its own whenever an image is added, and it is better met at the tag check than
  discovered halfway through a rollback.*

*The `deployments` row is no longer outstanding. **SERV-117** wired the three call sites
that actually deploy — `deploy.yml`, `deploy-dev.yml`, and `promote.yml` by way of the
commit `deploy.yml` fires on — and **SERV-130** added the fourth, `deploy-signet.yml`.
The commit remains the durable record either way (`git log -p versions.env`).*

*Three git trailers carry a promote's intent to whichever run deploys it, because
`promote.yml` deliberately does not deploy: `Delivery-Kind`, `Delivery-Reason` and —
since SERV-130 — `Delivery-Actor`. The last one is not redundant with `github.actor`.
The push that fires the deploy is authored by `PROMOTE_PUSH_TOKEN`'s owner, so both
`github.actor` and `github.triggering_actor` in the deploying run name the PAT rather
than the person who asked, and a rollback row with no actor is missing the one field an
incident review wants from it. All three live in a single `-m` block: git parses only
the last paragraph as trailers, so a second block would make them invisible to
`%(trailers:key=…)`. Dev reports an actor only for a `workflow_dispatch` — its other
triggers are a cron and `repository_dispatch`, and on a scheduled run `github.actor` is
whoever last edited the workflow file, which is worse than recording nobody.*

### Signet takes the same path, out of a second pins file

*Closed by **SERV-130**. Until then signet was the one first-party service still on the
pre-SERV-73 shape: a release deployed itself straight to prod, with no pin, no rollback
and no report. It did not appear in `git log -p versions.env` at all.*

*It now promotes and rolls back through the same `promote.yml` as everything else —
same direction input, same required reason, same kind of human gate, same
`Delivery-Kind` / `Delivery-Reason` trailers. Three things differ, and all three follow
from signet being a **host binary under systemd** rather than a container:*

- ***The pin lives in `versions-host.env`, not `versions.env`.** Not a filing preference.
  `deploy-scope.sh` maps each changed pin in `versions.env` onto compose services and
  refuses one that no image interpolates — and its caller correctly reads any refusal as
  "pull the whole stack". A `SIGNET_VERSION` in `versions.env` would therefore make every
  signet promote pull and recreate the entire prod stack: the SERV-109 regression,
  arriving through the file that guards against it. The separate file has its own path
  trigger on `deploy-signet.yml`, so `deploy.yml` never fires and `deploy-scope.sh` never
  sees it.*
- ***The pin is a full release tag (`v1.9.1`), not major.minor.** The container pins let
  the registry resolve the newest patch behind `1.12`, which is the one float kept
  deliberately. A releases API has nothing to resolve — `gh release download v1.9` 404s —
  so a host pin names the exact release. The `v` stays because the value is consumed as a
  git tag; everything that **compares** versions strips it, since signet has reported bare
  since SGNT-38 and the ledger compares with strict equality.*
- ***Verification asks the releases API, not a registry.** `verify-tag.sh` derives its
  image list from `docker-compose.yml` and has no entry to find, so `promote.yml` checks
  that the release exists **and carries the binary and its checksum**. Tag-exists alone
  would not be enough: SERV-125 is a whole ticket about release tags that existed for
  months with no artifact ever built behind them.*

*Rollback is now the pin, run backwards through the gated workflow. `.prev` survives as
documented break-glass for when that path cannot serve, rather than as the primary
recovery advertised in an ansible failure message — which is what it used to be, on the
credential daemon, discovered at the moment it was needed (SERV-79's argument, applied).
A rollback below `v1.4.1` is **refused** at promote time rather than warned about: the
unit binds two addresses and an older binary cannot parse that, so it fails to start
entirely, loopback included, instead of degrading.*

*A signet release still fires `signet-released` at this repo and it no longer deploys
anything — it writes a summary saying a version is available and how to promote it. The
dispatch keeps its meaning and loses its authority, which is step 3 semantics rather
than step 2.*

### Who may ask for a promote — the dispatch path

*Piece 3 of SERV-78, split out as **SERV-104**. Pieces 1 and 2 — the workflow and the
Environment gate — shipped and left Switchyard's `Review & promote` CTA linking out to
the Actions tab, so every promote was still a human finding the right workflow and
retyping four inputs into it. The missing piece was never the workflow: `promote.yml`
has taken `workflow_dispatch` since the day it was written. It was a **credential and a
caller**. This repo owns the credential; the caller is **SWY-188**.*

***The credential.** A fine-grained PAT scoped to `Actions: Read and write` on
`Einlanzerous/construct-server` and nothing else, held in Signet as
`construct-server/PROMOTE_DISPATCH_TOKEN`, delivered through `PROD_ENV_FILE` and passed
into the switchyard container. Its own credential rather than a share of an existing
one, which SERV-78 argued from SERV-3, SERV-4 and LOOP-28 — three separate incidents
where one PAT spread across consumers broke a consumer by scope. There are now four
distinct GitHub credentials in this stack and it is worth being able to tell them apart:
`GITHUB_PAT` (`read:packages`, GHCR pulls), `EXTERNAL_REF_POLLER` (PR read, the ref
poller), `PROMOTE_PUSH_TOKEN` (`contents: write`, held by the workflow, pushes the pin)
and this one.*

***Why `workflow_dispatch` and not `repository_dispatch`,** which is the pattern this
repo already uses everywhere else and would therefore look like the house style. The
reason is the opposite of obvious: on a fine-grained PAT, `repository_dispatch` requires
`contents: write`. That is strictly broader than `actions: write`, and it is broader in
the one direction that matters here — `contents: write` can edit `versions.env`
directly, which is the entire promote, skipping the reviewer gate that the rest of this
design rests on. A caller that can write the pin does not need to ask for a promote. So
the familiar pattern is the wrong one, and reaching for it by analogy would have handed
Switchyard the thing the gate exists to withhold.*

***Option 3 — an intent row and a host job that polls it — was not chosen** and is still
the fallback if the token ever has to go. It carries no outbound credential at all,
which is genuinely better, and costs a second host cron: SERV-111 spends its length on
why the delivery ledger gets exactly one of those, and adding another to save a
repo-scoped PAT is not the trade it describes.*

***What the grant necessarily includes.** GitHub has no permission narrower than
repo-wide `actions: write`, so this token can also dispatch `deploy.yml`,
`deploy-dev.yml`, `deploy-signet.yml`, `wiki.yml` and `verify.yml`, cancel any run, and
delete run logs and artifacts. Write that down rather than describing the token as
"scoped to promote.yml", which is what the ticket's framing implies and what a reader
will otherwise assume. It is bounded rather than harmless: each of those workflows
converges the box to `main` rather than changing what `main` is, and `contents` is not
granted, so the token cannot write the pin it is asking to have written.*

***The gate is the control, not the scope.** Every promote waits on a GitHub Environment,
and the workflow asserts that the environment is really protected, because GitHub creates a
missing one unprotected on first use and a skipped gate would look exactly like an approved
one. What that gate is depends on the service; "The promote gate" below has the table. For
most services it is a required reviewer, so a dispatch is only a request. **For lyceum and
switchyard it can be Switchyard itself**, and then the control is Switchyard approving only
a request a person created, which is only as strong as the custody of the two credentials
it holds: this token, which asks, and `GITHUB_APP_PRIVATE_KEY`, which answers. Whoever can
read both (the container, the deployed `.env`, the vault) could move those two services
with no person acting. Re-check that before widening anything, not the token's permission
list.*

***The token cannot approve its own gate, and that was probed rather than assumed.**
`POST /actions/runs/{id}/pending_deployments` lives in the same `actions` namespace the
token has write on, so "a dispatch is only a request" depends on that endpoint being out
of reach wherever a reviewer is the gate. This repo is unusually exposed if it is not: each
reviewed environment has exactly one required reviewer (`Einlanzerous`), `prevent_self_review` is `false`, and a PAT-dispatched
run's actor is that same account — the very fact that makes `requested_by` necessary. A
token that could review its own deployment would dispatch a real version and approve it,
with `PROMOTE_PUSH_TOKEN` supplying the push on the far side of the gate.*

```
GET  …/actions/runs/<id>/pending_deployments  -> 200  "current_user_can_approve": true
POST …/actions/runs/<id>/pending_deployments  -> 403  Resource not accessible by
                                                      personal access token
```

*Fine-grained PATs are refused that endpoint outright, whatever their `actions`
permission says, so the claim holds. **Note the trap in that pair**, because it is the
more durable lesson: the GET returns 200 and reports approval as possible, since
`current_user_can_approve` describes the account the token belongs to rather than the
token. Checking the read and inferring the write would have confirmed a vulnerability
that does not exist — the same shape as `Actions: Read` versus `Actions: Read and write`
elsewhere in this section, where only the mutating call answers the question.*

*Two things to keep straight if this is revisited. If GitHub ever opens that endpoint to
fine-grained PATs, `prevent_self_review: true` is **not** the mitigation: with a single
required reviewer who is also the only person dispatching from the Actions tab, it blocks
every ordinary promote too. And separately from the token question, a one-account repo's
gate is a human confirmation step rather than a separation of duties between people — it
bounds mistakes, which is what it is for here.*

***Two things had to change in `promote.yml` after all**, both of them defects that only
become reachable once a dispatch can come from an API rather than from a text box.*

- ***`Delivery-Actor` would have named the token.** SERV-130 added that trailer because
  it is the only channel by which a promoter's identity reaches the ledger, and it is
  set from `github.actor`. A run created with a PAT reports the PAT's owner — so once
  Switchyard could dispatch, every promote it sent would be attributed to the same
  identity, in the field that exists to say who asked. A fifth input, `requested_by`,
  fixes it: blank means "run from the Actions tab, trust `github.actor`", and a value
  overrides it while the commit's prose line keeps both facts. It is an **attestation,
  not an authentication** — whoever holds the token can put any string there — which is
  acceptable only because it authorises nothing; the environment's gate does, and GitHub
  records the approver separately.*
- ***A newline in `reason` silently emptied the whole ledger row.** The three trailers
  share one paragraph, and git parses a trailer block only if the paragraph is
  well-formed; a `reason` containing a newline breaks the parse, so
  `%(trailers:key=Delivery-Kind)` returns nothing and `deploy.yml` records the deploy
  with no kind, no reason and no actor — while the promote succeeds and nothing goes
  red. Until now `reason` could only be typed into a single-line box and could not
  contain one. A JSON dispatch can. The trailer copies of `reason` and the actor are now
  flattened to one line; the prose body keeps the reason verbatim, because only the
  trailer copy is parsed.*

***Verifying the grant is a separate act from provisioning it,** and SERV-104 names
SGNT-29 for exactly this: a fine-grained PAT grant that 403'd in use while `signet sync
--check` reported it healthy. `signet sync` answers "was the value delivered", never
"does the grant work". `make promote-dispatch-check` asks GitHub. Two further traps it
is built around: a fine-grained PAT with no grant on a private repo answers **404, not
403** (the same shape that hid `EXTERNAL_REF_POLLER`'s missing scope for weeks), and
`Actions: Read` and `Actions: Read and write` are separate boxes — so the read-only check
is inconclusive by construction and `dispatch=1` is what settles it.*

***The version `dispatch=1` sends cannot exist, and the first design of this check got
that wrong in a way worth recording** — it is the kind of mistake that reads as airtight.
The original dispatched a **no-op**: re-pin the service to the version it is already on,
read out of `versions.env`. Re-pinning what is already there cannot move anything, so the
run was safe by definition. Except the pin was read from the **local checkout** while the
dispatch names `ref: main`, and `promote.yml` checks out main and runs `set-version.sh`
against **main's** copy. The two agree only while the checkout is current — and it goes
stale on its own, because `promote.yml` commits pins straight to main and nobody has to do
anything wrong. When they disagree, "re-pin the current version" means "pin prod to
whatever this working copy remembers", which for a service that has since moved forward is
a silent **rollback**, filed in the ledger as a promote, carrying a reason that says it
changed nothing. `verify-tag.sh` would not catch it: the stale version is a real tag.
Worse, the check's own success message told the reviewer — the only control in front of
it — that approving was safe.*

***So the pin is not read at all.* The dispatched version resolves in no registry, so
`promote.yml` refuses it at `Verify the target version exists`, a step that runs before
`Repoint the pin`. Nothing can be written whatever anyone does with the approval prompt.
The property holds structurally rather than holding while a local file happens to match
main — the same trade this repo makes when it rejects a container on two networks in
favour of a boundary that cannot be misconfigured. The cost is that approving the run
makes it go red at the tag check, so **cancel it**; that is also what keeps it from
holding the `version-change-promote` concurrency group in front of the next real promote.*

***The runbook**, in order. Steps 2-4 are the SERV-94 shape — this project has no host
file target, so a new key is `set` plus `target add-key`, never `import`, and `signet
set` alone mints a value that reaches nothing.*

```
# 1. github.com > Settings > Developer settings > Personal access tokens >
#    Fine-grained tokens > Generate new token
#      Resource owner:      Einlanzerous
#      Repository access:   Only select repositories -> construct-server
#      Repository perms:    Actions: Read and write        (Metadata: Read is implied)
#    Nothing else. Set an expiry and diarise it — an expired fine-grained PAT
#    reads as 404, i.e. as a grant that was never made.

# 2-4. into the vault, onto the render target, out to the environment secret
signet set --project construct-server --name PROMOTE_DISPATCH_TOKEN
signet target add-key --project construct-server \
    --gh-secret PROD_ENV_FILE --name PROMOTE_DISPATCH_TOKEN
signet sync

# 4b. name it in required-env-keys.txt and merge that, AFTER the vault has it
#     (SERV-173). deploy.yml then fails any render that comes out without the key,
#     which is how a secret rewritten from a stale copy stops being silent. Vault
#     first: the other order blocks every prod deploy until the vault catches up.
make assert-env-keys vault=1             # the vault will deliver it

# 5. prove the grant BEFORE shipping it. `signet sync` writes the environment
#    secret; only a deploy renders that into /opt/construct-server/.env, so
#    between here and step 6 the deployed file legitimately does not have it.
#    vault=1 reads what the vault will deliver instead of what the container holds.
make promote-dispatch-check vault=1              # read grant; inconclusive on write
make promote-dispatch-check vault=1 dispatch=1   # conclusive; CANCEL the run it creates

# 6. deploy, so render-env.sh writes it into /opt/construct-server/.env
#    (editing that file by hand is lost on the next deploy)

# 7. confirm the container holds what the vault delivered
make promote-dispatch-check              # same check, now against the deployed file
make env-ownership-check                 # the vault still claims nothing git owns
```

*Steps 5 and 7 are the same question asked of two different values, and the split is not
ceremony. A grant that is wrong should be found before the merge that ships it, and a
value that failed to render should be found after — running only one of them leaves one
of those two failures with nothing to catch it.*

***What is deliberately not here.** The repo and workflow identifiers are not compose
config. Switchyard needs to know it dispatches `promote.yml` in `construct-server`, but
that is one constant in the caller, and putting it here would mean shipping settings
nothing reads until SWY-188 lands — the "target with no consumer" shape SERV-94 warns
about, which reports a state that means nothing. The token is the part that has to exist
first, because it is the part SWY-188 cannot mint for itself.*

***One string this repo owns that the caller depends on** (SERV-188). `promote.yml`'s
`run-name` renders `<kind> <service> → <version>`, then ` · <requested_by>` only when an
API caller supplied one. That title is how Switchyard finds the run its dispatch created —
a `workflow_dispatch` answers 204 with no run id and the runs API exposes no inputs, so
it matches `display_title` exactly among `workflow_dispatch` runs created after its
dispatch, and treats two candidates as no match. `runDisplayTitle` in switchyard's
`lib/delivery/promote-rules.ts` is the mirror; an edit to the title here breaks it with
nothing red on either side, which is why the workflow's header comment names the
coupling and this paragraph does too.*

**9. Post-prod smoke.** On failure, auto-rollback to the last-good version, which the
`deployments` table already knows.

*Half of this exists. `deploy.yml` now ends with `scripts/assert-healthy.sh`, so a
deploy that leaves anything unhealthy fails loudly instead of going green (SERV-102) —
that is the smoke. It **detects rather than recovers**: `up -d` has already run by the
time it fails. Wiring the failure to an automatic re-run of `promote.yml` pointed
backwards is what remains, and it needs step 1's ledger to answer "back to what".*

*One dependency that was not obvious until it bit: this step presumes health is a
question the stack can answer, and until SERV-102 it partly could not — `interlock-worker`
had no healthcheck at all, and an unhealthy container triggered nothing, because Docker
restarts **exited** containers and not unhealthy ones.*

**10. Close.** Ticket resolution → `released`.

## Who produces the delivery matrix

The matrix at `/delivery` has **three** producers, and they are not
interchangeable. Knowing which one owns a cell is how you tell "the service is
down" from "nothing has looked at it".

| Producer | Covers | Runs | Scope |
|---|---|---|---|
| Reports | claimed versions | Switchyard, on deploy | `deployments:write` |
| In-process reconciler | **prod** observations | inside the switchyard container | n/a (internal) |
| Host prober (SERV-111) | **dev** observations | `delivery-prober.timer` on this box | `deployments:observe` |

### Why dev needs a producer on the host

The reconciler runs on `construct_net`; dev runs on `construct_dev_net`. The two
share nothing, which is what makes "dev cannot reach prod" true rather than
merely intended (SERV-106/107). So the reconciler covers prod and **structurally
cannot** cover dev — and bridging the networks to let it would undo a deliberate
security boundary in order to populate a status page.

The host can reach both: dev publishes on `127.0.0.1`. So the probe runs here and
posts inward. Switchyard never crosses the boundary; it receives.

`dev` is seeded `probe_mode: external`, which is what makes an outside writer
legal at all — the ingest refuses probe results aimed at an `internal`
environment, so a misconfigured prober cannot fight the reconciler for prod.

### The scope split is the point

The prober's token carries `deployments:observe` and **not**
`deployments:write`. A report is a claim; an observation corroborates it. The
matrix's `claimed_not_confirmed` state only means something if corroborating is
the harder of the two — a prober that could also report would be able to confirm
its own claims. `scripts/mint-prober-token.sh` asserts the granted scopes rather
than trusting them, because the server defaults to `admin` when `scopes` is
omitted, so a typo in the field *name* mints a working admin token silently.

### One cron, however many producers

SWY-194's container-inspect collector is a second host-side producer for the same
ledger. It attaches as another `ExecStart` on `delivery-prober.service`, sharing
the timer, the `EnvironmentFile` and the one observe-scoped token. It does **not**
get its own timer: two host jobs with two configs posting to one ledger is how
the two disagree about what dev is running with nothing to say which was stale.
`scripts/probe-delivery.sh` takes the in-image script path as `$1` for exactly
this reason.

**But "runs on the host" does not imply "becomes a producer"** (SERV-128). The
obvious extension of the rule above — a host daemon needs a probe, the probe runs
on the host, so it is another `ExecStart` — is wrong, and signet is the case that
shows why. Two things block it:

- The unit posts under a single `PROBE_ENVIRONMENT` for all of its targets, and
  signet is not dev.
- `prod` is `probe_mode: internal`, and ingest **rejects an external probe result
  for an internal environment** with a 400 (`environment … is probed
  internally`). That guard exists so a misconfigured prober cannot fight the
  in-process reconciler over prod.

So a third `ExecStart` could only file signet under a tier it does not run in, or
justify a whole new environment column for one service.

The answer is that signet does not need a producer at all. It binds `172.17.0.1`
deliberately — its `Serve()` refuses to start if the docker-bridge bind fails,
precisely so it cannot come up answering the host while refusing every container
— so the **in-process reconciler** can reach it like anything else on
`construct_net`. It is registered as an ordinary first-party service on port 4010
and observed in the prod column, with `extra_hosts: signet:host-gateway` on the
switchyard container making prod's `http://{service}:{port}` template resolve.

Nothing was added to the host, so the one-cron rule is untouched rather than
bent. The rule to carry forward is narrower than it first reads: **a host-side
producer is for what the reconciler structurally cannot reach** — which is the
dev tier, on a disjoint network — not for everything that happens to run outside
a container.

### What the prober can see today

The whole dev tier — `switchyard`, `argosy`, `lyceum`, `purser` — since SERV-140.

**"Since SERV-140" means configured, not applied.** `PROBE_TARGETS` is rendered
into `/etc/delivery-prober/prober.env` by the `delivery_prober` role, and
`deploy.yml` rsyncs `scripts/**` without ever running ansible — so merging a
change to that role leaves the box probing whatever it probed before, with git
reading done. It takes `ansible-playbook ansible/site.yml --tags
delivery_prober` (the untagged sops `fail` pre-task is skipped on a tagged run,
so a host without the age key can apply it by supplying
`delivery_prober_token`). `make probe-status` shows the last run and
`journalctl -u delivery-prober` reports `targets=N` on every tick, which is the
cheapest way to tell which state the host is actually in.

That gap is worth naming because it is the SERV-140 shape one layer up: three
commented-out lines were at least *visible* as unfinished, and an applied-vs-
merged divergence is not visible anywhere.

For most of this design's life it was `switchyard` alone. That was never a
schedule limitation: the other three sat commented out in
`ansible/roles/delivery_prober/defaults/main.yml`, one line each, behind three
blockers. All three closed in other tickets, none of them came back here to
uncomment a line, and the dev column showed one cell out of four for weeks after
it could have shown four. The blockers, and what closed each:

- **argosy** answered `/healthz` with plain-text `ok`, which both probers
  classified as `unreachable` — a healthy argosy rendering as down. Its version
  lived at `/api/v1/ping`, which is what `health_path` exists to point at, but it
  could not self-register: registering needs a clean probe and a clean probe
  needed the `health_path` that registration would set. **SWY-292** broke the
  deadlock by classifying on content type rather than parseability — only markup
  means something in *front* of the service answered — and argosy has since
  adopted the SWY-192 shape on `/healthz` anyway. Either alone would have done.
- **lyceum** and **purser** answered `{status, service}` with no version: an
  honest `no_version`. **SERV-128**'s per-service PRs landed the health contract;
  lyceum reports a real semver and purser reports the literal `dev` for an
  unreleased build.
- **Registering any of them would have painted three *prod* cells red**, because
  the reconciler probes the environment × service cross-product using prod's
  `host_template` — then the literal `http://{service}:4002`, switchyard's port
  and nobody else's — and `service_environments.host_override` has no writer.
  **SWY-294** replaced the template with `http://{service}:{port}`, and
  `resolveProbeUrl` returns null rather than a failure for a service with no
  port, so a registration is at worst inert. `host_override` still has no writer
  and no longer needs one.

Two consequences worth stating, because both look like bugs and are not:

- **`version: "dev"` is recorded verbatim, and reads as drift.** `deriveDrift`
  does not parse semver — this estate pins bare shas as legitimate versions, so a
  semver comparison would decide an unreleased build has no drift. purser and
  argosy therefore show drifted against prod, which is exactly true.
- **A dev rebuild that leaves `version` at `dev` is still a new row.** The
  ingest's unchanged check compares version, digest *and* sha.

The infrastructure containers in the dev project — `cf-access-guard-dev`,
`traefik-dev`, `postgres-dev`, `cloudflared-dev` — are deliberately absent.
`postgres-dev` has no HTTP health endpoint at all, so tier A cannot describe it.
If they belong on the matrix that is tier B (SWY-194) work.

### A dead prober is not yet visible

The unit lands in `failed` if a probe result cannot be recorded — `make
probe-status` shows both the timer and the last run. But a timer that was never
installed, or a token that expired, leaves the page confident and stale: the
cells keep their last observed version and nothing reads a frozen `last_probe_at`
as a signal. That is the SWY-128 shape, and the real fix is environment-level
observer freshness in the matrix itself (**SWY-285**), which this ticket unblocks
by making a prober exist to die.

## Feature toggles (stretch)

Lives in Switchyard: a `feature_flags` table (key, description, per-environment state,
optional rollout percentage), served by a cached `GET /v1/flags?env=`.

The important design detail is a **flag → ticket FK**. Every flag has an owner and a
removal ticket, which is what keeps a flag system from silently becoming permanent dead
config. Build this *after* the promotion path works — flags earn their keep once you
ship often enough to need release decoupled from deploy.

## Blocking security item

A host-exposed service in the pipeline's path has an authentication weakness that
becomes load-bearing the moment a verifier agent is driving deployments.

Detail is deliberately not recorded in this public repo while the service is still
running — see **IDEA-19** and **SERV-73** in Switchyard. Resolved outright by
**SERV-82**, which decommissions the service rather than fixing it.

## Sequencing

| # | Work | Notes |
|---|---|---|
| 0 | **Hygiene** | kill orphaned processes, resolve the two-config-file compose identity, pin image tags, scope watchtower to third-party images via `WATCHTOWER_LABEL_ENABLE` |
| 1 | `environments` + `deployments` + version-matrix view | reuses existing migration / event / rule plumbing |
| 2 | Dev compose project + `dev.` Traefik tier + Signet env scoping | |
| 3 | Servo-Signal auth | independent of the rest; do it early |
| 4 | Contract tests (Purser triangle), then e2e | the only item that is real engineering rather than wiring — timebox it |
| 5 | Verified status + verifier agent | no schema migration needed |
| 6 | `promote.yml` + GitHub Environment gate | |
| 7 | Feature flags | |

Step 0 is not optional. An environment model built on a box where the running set is
not declared anywhere will encode the confusion rather than resolve it.

## Open questions for the deep dive

1. **Dev topology** — second compose project on this box (recommended) vs. a second
   machine. A second box doubles the ansible and Cloudflare surface for a lab.
2. **Scope of dev** — all services, or only those with real cross-service coupling
   (switchyard, lyceum, purser, argosy)? Running 27 services twice on one box is a
   resource question, not just a config one.
3. **Auto-promote allowlist** — which services earn it, and on what evidence?
4. **Contract-test boundary** — how far past the Purser triangle before we stop?
5. **Watchtower** — scope it to third-party images, or drop it entirely now that
   deploys would be version-pinned?
6. **Host-process dev loops** — containerize the argosy / switchyard dev servers, or
   accept host processes and just make them visible in the matrix?

## The promote gate (SERV-197)

`promote.yml`'s `route` job picks the environment the run waits on:

| Run | Environment | What passes it |
|---|---|---|
| Promote of `lyceum` or `switchyard` | `production-promote` | Switchyard's App rule, or a required reviewer |
| Promote of any other service | `production-reviewed` | a required reviewer |
| Rollback of any service | `production-rollback` | a required reviewer |

- **The rules live in one place**, `tools/promote-gate-app/src/gate.ts`. After the gate, the
  workflow checks that the environment is the right one and really has its protection, and
  stops before writing anything if not.
- **Only the services Switchyard's gate page can request use the App.** The page needs a dev
  tier that reports a version, and today only those two have one (SWY-598). Any other
  service on the App would have no ordinary way to be promoted. When one becomes
  requestable, add it to `APP_GATED`.
- **The App's id is written into `gate.ts`.** If the App is recreated, the check refuses
  App-gated promotes until a PR changes the id.
- **Turning the App off is a settings change.** On `production-promote`, add a required
  reviewer and disable the App rule; no code changes. Do this when Switchyard is down and
  the promote you need is the one that fixes it.

**Rollbacks do not depend on Switchyard**, because it may be what broke. In exchange, a
rollback must go backwards: `rollback.ts` compares the requested version with the current
pin and refuses a newer one.

- `1.14` to `1.14.2` is allowed, since naming an exact patch is how a bad patch is undone.
  The check reads the pin, not the running image, so it cannot tell whether that patch is
  newer than the one running.
- A commit sha, on either side, is refused. If the current pin is not a version, run a
  `promote` naming the version you want; for lyceum and switchyard, turn the App off first.
- Promotes and rollbacks queue separately, so a promote waiting at its gate does not hold up
  a rollback. If the two collide, the later push fails and changes nothing. Re-run a failed
  rollback. **Do not re-run a failed promote of the same service**: it would put back the
  version you just left.

## Why `promote.yml` pushes with a PAT (moved from `CLAUDE.md`, SERV-317)

It needs **two** things, and asserts both rather than failing obscurely: the run's
environment must have its gate (see "The promote gate"), and `PROMOTE_PUSH_TOKEN` must
exist on that environment.
**The push to `main` needs a PAT and cannot use `GITHUB_TOKEN`.** `main` is
protected by the `Protect Main` *ruleset* — not classic branch protection, which is
why `branches/main/protection` returns 404 and it looks unprotected — and that
ruleset's only bypass actor is the **admin** repository role. `GITHUB_TOKEN` acts as
the `github-actions[bot]` app installation, holds no repository role, and its push
is rejected with GH013. **Adding GitHub Actions to the bypass list is not possible
here**: `Integration` bypass actors must belong to an organization and this repo is
owned by a user, so the picker omits it and the API returns
`422 … must be part of the ruleset source or owner organization`. A PAT
authenticates as the admin user and bypasses via the existing entry, so no ruleset
change is involved. One consequence: a PAT-authored push **does** fire `deploy.yml`
on its own, where a `GITHUB_TOKEN` one would not — so `promote.yml` must never also
dispatch `deploy.yml`, or every promote runs two concurrent deploys of the same
commit.

## A host daemon the reconciler can already reach is not a producer (SERV-128)

Moved from `CLAUDE.md`, SERV-317. Complements "One cron, however many producers" above.

**A host daemon the reconciler can already reach is NOT a producer, and signet
is the case that settles it** (SERV-128). The obvious reading of the rule above
is that anything on the host becomes another `ExecStart`; for signet that is
wrong twice over. The prober posts under one `PROBE_ENVIRONMENT` for the whole
unit, and signet is not dev — while `prod` is `probe_mode: internal`, so ingest
**400s** an external probe result for it (`environment … is probed internally`).
A third `ExecStart` could therefore only file signet under a tier it does not
run in, or need a whole new environment column. Meanwhile signet binds
`172.17.0.1` deliberately — its `Serve()` refuses to start if the docker-bridge
bind fails, precisely so it cannot come up answering the host while refusing
every container — so the in-process reconciler can simply probe it. It is
registered as an ordinary first-party service on port 4010 and observed in the
**prod** column, with `extra_hosts: signet:host-gateway` on the switchyard
container making prod's `http://{service}:{port}` template resolve. No new cron,
no new environment, and the one-cron rule is untouched because nothing was
added to the host at all. The per-pair `host_override` column looks like the
intended seam for this and is not usable: no API writes it, and its row does not
exist until after the first probe has already been recorded at the wrong address.
**Its token carries `deployments:observe` and never `deployments:write`.** A
report is a claim, an observation corroborates it, and
`claimed_not_confirmed` only means something if corroborating is the harder of
the two — a prober that could report would confirm its own claims. Mint it with
`scripts/mint-prober-token.sh`, which **asserts** the granted scopes: the server
defaults to `admin` when `scopes` is omitted, so a typo in the field *name*
mints a working admin token and nothing ever surfaces it.
The prober script itself is **not vendored here** — it lives in switchyard's
`server/scripts/` and is run out of the image the live switchyard container is
already using, so prober and ingest are always the same build. That is also why
`scripts/**` is a `deploy.yml` path trigger: the unit executes
`$DEPLOY_ROOT/scripts/probe-delivery.sh`, so a wrapper fix that never deploys
leaves the box running the old copy.
**Adding a target requires the service to exist in Switchyard's inventory
first.** A probe that got no usable answer deliberately does not auto-register
one (SWY-284) — "down" and "misspelled" are indistinguishable from outside — so
