.PHONY: network up down recreate force-recreate drift-check workflow-size base-images-check base-images-test base-images-typecheck architecture-maps-typecheck architecture-maps-test health-check healthcheck-coverage healthcheck-coverage-test healthcheck-coverage-typecheck delivery-report-test delivery-report-typecheck promote-gate-app-test mcp-gateway-check mcp-gateway-test runner-node-path init-runner-test runner-oom-recovery runner-oom-recovery-test assert-healthy-test edge-auth-check edge-auth-test versions assert-tokens assert-env-keys env-ownership-check promote-dispatch-check chronicle-upstream-check deploy-scope probe-delivery probe-status db-up db-shell db-check db-init deploy-root \
        dev-root dev-network dev-bootstrap dev-up dev-down dev-recreate dev-force-recreate dev-pull dev-ps dev-logs \
        dev-db-init dev-db-shell dev-parity dev-verify-isolation dev-health-check dev-versions dev-assert-tokens dev-assert-env-keys dev-env-ownership-check \
        dev-edge-status dev-edge-on dev-edge-down dev-build-guard dev-edge-auth-check \
        wiki-fetch wiki-fetch-local wiki-generate wiki-build wiki-test wiki-serve \
        lint-gate lint-gate-install lint-gate-status lint-gate-test lint-gate-uninstall \
        comfy-file comfy-bootstrap comfy-build comfy-up comfy-down comfy-recreate comfy-ps comfy-logs comfy-health comfy-gpu comfy-preflight \
        backup-test backup-status \
        plimsoll-sandbox-check plimsoll-sandbox-test plimsoll-llm-seed plimsoll-llm-seed-test satlink-edge-rollout-test traefik-access-log-rollout-test plimsoll-llm-isolation plimsoll-llm-canary mcp-tools journald-check journald-check-test journald-logging-rollout-test owner-only-check-test

# The live stack is deployed from a fixed path, not from whatever checkout you
# happen to be standing in (SERV-76). Every target below targets that path
# explicitly, so `make recreate svc=x` acts on the running stack from anywhere —
# including from a working copy whose docker-compose.yml you have edited but not
# yet deployed. That is deliberate: the deploy root is what is live, and pushing
# to main is what changes it.
#
# Override for a non-standard host: make recreate svc=argosy DEPLOY_ROOT=/srv/cs
DEPLOY_ROOT ?= /opt/construct-server
COMPOSE = docker compose -f $(DEPLOY_ROOT)/docker-compose.yml --project-directory $(DEPLOY_ROOT)

# Fail with a useful message rather than compose's "no configuration file provided".
deploy-root:
	@test -f "$(DEPLOY_ROOT)/docker-compose.yml" || { \
	  echo "No docker-compose.yml at DEPLOY_ROOT=$(DEPLOY_ROOT)."; \
	  echo "The stack deploys from a fixed path (SERV-76). Bootstrap the host with"; \
	  echo "  ansible-playbook ansible/site.yml"; \
	  echo "or point this at another root: make <target> DEPLOY_ROOT=/path/to/root"; \
	  exit 1; \
	}

# Scope a single-service action to that service (SERV-63). Compose otherwise reaches
# into `depends_on`, so an action aimed at one container can recreate the shared
# postgres and bounce every service on the box. Only applies when svc= is named;
# pass deps=1 for a genuine cold start, where the dependencies do need to come up.
# 0/no/false are treated as "keep it scoped" — Make's $(if) is a non-empty test, so
# without filtering them out `deps=0` would read as "yes, bring dependencies up".
# DEPS_ON is the single truthiness test, so every target agrees on what deps= means.
DEPS_ON = $(filter-out 0 no false,$(deps))
NO_DEPS = $(if $(svc),$(if $(DEPS_ON),,--no-deps))

# Create the construct_net Docker bridge network (required before starting the stack)
network:
	docker network create construct_net 2>/dev/null || echo "construct_net already exists"

# Start the full stack
up: deploy-root network
	$(COMPOSE) up -d

# Stop the full stack
down: deploy-root
	$(COMPOSE) down

# Recreate service(s) so docker-compose.yml edits (mounts/env/image) take effect.
# ALWAYS use this after editing the compose — NEVER `docker restart`, which silently
# keeps the old container spec (see SERV-8 / the /media-ssd drift incident).
# Usage: make recreate                   (recreate any drifted service across the stack)
#        make recreate svc=argosy        (recreate a single service, and only that one)
#        make recreate svc=argosy deps=1 (cold start: bring its dependencies up too)
recreate: deploy-root network
	$(COMPOSE) up -d $(NO_DEPS) $(svc)

# Recreate a container whose spec did NOT change — e.g. to re-read an env_file whose
# contents changed but whose path didn't, which compose does not always see as drift.
# Always scoped: --force-recreate is the flag that propagates into depends_on, so this
# target hardcodes --no-deps and accepts neither an empty svc= nor deps=. Both would
# reconstruct the SERV-63 command, which force-recreated the shared postgres.
# Usage: make force-recreate svc=purser
force-recreate: deploy-root network
	@test -n "$(svc)" || { \
	  echo "force-recreate requires svc=<name> — unscoped, it would recreate every container in the stack."; \
	  echo "To rebuild the whole stack deliberately: docker compose up -d --force-recreate"; \
	  exit 1; \
	}
	@test -z "$(DEPS_ON)" || { \
	  echo "force-recreate does not accept deps= — it would force-recreate every dependency of"; \
	  echo "$(svc), including the shared postgres. That is the SERV-63 command verbatim."; \
	  echo "For a cold start, bring dependencies up unforced: make recreate svc=$(svc) deps=1"; \
	  exit 1; \
	}
	$(COMPOSE) up -d --no-deps --force-recreate $(svc)

# How close is any workflow's largest `run:` block to GitHub's 21,000-character
# expression cap? (SERV-136) Over it, GitHub refuses to LOAD the workflow: every run
# dies before a job is created, named after the file path, with no log. Shell comments
# inside the block count toward the limit and actionlint does not model it, so this is
# the only local way to see it coming. Run it after editing any workflow.
# Usage: make workflow-size
workflow-size:
	./scripts/check-run-expression-size.sh

# Fail on a first-party base image that is past end-of-life or floating (SERV-170). The
# default sweep reads every Dockerfile on every first-party repo's default branch through
# `gh api` and checks each FROM against endoflife.date — the same thing base-images.yml
# does every Monday. `dir=` checks local checkouts instead, which is the form to run
# before pushing a Dockerfile change. Exit 2 (not 0) when endoflife.date is unreachable.
# Run here, outside CI, it prints every repo in full; in CI the log is public, so private repos
# are counts only (SERV-350) and this is how the operator gets the detail.
# The program is TypeScript under tools/base-images/ (SERV-357) and needs Node 24 or later on
# PATH, nothing installed. It is not under scripts/, so it is not synced to the deploy root:
# run this from a checkout.
# Usage: make base-images-check                (the estate, as GitHub has it)
#        make base-images-check dir=~/projects (every Dockerfile under a tree)
base-images-check:
	@if [ -n "$(dir)" ]; then node tools/base-images/src/check.ts --dir "$(dir)"; \
	else node tools/base-images/src/check.ts --estate docker-compose.yml; fi

# Prove the base-image check still FAILS on an EOL tag, a floating tag and an unmapped
# image, against a fixture policy. A guard that cannot fail is indistinguishable from a
# clean estate; base-images.yml runs this before the real sweep for the same reason. It runs
# the program's whole suite: the check's cases, the privacy filter and the redaction, the
# publisher's refusals and lease, the sweep wrapper's exit handling and the workflow's
# structure (SERV-294, SERV-350, SERV-357).
base-images-test:
	@node tools/base-images/src/check.ts --self-test

