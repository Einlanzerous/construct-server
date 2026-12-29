#!/bin/bash
# Bootstraps Paquebot's own cluster (postgres-paquebot, PAQ-18). Runs through
# docker-entrypoint-initdb.d, so only when the data directory is first created.
# Unlike db/init-db.sh, no deploy step runs it. It is safe to re-run by hand,
# which is also how a password rotation is applied:
#
#   docker exec -i postgres-paquebot bash < db/init-paquebot-db.sh
#
# Rotate in this order: `signet sync`, then a deploy that takes the full path, then
# the command above. `docker exec` sees the environment the container was created
# with, so running it before the recreate re-applies the OLD password and exits 0.
# A pin-only scoped deploy does not recreate this container.
#
# If this script fails on the first start, the restart that follows finds a data
# directory and skips it: the cluster then looks healthy and has no paquebot role.
# Fix the cause, deploy so that the container is recreated, and run the command above.
#
# The password reaches psql through \getenv, never a command-line argument, so
# it cannot show up in `ps`.
set -euo pipefail

# Postgres stores an empty password as NULL, which silently blanks the role.
if [ -z "${PAQUEBOT_DB_PASSWORD:-}" ]; then
    echo "init-paquebot-db: PAQUEBOT_DB_PASSWORD is empty; refusing to provision" >&2
    exit 1
fi

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-paquebot_admin}" --dbname postgres <<'SQL'
\getenv paquebot_password PAQUEBOT_DB_PASSWORD

SELECT 'CREATE ROLE paquebot'
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'paquebot')
\gexec

ALTER ROLE paquebot WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD :'paquebot_password';

SELECT 'CREATE DATABASE paquebot OWNER paquebot'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'paquebot')
\gexec

REVOKE ALL ON DATABASE paquebot FROM PUBLIC;
SQL
