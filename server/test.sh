#!/bin/sh
# Runs schema.sql and its checks in a throwaway Postgres container.
set -e
cd "$(dirname "$0")"
podman rm -f karga-test >/dev/null 2>&1 || true
podman run -d --rm --name karga-test -e POSTGRES_PASSWORD=dev docker.io/library/postgres:17-alpine >/dev/null
trap 'podman rm -f karga-test >/dev/null 2>&1' EXIT
until podman exec karga-test pg_isready -q -h 127.0.0.1 -U postgres; do sleep 0.3; done
run() { podman exec -i karga-test psql -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres "$@"; }
export PGPASSWORD=dev
run < dev-roles.sql; run < schema.sql; run < schema.sql 2>/dev/null
run -tA < test.sql 2>&1 | grep -E 'ok |FAIL|ERROR' | sed 's/.*NOTICE:  //'