# Type-check the base-image program. It has no runtime dependencies; the checker is the only
# thing installed, with scripts off. Run by base-images.yml before the tests.
base-images-typecheck:
	@npm ci --prefix tools/base-images --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/base-images --silent typecheck

# Type-check the architecture-map package (SERV-356): same shape as base-images-typecheck, the
# checker the only thing installed, scripts off. Run by architecture-maps.yml.
architecture-maps-typecheck:
	@npm ci --prefix tools/architecture-maps --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/architecture-maps --silent typecheck

# The architecture-map package's tests: the real scripts/architecture-map-check.sh over fixture
# repos (no network), and the workflow's structure. Needs Node 24 or later, git and jq on PATH.
architecture-maps-test:
	@npm run --prefix tools/architecture-maps --silent test

# Detect containers running a stale spec vs docker-compose.yml (SERV-8 guardrail).
# Usage: make drift-check            (check every service)
#        make drift-check svc=argosy (check a single service)
drift-check:
	DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/check-compose-drift.sh $(svc)

# Fail if any container is unhealthy, and list the ones with no healthcheck at all
# (SERV-102). deploy.yml runs the same script as a post-deploy gate; this is the local
# way to ask "is the stack actually up", which `docker compose ps` does not answer.
# Usage: make health-check                (whole stack)
#        make health-check svc=switchyard (one service)
#        make health-check failed_out=/abs/path (also write the broken services' names there)
health-check:
	DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/assert-healthy.sh $(if $(failed_out),--failed-out $(failed_out)) $(svc)

# assert-healthy.sh against a scripted docker and a virtual clock: that it passes a healthy
# stack and still goes red over a broken one, and (SERV-566) that --failed-out names exactly
# the broken services over a mock docker. Needs no daemon.
# Usage: make assert-healthy-test
assert-healthy-test:
	@./scripts/test/test-assert-healthy.sh
	@./scripts/test/test-assert-healthy-failed-out.sh

# SATL-130: fail on a container that has neither a Docker health state nor a
# `construct.unprobed: "<reason>"` label, over the construct-server, construct-server-dev
# and argosy-acquisition projects, stopped containers included. Read-only. Exit 1 names the
# uncovered containers; exit 2 (not 0) when Docker is unreadable, an inspect fails or a
# project has no containers. make reports either failure as its own exit 2; run the program
# with node where the two must be told apart. Not a deploy gate. The program is tools/healthcheck-coverage/
# (Node 24, nothing to install), not synced to the deploy root: run this from a checkout.
healthcheck-coverage:
	@node tools/healthcheck-coverage/src/check.ts

# The program's tests, over a mock docker CLI (no daemon). Needs Node 24 or later on PATH.
healthcheck-coverage-test:
	@npm run --prefix tools/healthcheck-coverage --silent test

# Same shape as base-images-typecheck. Run by healthcheck-coverage.yml before the tests.
healthcheck-coverage-typecheck:
	@npm ci --prefix tools/healthcheck-coverage --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/healthcheck-coverage --silent typecheck

# SERV-567: which services a FAILED deploy run may report to the delivery ledger. The program is
# tools/delivery-report/ (Node 24, nothing to install to run it), called by the resolve step of
# deploy.yml and deploy-dev.yml. The tests run it, and those two steps' `run:` blocks, over a stub
# delivery-reportable.sh: nothing here reaches the ledger or compose. Not synced to the deploy root.
delivery-report-test:
	@npm run --prefix tools/delivery-report --silent test

# Same shape as healthcheck-coverage-typecheck. Run by delivery-report.yml before the tests.
delivery-report-typecheck:
	@npm ci --prefix tools/delivery-report --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/delivery-report --silent typecheck

# Type-check and tests for tools/promote-gate-app: the checks promote.yml runs (SERV-197) and
# the tool that stores the promote-gate GitHub App's variables in Signet (SERV-413). Run by
# promote-gate-app.yml; touches no GitHub or vault.
promote-gate-app-test:
	@npm ci --prefix tools/promote-gate-app --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/promote-gate-app --silent typecheck
	@npm run --prefix tools/promote-gate-app --silent test

# No estate MCP has a public address of its own; heitan is the one gateway (PRINCIPLES.md §2,
# SERV-539). Reads the Traefik and compose files in this checkout, nothing live. Run by
# mcp-gateway.yml on every PR that touches them.
mcp-gateway-check:
	@npm ci --prefix tools/mcp-gateway --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/mcp-gateway --silent check

# Type-check it, and prove it still goes red on a planted MCP router.
mcp-gateway-test:
	@npm ci --prefix tools/mcp-gateway --ignore-scripts --no-audit --no-fund --loglevel=error
	@npm run --prefix tools/mcp-gateway --silent typecheck
	@npm run --prefix tools/mcp-gateway --silent test

# SERV-135: which node do the self-hosted runners run? Each runner's `.path` is
# captured from the shell that ran config.sh, and an fnm shell writes a tmpfs
# multishell directory that dies on reboot — after which node falls through to the
# EOL system v18. This pins every ~/runners/*/.path to fnm's `default` alias and
# reports the LIVE listener PATH beside the file, since runsvc.sh reads it only at
# start. Re-run the bare form after a reboot; it should not change.
# Usage: make runner-node-path            (check every runner; exit 1 on any defect)
#        make runner-node-path fix=1      (rewrite every .path, then check)
#        make runner-node-path restart=1  (restart idle runners on an old .path; sudo)
runner-node-path:
	./scripts/runner-node-path.sh $(if $(restart),--restart,$(if $(fix),--fix))

# SERV-530: scripts/init_runner.sh against stand-ins for gh, config.sh, svc.sh and systemctl.
# The script itself is run by the operator, with sudo: docs/runner.md.
init-runner-test:
	@./scripts/test/test-init-runner.sh

# SERV-569: do the runners survive a job running out of memory? Installing it needs sudo:
# sudo scripts/runner-oom-recovery.sh --fix (docs/runner.md).
runner-oom-recovery:
	@./scripts/runner-oom-recovery.sh

# Real systemd and real OOM kills, on stand-in runners. About a minute.
runner-oom-recovery-test:
	@./scripts/test/test-runner-oom-recovery.sh

# The SERV-58 push gate: run this repo's own format/lint checks the way the pre-push hook
# would. Useful on its own, and the fastest way to see what the gate sees.
# Usage: make lint-gate            (check this repo)
#        make lint-gate dir=~/projects/argosy
#        make lint-gate explain=1  (list the units found, run nothing)
lint-gate:
	@./scripts/lint-gate.sh $(if $(explain),--explain,--check) $(if $(dir),$(dir),.)

# Install the gate at the USER level, covering every repo on this box (SERV-58). Copies
# the script to ~/.claude/hooks/ and registers one PreToolUse hook in
# ~/.claude/settings.json, merging rather than replacing. Idempotent — re-run it after
# pulling a change to lint-gate.sh.
lint-gate-install:
	@./scripts/install-lint-gate.sh

# Is the gate installed, and does the installed copy still match this checkout? The copy
# is deliberate (see install-lint-gate.sh), so drift is possible and this is how it
# surfaces — the same shape as check-compose-drift.sh.
lint-gate-status:
	@./scripts/install-lint-gate.sh --check

# Prove the gate still blocks. It fails open by design, so a gate that has quietly stopped
# working looks identical to a clean tree; this builds a knowingly-misformatted fixture
# repo and asserts the answer is "no".
lint-gate-test:
	@./scripts/check-lint-gate.sh

