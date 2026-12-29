#!/bin/bash
# Rebuild restoredb from a dump in /backups. projectdb is never touched.
# Usage: scripts/restore.sh [backup-file-name]   (default: newest dump)

set -euo pipefail

source "$(dirname "$0")/common.sh"
require_context

NS="db-backup"

psql_in() {
    kubectl exec -i -n "$NS" deployment/postgres -- \
        psql -X -q -v ON_ERROR_STOP=1 -U admin -d "$1" "${@:2}"
}

FILE="${1:-}"
if [[ -z "$FILE" ]]; then
    FILE=$(kubectl exec -n "$NS" backup-reader -- \
        sh -c 'ls -t /backups | grep "\.sql$" | head -n 1')
fi

if [[ ! "$FILE" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.sql$ ]]; then
    echo "ERROR: No valid backup file name given or found: '$FILE'"
    exit 1
fi

TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

echo "Backup file: $FILE"
kubectl exec -n "$NS" backup-reader -- cat "/backups/$FILE" > "$TEMP_DIR/backup.sql"

if ! grep -q '^-- PostgreSQL database dump complete' "$TEMP_DIR/backup.sql"; then
    echo "ERROR: The dump is incomplete. restoredb was not changed."
    exit 1
fi

# Load into a new database first, so a failed restore keeps the old restoredb.
psql_in postgres -c "DROP DATABASE IF EXISTS restoredb_new WITH (FORCE)" 2>/dev/null
psql_in postgres -c "CREATE DATABASE restoredb_new"
psql_in restoredb_new --single-transaction -f - < "$TEMP_DIR/backup.sql" > /dev/null
psql_in postgres -c "DROP DATABASE IF EXISTS restoredb WITH (FORCE)" 2>/dev/null
psql_in postgres -c "ALTER DATABASE restoredb_new RENAME TO restoredb"

echo "RESTORE COMPLETED: restoredb now holds $FILE"
