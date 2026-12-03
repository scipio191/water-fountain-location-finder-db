#!/bin/bash
set -e

# Only wrap the normal server start; pass anything else straight through
if [ "$1" != "postgres" ]; then
  exec docker-entrypoint.sh "$@"
fi

docker-entrypoint.sh "$@" &
pid=$!

trap 'kill -TERM "$pid" 2>/dev/null' TERM INT

until pg_isready -h localhost -U "${POSTGRES_USER:-postgres}" -q; do
  kill -0 "$pid" 2>/dev/null || exit 1
  sleep 1
done

export PGUSER="${POSTGRES_USER:-postgres}"
export PGPASSWORD="$POSTGRES_PASSWORD"
export PGDATABASE="${POSTGRES_DB:-$PGUSER}"

# Run every .sh/.sql file in any subfolder, in alphabetical order of full path
while IFS= read -r f; do
  case "$f" in
    *.sh)  echo "startup: running $f"; bash "$f" ;;
    *.sql) echo "startup: running $f"; psql -h localhost -v ON_ERROR_STOP=1 -f "$f" ;;
  esac
done < <(find /docker-entrypoint-startup.d -type f \( -name '*.sh' -o -name '*.sql' \) | sort)

wait "$pid" || true
wait "$pid"