lint-gate-uninstall:
	@./scripts/install-lint-gate.sh --uninstall

# Fault-injection suite for the nightly Postgres backup producer (SERV-43).
# Runs scripts/backup-nightly.sh for real, against a mock docker/tailscale and
# scratch state/data dirs — never against a real container, real Postgres, or
# the real append-only receiver. See scripts/backup-test.sh for what each case
# proves and why the append-only proof itself deliberately isn't one of them.
backup-test:
	@./scripts/backup-test.sh

# Did last night's backup actually happen, and did it land everywhere it was
# supposed to — not just "is the timer enabled" (SERV-214). Reads state.json
# directly; never touches the lock or triggers a run.
backup-status:
	@./scripts/backup-status.sh

# Assert the ORIGIN rejects a spoofed Host (SERV-106), rather than merely being hard to
# reach (SERV-107). Two halves: a config check that every router on the `internal`
# entrypoint carries the cf-access-jwt middleware and that the AUD map matches, and a live
# probe from the host — which reaches container ports whether or not they are published.
# The live half also asks Cloudflare, over the public path, whether an Access application
# covers each gated host (SERV-171) — so it needs outbound network as well as the stack.
# deploy.yml runs the same script as a post-deploy gate.
# Usage: make edge-auth-check                  (config + live; needs the stack up)
#        make edge-auth-check config_only=1    (config only, e.g. from a laptop)
edge-auth-check:
	./scripts/check-edge-auth.sh $(if $(config_only),--config-only)

# Prove the edge check still goes RED on a host with no Access application, on an audience
# that differs from the map, and on an unreachable edge (SERV-171). Runs the real script
# against stub docker/curl: that state cannot be produced on the real edge without breaking
# prod, and a check for it that has quietly stopped working looks like a clean edge.
edge-auth-test:
	@./scripts/check-edge-auth-test.sh

# PAQ-30: check 13 of check-edge-auth.sh goes red on a wider route for an owner-only host.
owner-only-check-test:
	@./scripts/test/test-check-owner-only-hosts.sh

# Report what the stack is actually running: image ref, resolved digest, and the COMMIT
# each image was built from (SERV-97). Read the revision column, not the digest — the
# publish workflow builds the same source twice seconds apart, so two digests from one
# commit is normal and comparing them invents drift that is not there (SERV-88).
# Usage: make versions            (whole stack)
#        make versions svc=purser (one service)
versions:
	DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/report-versions.sh $(svc)

# The same shape check against PROD's rendered environment (SERV-118). Since SERV-124 it
# is also a GATE in deploy.yml, run after the render and before anything pulls, builds or
# recreates — so this target is the local rehearsal of a check the deploy now enforces,
# not a diagnostic prod is exempt from.
#
# This comment previously said the opposite, and justified it with "prod's copy is
# Signet-managed, so the hand-written-secret failure mode that hit dev is not reachable
# the same way". That argument is retired, not merely outvoted: `signet render --check`
# compares key SETS, not values, so a vault seeded from a stale file renders the stale
# value and reports success — which is precisely how the bad dev token was installed.
# Vault management protects against a hand-EDITED value and does nothing about a WRONG
# one. Run this after touching PROD_ENV_FILE, and after any `signet sync`.
# Usage: make assert-tokens
assert-tokens:
	DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/assert-token-shapes.sh

# Does the rendered prod .env hold every key in required-env-keys.txt, with a value?
# (SERV-173) The token check above judges VALUES; this one asks about PRESENCE, which
# is the question a `${KEY:-}` default in compose makes unanswerable from anywhere
# else — LYCEUM_BINDERY_API_KEY reached the container empty four times through green
# deploys. deploy.yml runs the same script as a pre-pull gate. `vault=1` asks the vault
# what the NEXT deploy will carry instead of reading the deployed file, which is the
# form to use straight after `signet set` + `target add-key` + `signet sync`, before
# the deploy that renders it. Names only; it never prints a value.
# Usage: make assert-env-keys            (the deployed file)
#        make assert-env-keys vault=1    (what the vault will deliver)
assert-env-keys:
	DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/assert-env-keys.sh $(if $(vault),--vault,)

# Ask the vault whether it claims anything git or a deploy already owns (SERV-94): a
# versions.env pin delivered through PROD_ENV_FILE, or a file target on a path
# deploy.yml rewrites. Both were true of this project — the orphaned file target since
# SERV-76 on 2026-08-08, the duplicated pins since SERV-96 on 2026-08-15 — and neither
# showed up anywhere, because render-env.sh strips the pins and a losing writer leaves
# no trace. Run it after touching the vault — a `signet target add-key`, an `import`, a
# re-seeded render target — not on a schedule.
# Usage: make env-ownership-check
env-ownership-check:
	@./scripts/check-env-ownership.sh

# Does PROMOTE_DISPATCH_TOKEN actually work? (SERV-104) The credential that lets
# Switchyard's promote gate ask promote.yml for a promote instead of linking a human out
# to the Actions tab. Run it after minting or rotating that PAT — and do NOT substitute
# `signet sync`, which reports that a value was delivered and says nothing about whether
# the grant behind it took. SGNT-29 is that exact bug.
#
# The bare target is read-only and INCONCLUSIVE by construction: 'Actions: Read' and
# 'Actions: Read and write' are separate boxes on the PAT form and only a POST tells them
# apart. `dispatch=1` settles it by firing a real dispatch whose version NO REGISTRY CAN
# RESOLVE, so promote.yml refuses it before it writes anything — do not "improve" that
# into re-pinning the current version, which reads as safer and is a silent rollback
# whenever the checkout is stale (see the script header). CANCEL the run it creates:
# approving only makes it go red at the tag check, and a pending run holds the
# version-change-promote concurrency group in front of the next real promote. The default
# service, cook_book, waits on production-reviewed; PROBE_SERVICE=lyceum or switchyard waits
# on production-promote instead, where Switchyard's App holds it once that rule is on.
# `vault=1` reads what Signet holds instead of the deployed .env, and is the form to use
# straight after minting. `signet sync` writes the PROD_ENV_FILE environment secret; only
# a deploy renders that into $(DEPLOY_ROOT)/.env — so in between, the default form reports
# "not provisioned" for a token that is provisioned correctly, and the only other way to
# test a new grant would be to ship it first. It proves the value the vault WILL deliver,
# not what the container currently holds; run the default form again after the deploy.
# Usage: make promote-dispatch-check
#        make promote-dispatch-check vault=1
#        make promote-dispatch-check vault=1 dispatch=1
promote-dispatch-check:
	@DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/check-promote-dispatch.sh \
	  $(if $(vault),--from-vault,) $(if $(dispatch),--dispatch,)

# Can Chronicle actually reach Switchyard and Amber with what it was handed?
# (SERV-185 / CHRN-97) The failure mode of these two credentials is SILENCE: without
# them every reference Chronicle renders answers `unconfigured`, which is a true
# answer rather than an error, so nothing else in the stack reports it.
#
# `vault=1` reads what Signet holds instead of the deployed .env, and is the form to use
# straight after minting — `signet sync` writes the PROD_ENV_FILE environment secret, but
# only a deploy renders that into $(DEPLOY_ROOT)/.env, so in between the default form
# reports "not provisioned" for a credential that is provisioned correctly.
#
# It proves the credentials are ACCEPTED and that the Switchyard token's grant is
# create-only (SERV-227): a create naming a withheld field against a project key that
# does not exist is refused before anything is looked up or written. The exact scope
# list is asserted at mint time by mint-chronicle-token.sh.
# Usage: make chronicle-upstream-check
#        make chronicle-upstream-check vault=1
chronicle-upstream-check:
	@DEPLOY_ROOT=$(DEPLOY_ROOT) ./scripts/check-chronicle-upstream.sh \
	  $(if $(vault),--from-vault,)

