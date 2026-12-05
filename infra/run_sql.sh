#!/usr/bin/env bash
#
# infra/run_sql.sh - Run a SQL script inside the mssql Podman container.
# Usage: bash infra/run_sql.sh scripts/path/to/script.sql
#
# The ./scripts directory is mounted read-only at /scripts in the container
# (see compose.yaml), so the script must live under ./scripts.
#
set -euo pipefail

SQL_FILE="${1:-}"

if [[ -z "$SQL_FILE" ]]; then
  echo "Usage: $0 <path-to-sql-file>" >&2
  exit 1
fi

if [[ ! -f "$SQL_FILE" ]]; then
  echo "Error: SQL file not found: $SQL_FILE" >&2
  exit 1
fi

# Resolve paths relative to the repo root (parent of infra/)
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ABS_SQL_FILE="$(cd "$(dirname "$SQL_FILE")" && pwd)/$(basename "$SQL_FILE")"

# The file must be inside ./scripts to be visible in the container
case "$ABS_SQL_FILE" in
  "$REPO_ROOT"/scripts/*) ;;
  *)
    echo "Error: $ABS_SQL_FILE is outside $REPO_ROOT/scripts (not mounted in the container)" >&2
    exit 1
    ;;
esac
REL_PATH="${ABS_SQL_FILE#"$REPO_ROOT"/scripts/}"

CONTAINER_NAME="${MSSQL_CONTAINER:-mssql_dw}"

if [[ -z "$(podman ps -q -f "name=^${CONTAINER_NAME}$")" ]]; then
  echo "Error: container '${CONTAINER_NAME}' is not running. Try: make up" >&2
  exit 1
fi

# sqlcmd lives inside the container. Newer SQL Server 2022 images ship it in
# /opt/mssql-tools18, older ones in /opt/mssql-tools - pick whichever exists.
# The SA password comes from the container's own environment, so no quoting
# problems with characters like '!'.
#   -C  trust the server certificate (tools18 encrypts by default)
#   -b  return a non-zero exit code when a SQL error occurs
if podman exec -i "$CONTAINER_NAME" bash -c '
  SQLCMD="$(ls /opt/mssql-tools*/bin/sqlcmd 2>/dev/null | tail -1)"
  if [ -z "$SQLCMD" ]; then
    echo "sqlcmd not found in container" >&2
    exit 127
  fi
  "$SQLCMD" -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -i "/scripts/$1"
' _ "$REL_PATH"; then
  echo "SQL executed successfully: $ABS_SQL_FILE" >&2
else
  rc=$?
  echo "SQL execution failed (exit code $rc): $ABS_SQL_FILE" >&2
  exit "$rc"
fi