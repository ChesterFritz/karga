#!/bin/sh
# Local test server with the real schema, rules and station list. Ctrl+C stops it.
#   flutter run --dart-define=KARGA_URL=http://10.0.2.2:54321 --dart-define=KARGA_KEY=$(node server/dev.mjs key)
set -e
cd "$(dirname "$0")"
podman pod rm -f karga-dev >/dev/null 2>&1 || true
podman pod create --name karga-dev -p 127.0.0.1:54330:3000 >/dev/null
trap 'podman pod rm -f karga-dev >/dev/null 2>&1' EXIT INT TERM
podman run -d --pod karga-dev --name karga-dev-db -e POSTGRES_PASSWORD=dev docker.io/library/postgres:17-alpine >/dev/null
until podman exec karga-dev-db pg_isready -q -h 127.0.0.1 -U postgres; do sleep 0.3; done
run() { podman exec -i -e PGPASSWORD=dev karga-dev-db psql -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres "$@"; }
run < dev-roles.sql; run < schema.sql 2>/dev/null
run -c '\copy public.stations from pstdin csv header' < stations.csv
podman run -d --pod karga-dev --name karga-dev-api -e PGRST_DB_URI=postgres://authenticator:dev@127.0.0.1/postgres -e PGRST_DB_SCHEMAS=public -e PGRST_DB_ANON_ROLE=anon \
  -e PGRST_JWT_SECRET=karga-local-testing-secret-0123456789 docker.io/postgrest/postgrest:latest >/dev/null
node dev.mjs