# Run the delivery prober once, right now, exactly as the timer does (SERV-111). Reads
# the same /etc/delivery-prober/prober.env the unit does, so it proves the deployed
# credential rather than one you exported by hand. This is the fast way to answer "is the
# dev column stale because the prober is broken, or because dev has not moved?".
# Usage: make probe-delivery
probe-delivery:
	@test -r /etc/delivery-prober/prober.env || { \
	  echo "No readable /etc/delivery-prober/prober.env."; \
	  echo "Provision it:  ansible-playbook ansible/site.yml --tags delivery_prober"; \
	  echo "Mint its token: ./scripts/mint-prober-token.sh"; \
	  exit 1; \
	}
	@set -a; . /etc/delivery-prober/prober.env; set +a; \
	  $(DEPLOY_ROOT)/scripts/probe-delivery.sh

# Is the prober alive, and when did it last actually run? (SERV-111) `systemctl status`
# on the TIMER says only that the schedule exists; the failure that matters is the oneshot
# landing in `failed` while the timer keeps cheerfully firing it. Both are shown here.
probe-status:
	@systemctl list-timers delivery-prober.timer --all --no-pager || true
	@echo
	@systemctl status delivery-prober.service --no-pager --lines=20 || true

# What would deploying this commit range actually pull and recreate? (SERV-109) A promote
# or rollback commit touches versions.env and nothing else, and deploy.yml scopes that case
# to the services behind the pins that moved; every other deploy pulls the whole stack.
# Reads git and docker-compose.yml only — it touches neither the box nor the deploy root,
# so it answers "what will this do" BEFORE the merge rather than after.
# Usage: make deploy-scope                          (HEAD^..HEAD)
#        make deploy-scope base=main head=my-branch
deploy-scope:
	@./scripts/deploy-scope.sh $(or $(base),HEAD^) $(or $(head),HEAD) \
	  || echo "=> the whole stack would be pulled, for the reason above"

# Start only the postgres service
db-up: deploy-root network
	$(COMPOSE) up -d postgres

# Open a psql shell to the running postgres container
db-shell: deploy-root
	$(COMPOSE) exec postgres psql -U postgres

# Run init-db.sh against a running postgres (idempotent — safe to re-run).
#
# PIPED OVER STDIN RATHER THAN EXEC'D FROM THE MOUNT, and the difference is a
# silent no-op (SERV-172). docker-compose.yml mounts ./db/init-db.sh as a
# SINGLE FILE, and a single-file bind mount is bound to the inode it was
# created with. deploy.yml rsyncs ./db/ with -a, and rsync renames a temp file
# over the target — a new inode — so after a deploy that changed only this
# script, the container still serves the old one. Exec'ing the in-container
# path would then run the OLD script, provision nothing, and exit 0: no error
# to notice, and the exit code is the operator's only evidence it ran.
#
# Reading the host file makes the target independent of when the container was
# created. This is what deploy.yml:665 and the dev twin (dev-db-init) already
# do; prod's db-init was the odd one out. -T is required for the redirect.
db-init: deploy-root
	$(COMPOSE) exec -T -e POSTGRES_USER=postgres -e POSTGRES_DB=postgres postgres bash < $(DEPLOY_ROOT)/db/init-db.sh

# Verify databases and users were created correctly
db-check: deploy-root
	@echo "=== Databases ==="
	@$(COMPOSE) exec postgres psql -U postgres -c "\l" | grep -E "cook_book|switchyard"
	@echo ""
	@echo "=== User access: cook_book ==="
	@$(COMPOSE) exec postgres psql -U cook_book_user -d cook_book -c "SELECT 1 AS connected;"
	@echo "=== User access: switchyard ==="
	@$(COMPOSE) exec postgres psql -U switchyard_user -d switchyard -c "SELECT 1 AS connected;"

# ============================================================================
# ESTATE WIKI (SERV-101) — generated docs
# ============================================================================
# These act on this CHECKOUT, not on the deploy root: the wiki is built from
# source and published by deploy.yml, so there is nothing here to point at the
# live stack. `make wiki-serve` is the loop you want while working on the
# generator — it regenerates, then serves with hot reload.
#
# The build runs in a container for the same reason deploy.yml does: it pins the
# toolchain, so a host node upgrade cannot change what gets built, and it works on
# a box with no node at all.
#
# The DEBIAN image, not `node:22-alpine`, and the reason is git (SERV-159). An
# architecture map's `SRC` chips are verified against the pinned commit with
# `git cat-file` before archify will render, so both the fetch and the generate step
# need a git binary. Alpine ships none, and `apk add git` is not available to us
# here: the container runs `--user $(id -u)` so that what it writes into the mounted
# checkout is owned by the invoker, and that user cannot install packages. Adding it
# would also be a floating install of exactly the kind SERV-91 exists to stop.
# Note what this does NOT buy: `node:22` carries git in its base image, but it is a
# moving tag rebuilt on every 22.x patch and Debian refresh, so the git behind it
# changes with no edit here. That is the same "a stable-looking tag is not a pin"
# trap as `traefik:v3.3`. The argument for Debian is the `--user` one above, which
# stands on its own; SERV-91 is not satisfied by this image any more than it was by
# `node:22-alpine`.
WIKI_NODE_IMAGE ?= node:22
# Every flag has to precede the image name — docker treats the first argument after
# it as the container command, so a trailing `-e FOO` becomes an attempt to exec a
# binary called `-e`. WIKI_DOCS_TOKEN is passed here rather than at the call site
# for that reason; forwarding an unset variable is harmless.
WIKI_RUN = docker run --rm --user "$$(id -u):$$(id -g)" \
           -e HOME=/tmp -e npm_config_cache=/tmp/.npm -e WIKI_DOCS_TOKEN \
           -v "$(CURDIR):/repo" -w /repo/wiki $(WIKI_NODE_IMAGE)

# Cache each repo's CLAUDE.md/README.md from GitHub. Needs a token with contents
# read across the estate's repos — set WIKI_DOCS_TOKEN. Without one, use
# `make wiki-fetch-local`, which reads ~/projects instead.
wiki-fetch:
	$(WIKI_RUN) sh -c 'npm ci --no-audit --no-fund && npm run fetch'

# Same cache, filled from sibling checkouts. Faster, and picks up uncommitted
# edits — but it describes whatever is in those working copies, not what shipped.
wiki-fetch-local:
	cd wiki && npm run fetch:local

# Emit the Markdown corpus without building the site. The fast inner loop when
# changing an emitter: it is the corpus that matters, the site is a view of it.
wiki-generate:
	cd wiki && npm run generate

# Full static build, exactly as deploy.yml does it.
wiki-build:
	$(WIKI_RUN) sh -c 'npm ci --no-audit --no-fund && npm run build'

# Type check and generator tests, in the image the build uses (SERV-495). Generates
# first: the type check reads docs/.vitepress/sidebar.json, which is generated.
wiki-test:
	$(WIKI_RUN) sh -c 'npm ci --no-audit --no-fund && npm run generate && npm run typecheck && npm test'

# Local preview with hot reload on http://localhost:5173.
wiki-serve:
	cd wiki && npm run dev

