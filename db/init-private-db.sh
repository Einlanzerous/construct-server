#!/bin/bash
# Bootstraps the private cluster (postgres-private, PLIM-8): one database and one role
# each for Plimsoll and Freeboard (FRBD-71). Runs through
# docker-entrypoint-initdb.d, so only when the data directory is first created.
# Unlike db/init-db.sh, no deploy step runs it. It is safe to re-run by hand,
# which is how a password rotation, or a service added after first init, is applied:
#
#   docker exec -i postgres-private bash < db/init-private-db.sh
#
# Rotate or add in this order: `signet sync`, then a deploy that takes the full path,
# then the command above. `docker exec` sees the environment the container was created
# with, so running it before the recreate re-applies the OLD password and exits 0
# (or, for a service it has no password for yet, stops before changing anything).
# A pin-only scoped deploy does not recreate this container.
#
# Each role owns its own database and can connect to no other service's: PUBLIC's
# default CONNECT is revoked on both. Freeboard refuses to start with more.
#
# The passwords reach psql through \getenv, never a command-line argument, so
# they cannot show up in `ps`.
set -euo pipefail

# Postgres stores an empty password as NULL, which silently blanks the role. On
# first init, failing here stops the cluster from coming up half-provisioned.
for key in PLIMSOLL_DB_PASSWORD FREEBOARD_DB_PASSWORD; do
    if [ -z "${!key:-}" ]; then
        echo "init-private-db: $key is empty; refusing to provision" >&2
        exit 1
    fi
done

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-private_admin}" --dbname postgres <<'SQL'
\getenv plimsoll_password PLIMSOLL_DB_PASSWORD
\getenv freeboard_password FREEBOARD_DB_PASSWORD

SELECT 'CREATE ROLE plimsoll'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'plimsoll')
\gexec

ALTER ROLE plimsoll WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'plimsoll_password';

SELECT 'CREATE DATABASE plimsoll OWNER plimsoll'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'plimsoll')
\gexec

REVOKE ALL ON DATABASE plimsoll FROM PUBLIC;

SELECT 'CREATE ROLE freeboard'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'freeboard')
\gexec

ALTER ROLE freeboard WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'freeboard_password';

SELECT 'CREATE DATABASE freeboard OWNER freeboard'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'freeboard')
\gexec

REVOKE ALL ON DATABASE freeboard FROM PUBLIC;
SQL