# ============================================================================
# DEV ENVIRONMENT (SERV-77) — the `construct-server-dev` compose project
# ============================================================================
# Dev is a SEPARATE compose project with its own network, its own Postgres and
# its own deploy root. Every target below pins the project name, the compose file
# and the env file together, because getting any one of them wrong is precisely
# how dev and prod get confused for each other — and a bare `docker compose` in
# this repo resolves to the PROD file. Prefer these targets; do not hand-roll it.
#
# The dev secrets come from DEV_ENV_FILE (GitHub Environment `home-server-dev`),
# materialised at $(DEV_ROOT)/.env. Never point dev at the prod .env: SERV-77 is
# explicit about that, and a dev Purser holding prod credentials would provision
# real accounts in real services.
#
# `deploy-dev.yml` is what drives these in steady state (SERV-97) — it renders the .env
# from DEV_ENV_FILE + dev-versions.env, pulls, and calls dev-up. These targets remain the
# way a human does it locally, and the workflow calls them rather than restating the flags,
# which is the point of pinning the project/file/env-file triple in one place.
#
# Setting up a dev root BY HAND, without the workflow: after `make dev-bootstrap`, put your
# own .env at $(DEV_ROOT)/.env. It needs no DEV_*_TAG entries — the `:-latest` fallback in
# the compose file applies and dev floats, which is dev's normal state. To also apply the
# tracked pins, render it the way the workflow does:
#   ./scripts/render-env.sh $(DEV_ROOT)/.env dev-versions.env $(DEV_ROOT)/.env
DEV_ROOT ?= /opt/construct-server-dev
DEV_PROJECT = construct-server-dev

# THE DEV EDGE IS GATED ON ITS OWN CREDENTIAL (SERV-93).
#
# traefik-dev, cf-access-guard-dev and cloudflared-dev carry `profiles: [edge]`, so
# they are not started unless that profile is on. This is what turns it on, and the
# switch is deliberately the tunnel token itself rather than a flag someone has to
# remember: half of SERV-93 lives in the Cloudflare Zero Trust dashboard (a second
# tunnel, one Access application per dev hostname) and no file in this repo can
# create it. Until that half is done there is no token, so the edge does not start —
# rather than starting and crash-looping, which is what an empty TUNNEL_TOKEN does.
# Once DEV_ENV_FILE carries the token there is no second change to make.
#
# Tests PRESENCE, never the value, and prints neither. `..` rather than `.` so a
# `DEV_CLOUDFLARE_TUNNEL_TOKEN=` line reads as absent, which it is — an empty
# environment variable is not a value (CLAUDE.md).
#
# COMPOSE_PROFILES rather than `--profile`, because it reaches the scripts that build
# their own `docker compose` invocation. Specifically report-versions.sh and
# assert-token-shapes.sh, which read `compose config` — that IS profile-filtered, so
# without this they would silently under-report the edge. assert-healthy.sh is NOT
# affected: it enumerates with `compose ps -a`, which lists profile-disabled
# containers regardless (measured on compose v5.0.0, not assumed). Said precisely
# because an earlier draft of this comment claimed the health check had a coverage
# gap, and it does not — which would have sent the next reader hunting for one.
DEV_EDGE := $(shell grep -qsE '^DEV_CLOUDFLARE_TUNNEL_TOKEN=..' $(DEV_ROOT)/.env && echo 1)

# WHAT IS ACTUALLY RUNNING, which is a different question from the one above and the
# reason both exist. `DEV_EDGE` is INTENT — what the credential says should happen.
# This is REALITY.
#
# They come apart in one direction that matters: `docker compose up -d` with a profile
# OFF does not stop the containers that profile created. Measured on compose v5.0.0 —
# a profile-gated container stays `Up` and is not treated as an orphan. So removing the
# token turns the edge on-switch off and leaves the running edge exactly where it was:
# the tunnel still connected, the hostnames still served, and every check that keyed
# off intent alone quietly reporting "not deployed, nothing to assert" about a live
# origin. The auth assertion going silent over a serving edge is strictly worse than it
# never having existed.
#
# So: `dev-up` RECONCILES (see dev-edge-down), and `dev-edge-auth-check` keys off this
# rather than off the token — if something is serving, it gets probed.
DEV_EDGE_LIVE := $(shell docker ps --format '{{.Names}}' 2>/dev/null | grep -qxE 'traefik-dev|cf-access-guard-dev|cloudflared-dev' && echo 1)

DEV_PROFILES = COMPOSE_PROFILES=$(if $(DEV_EDGE),edge,)

DEV_COMPOSE = $(DEV_PROFILES) docker compose -p $(DEV_PROJECT) -f $(DEV_ROOT)/docker-compose.dev.yml \
              --project-directory $(DEV_ROOT) --env-file $(DEV_ROOT)/.env

dev-root:
	@test -f "$(DEV_ROOT)/docker-compose.dev.yml" || { \
	  echo "No docker-compose.dev.yml at DEV_ROOT=$(DEV_ROOT)."; \
	  echo "Bootstrap the dev root first:  make dev-bootstrap"; \
	  exit 1; \
	}
	@test -f "$(DEV_ROOT)/.env" || { \
	  echo "No .env at DEV_ROOT=$(DEV_ROOT) — dev has no secrets to start with."; \
	  echo "Materialise it from the DEV_ENV_FILE environment secret, or for a"; \
	  echo "local-only dev run copy .env.dev.example there and fill it in."; \
	  echo "Do NOT copy the prod .env (SERV-77)."; \
	  exit 1; \
	}

# The dev network is external and belongs to the dev project alone. NOTHING from
# the prod project should ever be attached to it — an earlier revision of SERV-77
# put Traefik on both so it could route dev. hostnames, and that handed every dev
# container an unauthenticated route into prod Switchyard and Lyceum: back then the
# internal entrypoint had no source restriction and those routers had no auth
# middleware. Both have since been fixed (SERV-107, SERV-106), so a dev container on
# a shared Traefik would now be refused rather than served — but the network stays
# separate regardless. `make dev-verify-isolation` fails if anything foreign joins.
# Giving dev its own edge, with its own Access applications, is SERV-93.
dev-network:
	docker network create construct_dev_net 2>/dev/null || echo "construct_dev_net already exists"

# Copy the dev stack files into the dev deploy root. Mirrors what deploy.yml does
# for prod (SERV-76) — the running project is bound to a fixed path, not to a
# checkout that CI or a human may move underneath it.
dev-bootstrap: dev-network
	@mkdir -p "$(DEV_ROOT)" 2>/dev/null || { echo "Cannot create $(DEV_ROOT) — run: sudo install -d -o $$(id -un) -g $$(id -gn) $(DEV_ROOT)"; exit 1; }
	rsync -a docker-compose.dev.yml dev-versions.env dev-required-env-keys.txt Makefile "$(DEV_ROOT)/"
	@# rsync creates only the LAST component of a destination path, so the two
	@# nested syncs below need their parent directories to exist first (SERV-93).
	mkdir -p "$(DEV_ROOT)/config" "$(DEV_ROOT)/services" "$(DEV_ROOT)/pkg"
	rsync -a --delete ./db/ "$(DEV_ROOT)/db/"
	rsync -a --delete ./scripts/ "$(DEV_ROOT)/scripts/"
	rsync -a --delete ./config/traefik-dev/ "$(DEV_ROOT)/config/traefik-dev/"
	rsync -a --delete ./services/cf-access-guard/ "$(DEV_ROOT)/services/cf-access-guard/"
	@# The guard's build reads pkg/cfaccess as a named build context (SERV-131), and
	@# DEV_COMPOSE runs with --project-directory $(DEV_ROOT), so the context path is
	@# resolved against the dev root rather than this checkout. Without this sync it
	@# resolves to a directory that does not exist.
	rsync -a --delete ./pkg/cfaccess/ "$(DEV_ROOT)/pkg/cfaccess/"
	@echo "Dev root ready at $(DEV_ROOT). Put the dev .env there, then: make dev-up"

# Bring the dev stack up. Safe to re-run; recreates only what drifted.
#
# Deliberately three steps rather than one `up -d`. `depends_on: service_healthy`
# only waits for Postgres to accept connections — it says nothing about whether
# the per-service DATABASES exist, and they are created by init-db.sh afterwards.
# A single `up -d` on a cold dev root therefore starts every service against a
# server with no database for it, and they crash-loop until something runs the
# init: measured at 10 restarts each before this ordering was added.
#
# Prod has the same shape (deploy.yml runs init-db.sh after `up -d`) and gets away
# with it because its databases already exist. A dev root is cold every time it is
# rebuilt, so it is worth ordering properly here.
dev-up: dev-root dev-network
	@$(MAKE) --no-print-directory dev-edge-status DEV_ROOT=$(DEV_ROOT)
	$(if $(DEV_EDGE),@$(MAKE) --no-print-directory dev-build-guard DEV_ROOT=$(DEV_ROOT))
	$(if $(DEV_EDGE),,$(if $(DEV_EDGE_LIVE),@$(MAKE) --no-print-directory dev-edge-down DEV_ROOT=$(DEV_ROOT)))
	$(DEV_COMPOSE) up -d --wait postgres-dev
	@$(MAKE) --no-print-directory dev-db-init DEV_ROOT=$(DEV_ROOT)
	$(DEV_COMPOSE) up -d

# The dev edge state as a machine-readable answer: `1` when on, empty when off.
# deploy-dev.yml asks this rather than re-implementing the test, so there is exactly
# one place that decides what "the dev edge is deployed" means.
dev-edge-on:
	@echo "$(DEV_EDGE)"

# Which mode is this dev root in? Printed by dev-up rather than left to be inferred:
# "dev has no hostnames" and "dev's edge failed to start" look identical from outside,
# and only one of them is a problem.
dev-edge-status:
	@if [ -n "$(DEV_EDGE)" ] && [ -n "$(DEV_EDGE_LIVE)" ]; then \
	  echo "Dev edge: ON — token present, containers running."; \
	elif [ -n "$(DEV_EDGE)" ]; then \
	  echo "Dev edge: ON (token present) — containers not up yet; 'make dev-up' starts them."; \
	elif [ -n "$(DEV_EDGE_LIVE)" ]; then \
	  echo "Dev edge: HALF-ON — no DEV_CLOUDFLARE_TUNNEL_TOKEN, but edge containers ARE running."; \
	  echo "          The token is the switch, and compose does not stop a profile-gated"; \
	  echo "          container when its profile goes off — so a live edge is still serving"; \
	  echo "          while every intent-based check calls it 'not deployed'. 'make dev-up'"; \
	  echo "          reconciles this; 'make dev-edge-down' does it now."; \
	else \
	  echo "Dev edge: OFF — no DEV_CLOUDFLARE_TUNNEL_TOKEN in $(DEV_ROOT)/.env,"; \
	  echo "          and nothing running. Dev is on its loopback ports only. See"; \
	  echo "          docs/dev-environment.md for the Zero Trust steps (SERV-93)."; \
	fi

# Take the dev edge down. The other half of "the credential is the switch": without
# this, removing the token stops the edge being STARTED without stopping it RUNNING.
#
# COMPOSE_PROFILES=edge unconditionally, not $(DEV_PROFILES) — this target runs
# precisely when the profile is off, and compose cannot address a service whose profile
# is disabled. Naming the three explicitly rather than `down`, which would take the
# whole dev project with it.
dev-edge-down: dev-root
	@echo "Stopping the dev edge — the tunnel token is gone, so it must not keep serving."
	COMPOSE_PROFILES=edge docker compose -p $(DEV_PROJECT) -f $(DEV_ROOT)/docker-compose.dev.yml \
	  --project-directory $(DEV_ROOT) --env-file $(DEV_ROOT)/.env \
	  rm -sf traefik-dev cf-access-guard-dev cloudflared-dev

# Build cf-access-guard for the DEV project. Explicit, because `up -d` builds only
# when the image is MISSING — it does not notice that the source changed, and for the
# container that decides whether dev requests are authenticated that is the worst
# possible silent no-op (the same reasoning as deploy.yml's prod build step).
#
# GUARD_REVISION stamps the commit the binary came from (SERV-109); it is the image's
# only identity, since BuildKit re-exports the config on every build and the image ID
# therefore changes even on a full cache hit. Resolved from THIS checkout's git
# history — the dev root is an rsync target with none — and `unknown` when that fails,
# which is the loud direction: it will not match a real commit.
dev-build-guard: dev-root
	@rev="$$(git -C . log -1 --format=%H -- services/cf-access-guard pkg/cfaccess 2>/dev/null || true)"; \
	  echo "cf-access-guard source revision: $${rev:-<could not resolve>}"; \
	  GUARD_REVISION="$${rev:-unknown}" $(DEV_COMPOSE) build cf-access-guard-dev

dev-down: dev-root
	$(DEV_COMPOSE) down

# Recreate dev service(s). --no-deps for the same reason as prod (SERV-63): dev's
# services depend on postgres-dev, and an unscoped recreate bounces the dev
# database out from under every other dev service.
# Usage: make dev-recreate svc=switchyard-dev
dev-recreate: dev-root dev-network
	$(DEV_COMPOSE) up -d $(NO_DEPS) $(svc)

# Dev's counterpart to force-recreate: rebuild a container whose spec did NOT
# change, e.g. to re-read a changed dev .env. Same guards as the prod target for
# the same reason (SERV-63) — unscoped or with deps=, --force-recreate propagates
# into depends_on and takes postgres-dev down under every other dev service.
# Usage: make dev-force-recreate svc=purser-dev
dev-force-recreate: dev-root dev-network
	@test -n "$(svc)" || { \
	  echo "dev-force-recreate requires svc=<name> — unscoped it recreates the whole dev stack,"; \
	  echo "including postgres-dev, which every other dev service depends on."; \
	  exit 1; \
	}
	@test -z "$(DEPS_ON)" || { \
	  echo "dev-force-recreate does not accept deps= — it would force-recreate postgres-dev too."; \
	  echo "For a cold start: make dev-up"; \
	  exit 1; \
	}
	$(DEV_COMPOSE) up -d --no-deps --force-recreate $(svc)

dev-pull: dev-root
	$(DEV_COMPOSE) pull

dev-ps: dev-root
	$(DEV_COMPOSE) ps

dev-logs: dev-root
	$(DEV_COMPOSE) logs -f --tail=100 $(svc)

# Provision the dev databases. Same db/init-db.sh as prod, unmodified — the roles
# it creates live in a DIFFERENT Postgres server, so `switchyard_user` here is not
# `switchyard_user` there. Idempotent, so re-running is safe (CLAUDE.md invariant).
dev-db-init: dev-root
	$(DEV_COMPOSE) exec -T -e POSTGRES_USER=postgres -e POSTGRES_DB=postgres postgres-dev bash < $(DEV_ROOT)/db/init-db.sh

dev-db-shell: dev-root
	$(DEV_COMPOSE) exec postgres-dev psql -U postgres

# Dev's counterpart to health-check (SERV-97). Most dev services declare no healthcheck,
# so what this mainly catches is a service that crash-looped or exited — which is the dev
# failure that matters, since a cold dev root is exactly where that happens. It also names
# the containers that cannot be seen to fail.
# Usage: make dev-health-check                    (whole dev project)
#        make dev-health-check svc=switchyard-dev (one service)
#        make dev-health-check failed_out=/abs/path (also write the broken services' names there)
dev-health-check:
	$(DEV_PROFILES) DEPLOY_ROOT=$(DEV_ROOT) COMPOSE_FILE=docker-compose.dev.yml COMPOSE_PROJECT=$(DEV_PROJECT) \
	  ./scripts/assert-healthy.sh --timeout 180 $(if $(failed_out),--failed-out $(failed_out)) $(svc)

# What is dev ACTUALLY running? Dev floats on `latest`, so the compose file answers
# nothing and `dev-ps` answers with the same word every time. This resolves it to the
# commit each image was built from (SERV-97).
# Usage: make dev-versions
dev-versions:
	$(DEV_PROFILES) DEPLOY_ROOT=$(DEV_ROOT) COMPOSE_FILE=docker-compose.dev.yml COMPOSE_PROJECT=$(DEV_PROJECT) \
	  ./scripts/report-versions.sh $(svc)

# Does dev's RENDERED environment hold tokens switchyard will actually accept (SERV-118)?
# The dev tier sat dark for two days on a bootstrap token of the wrong shape, and the
# deploy that rendered it went green. deploy-dev.yml runs this as a render-time gate;
# this is the local copy. Prints no credential — only which variable, its length, and
# whether it carries the `sw_` prefix.
# Usage: make dev-assert-tokens
dev-assert-tokens:
	$(DEV_PROFILES) DEPLOY_ROOT=$(DEV_ROOT) COMPOSE_FILE=docker-compose.dev.yml COMPOSE_PROJECT=$(DEV_PROJECT) \
	  ./scripts/assert-token-shapes.sh

# The dev project's copy of the required-keys check, against dev-required-env-keys.txt
# and the construct-server-dev vault (SERV-173). deploy-dev.yml gates on it.
# Usage: make dev-assert-env-keys            (the deployed dev file)
#        make dev-assert-env-keys vault=1    (what the vault will deliver)
dev-assert-env-keys:
	DEV_ROOT=$(DEV_ROOT) ./scripts/assert-env-keys.sh --dev $(if $(vault),--vault,)

# The dev project's copy of the ownership check. Dev's allowlist is not empty the way
# prod's is — `creds/dev.env` is the credential source it was seeded from and has one
# writer, where prod has no local file it should be writing at all (SERV-94).
# Usage: make dev-env-ownership-check
dev-env-ownership-check:
	@./scripts/check-env-ownership.sh --dev

# Report env keys prod declares that dev does not (see the script header for why
# dev is written out explicitly instead of using compose `extends`).
dev-parity:
	COMPOSE_PROFILES=edge ./scripts/check-dev-parity.sh

# Prove dev is not reachable from the WAN edge. SERV-77's stated check is that the
# PUBLIC path fails; internal-only routing plus loopback-bound ports is what makes
# it fail, and this asserts it rather than assuming it.
dev-verify-isolation:
	@./scripts/check-dev-isolation.sh

# Does the DEV origin reject a request with no valid Cloudflare Access assertion
# (SERV-93)? The dev half of `make edge-auth-check`, against traefik-dev,
# cf-access-guard-dev and the dev routers.
#
# Skips with a notice when the dev edge is not deployed, and that is not a check
# quietly passing: with no tunnel token there is no traefik-dev, no dev hostname and
# nothing serving anything, so there is no origin to interrogate. What still runs in
# that state is `make dev-verify-isolation`, which asserts the property that actually
# matters while dev has no edge — that dev cannot reach prod.
#
# `config_only=1` runs the config half against the files alone, which is the form to
# use from a checkout with no stack — and the form that tells you which dev Access
# applications still have no AUD recorded.
# Usage: make dev-edge-auth-check
#        make dev-edge-auth-check config_only=1
dev-edge-auth-check:
	@if [ -z "$(DEV_EDGE_LIVE)" ] && [ -z "$(config_only)" ]; then \
	  echo "No dev edge container is running, so there is no origin to interrogate."; \
	  echo "Run 'make dev-edge-auth-check config_only=1' to check the committed config,"; \
	  echo "and see docs/dev-environment.md for the Zero Trust steps (SERV-93)."; \
	else \
	  ./scripts/check-edge-auth.sh --dev $(if $(config_only),--config-only); \
	fi

# ─── ComfyUI (IDEA-52) ────────────────────────────────────────────────────────
#
# A separate compose PROJECT, not a service in the prod stack — see the header of
# docker-compose.comfyui.yml for why. These targets pin the project name and the
# compose file together for the same reason the dev ones do: a bare
# `docker compose` in this repo resolves to the PROD file.
#
# Unlike prod (SERV-76) and dev, this project runs from the CHECKOUT and has no
# deploy root: nothing in CI deploys it and deploy.yml does not rsync it.
#
# That does NOT mean there is only one copy of the compose file. After merge at
# least two checkouts on this box carry it — ~/construct-server and the runner's
# _work/…, which pr-review.yml regularly points at an unmerged PR merge ref. What
# holds is weaker and still enough: the project NAME is pinned here, so a second
# checkout ADOPTS the one container rather than standing up a second one. The
# `comfy-file` guard below covers the case that actually bites, which is invoking
# these targets from the deploy root, where the file is absent entirely.
COMFY_PROJECT = construct-comfyui
COMFY_FILE = docker-compose.comfyui.yml
COMFY_COMPOSE = docker compose -f $(COMFY_FILE) -p $(COMFY_PROJECT)

# The bind mount holding models, outputs, workflows and custom nodes. Keep in
# step with the default in docker-compose.comfyui.yml.
COMFYUI_DATA_DIR ?= /srv/comfyui

comfy-file:
	@test -f "$(COMFY_FILE)" || { \
	  echo "No $(COMFY_FILE) here. The ComfyUI project runs from the CHECKOUT, not"; \
	  echo "from a deploy root — run these targets from your construct-server clone."; \
	  exit 1; \
	}

# Create the data directory tree. ComfyUI does NOT create these: it exits with
# a FileNotFoundError on a missing one before printing anything about itself.
# custom_nodes is deliberately NOT here — nodes are declared in the image
# (services/comfyui/Dockerfile), so only mutable state lives in the mount.
comfy-bootstrap:
	@mkdir -p "$(COMFYUI_DATA_DIR)" 2>/dev/null || { \
	  echo "Cannot create $(COMFYUI_DATA_DIR) — run:"; \
	  echo "  sudo install -d -o $$(id -un) -g $$(id -gn) $(COMFYUI_DATA_DIR)"; \
	  exit 1; \
	}
	mkdir -p $(addprefix $(COMFYUI_DATA_DIR)/,models input output temp user .cache)
	@echo "ComfyUI data tree ready at $(COMFYUI_DATA_DIR)"

# Build the image. Slow and mostly network (~5 GB of PyTorch ROCm wheels); the
# layers cache, so a ComfyUI version bump alone is quick.
comfy-build: comfy-file
	$(COMFY_COMPOSE) build

comfy-up: comfy-file comfy-bootstrap
	$(COMFY_COMPOSE) up -d
	@echo "ComfyUI on http://$$(hostname -I | awk '{print $$1}'):$${COMFYUI_PORT:-8188} — no auth, see the compose file."

comfy-down: comfy-file
	$(COMFY_COMPOSE) down

# Recreate a container whose spec did not change — e.g. after an image rebuild.
# `docker restart` would keep the OLD spec, the SERV-8 hazard, and here it would
# also keep the old image.
comfy-recreate: comfy-file comfy-bootstrap
	$(COMFY_COMPOSE) up -d --force-recreate

comfy-ps: comfy-file
	$(COMFY_COMPOSE) ps

comfy-logs: comfy-file
	$(COMFY_COMPOSE) logs -f --tail=200

# What the container thinks it has. Asks ComfyUI's own API rather than the
# container's health, because the failure worth catching is a torch that imported
# and then dispatches to no gfx1201 kernel — see services/comfyui/Dockerfile.
comfy-health: comfy-file
	@./services/comfyui/comfy-check.sh

# Can this box take a generation run RIGHT NOW? Checks system RAM (the constraint
# that actually binds — the host has 31 GiB against the card's 32) and VRAM, and
# names what is holding them. `free=1` asks ollama to unload first.
#
# Run this BEFORE a generation, not after wondering what went wrong. Driving a
# Kontext run without it put the host at 414 MB available and the global kernel OOM
# killer fired three times — twice on ComfyUI and once on ollama's llama-server,
# which is a prod service that had nothing to do with it.
# Usage: make comfy-preflight
#        make comfy-preflight free=1
comfy-preflight:
	@./services/comfyui/comfy-preflight.sh $(if $(free),--free)

# Who holds the GPU right now. The R9700 is shared with ollama, which keeps a 30B
# model resident at ~20 GB — so this is the target to run before wondering why a
# generation OOM'd.
comfy-gpu:
	@rocm-smi --showmeminfo vram --showpids 2>/dev/null | grep -vE '^$$' || echo "rocm-smi not available"
	@echo
	@docker ps --filter name=ollama --filter name=comfyui --filter name=asr \
	  --format 'table {{.Names}}\t{{.Status}}'

# --- PLIMSOLL MODEL SANDBOX (PLIM-14) -------------------------------------------------
# plimsoll-llm sees health facts in its prompts. These four targets are the whole proof
# that it stays sealed: the config in git, the weights, the running network, the logs.

# Fail on any drift from the sandbox's allowlisted configuration: the plimsoll_ai
# network's options and members, plimsoll-llm's ports, networks, env, devices, logging
# and limits, and the shared ollama's mem_limit. Reads tracked config only.
# CI runs it on every change (plimsoll-sandbox.yml).
# It also holds plimsoll's one public route and loopback port (PLIM-159).
# Usage: make plimsoll-sandbox-check
plimsoll-sandbox-check:
	@./scripts/check-plimsoll-sandbox.py docker-compose.yml

# Prove that check still goes RED on each drift it claims to catch, from the real
# compose file and a minimal fixture. A check that stopped firing looks like a sealed
# sandbox, so this is the one that matters after editing it.
# Usage: make plimsoll-sandbox-test
plimsoll-sandbox-test:
	@python3 scripts/test/test_check_plimsoll_sandbox.py

# Copy the pinned model from the shared ollama volume into plimsoll-llm's own, with no
# network, verifying every blob and the manifest against PLIMSOLL_LLM_MODEL_DIGEST.
# About 20 GB; the shared volume is mounted read-only. Reads the pin from THIS
# checkout's docker-compose.yml, and creates the volume if compose has not, so it runs
# BEFORE the merge that adds the service or changes the pin: an empty read-only models
# volume crashes plimsoll-llm at start and turns every deploy red until it is seeded.
# If one went out unseeded anyway: run this, then `make recreate svc=plimsoll-llm`.
# Usage: make plimsoll-llm-seed
plimsoll-llm-seed:
	@COMPOSE_FILE=$(CURDIR)/docker-compose.yml ./scripts/plimsoll-llm-seed.sh

# Prove the seed refuses a wrong digest, a corrupted blob and a missing one, against
# small fake models in temp directories, and that the Ollama image pinned here serves a
# freshly seeded store mounted read-only (SERV-501). Touches no estate volume. Run it
# when the image pin moves.
# Usage: make plimsoll-llm-seed-test
plimsoll-llm-seed-test:
	@./scripts/test/test-plimsoll-llm-seed.sh

# Prove scripts/satlink-edge-rollout.sh against fake binaries: the allowlist email never
# reaches the record, stdout, argv or a child's environment, dry-run runs nothing, `access`
# applies only with --apply, and a failing check stops the run. Touches nothing on the host.
# Usage: make satlink-edge-rollout-test
satlink-edge-rollout-test:
	@./scripts/test/test-satlink-edge-rollout.sh

# Prove scripts/traefik-access-log-rollout.sh (SATL-24) against fake binaries and a synthetic
# access log: each phase's pass and fail paths (digest-drift pause, old config still live, a leaked
# Cf-Access key, subject absent or on a 403, crowdsec not advancing, a missed reopen after rotate),
# dry-run runs nothing, and no log value reaches a record. Touches nothing on the host.
# Usage: make traefik-access-log-rollout-test
traefik-access-log-rollout-test:
	@./scripts/test/test-traefik-access-log-rollout.sh

# Prove the RUNNING sandbox is isolated: plimsoll_ai's options and its two members, no
# default route, no external TCP or DNS, and no connection from the host or from a
# construct_net container — each with a positive control. Starts two --rm probes and
# changes nothing. Run after every deploy touching plimsoll, plimsoll-llm or the network.
# Usage: make plimsoll-llm-isolation
plimsoll-llm-isolation:
	@./scripts/check-plimsoll-llm-isolation.sh

# After a live Plimsoll eval: zero hits of its canary in plimsoll-llm's and plimsoll's
# logs, and json-file as the only log driver. Prints counts, never a matching line.
# Usage: make plimsoll-llm-canary CANARY=<the canary the eval printed>
plimsoll-llm-canary:
	@./scripts/check-plimsoll-llm-canary.sh "$(CANARY)"

# Measure every MCP's tools/list: count, JSON bytes, estimated tokens (SERV-263).
# Needs source checkouts of the services in scripts/mcp-tools-baseline.json
# (MCP_SRC_<SERVICE> overrides the sibling-directory default, which only resolves from
# a worktree under ~/projects/; elsewhere set them). Use FRESH clones: --update records
# whatever the checkout holds, and the baseline names each source commit. CI: mcp-tools.yml.
# Usage: make mcp-tools [update=1]
mcp-tools:
	@./scripts/measure-mcp-tools.py $(if $(update),--update,--check)

# Read-only status of container journald logging (SATL-25): the log driver per service
# (satlink on journald; plimsoll-llm and plimsoll must stay json-file), journal line counts
# per CONTAINER_NAME, journal disk usage and the 24 h rate-limit drop count. Counts only,
# never a log line. Needs no sudo. Exits 1 on a wrong driver. Docs: docs/journald-logging.md.
# Usage: make journald-check
journald-check:
	@./scripts/check-journald-logging.sh

# Prove that check against fake docker and journalctl binaries: driver per service, red on a
# wrong or missing driver, and no log line ever reaches stdout. Touches nothing on the host.
# Usage: make journald-check-test
journald-check-test:
	@./scripts/test/test-check-journald-logging.sh

# Prove scripts/journald-logging-rollout.sh (SATL-25) against fake binaries: each phase's pass path and
# fail paths (drop-in not identical, vacuum, StartedAt unchanged after force-recreate, lines missing,
# Suppressed, plimsoll on journald), dry-run runs nothing, plain `recreate` is never called, and no log
# value reaches a record, stdout or argv. Touches nothing on the host.
# Usage: make journald-logging-rollout-test
journald-logging-rollout-test:
	@./scripts/test/test-journald-logging-rollout.sh
